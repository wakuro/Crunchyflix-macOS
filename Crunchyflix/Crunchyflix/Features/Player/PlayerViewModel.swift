//
//  PlayerViewModel.swift
//  Crunchyflix
//
//  ViewModel for Video Player - MVVM Architecture
//  Manages player engine (mpv/VLC), Jellyfin API reporting, and episode navigation
//

import Observation
import SwiftUI

// MARK: - Player ViewModel

/// Cinema-class video player ViewModel following MVVM architecture.
/// Uses PlayerEngineCoordinator for dual-player support (mpv primary, VLC fallback).
@MainActor
@Observable
final class PlayerViewModel {

    // MARK: - Dependencies

    /// Player engine coordinator (mpv primary, VLC fallback)
    let coordinator: PlayerEngineCoordinator

    /// Convenience accessor to the active player engine
    var player: any PlayerEngine { coordinator.activeEngine }

    /// Current media item being played
    private(set) var currentItem: JellyfinItem

    /// All episodes in the series (empty for movies, can be updated after init)
    var allEpisodes: [JellyfinItem] {
        didSet {
            // Re-check if we should show the next episode overlay now that episodes are available
            if !allEpisodes.isEmpty && hasReachedEndThreshold && !showNextEpisodeOverlay {
                Logger.debug(
                    "[Player] allEpisodes updated with \(allEpisodes.count) items, re-checking overlay trigger"
                )
                triggerNextEpisodeOverlayIfNeeded()
            }
        }
    }

    /// Track if we've reached the 90% threshold for next episode overlay
    private(set) var hasReachedEndThreshold = false

    // MARK: - UI State

    /// Whether to show the player controls overlay
    var showControls = true

    /// Initial loading state
    var isLoading = true

    /// Error message if loading fails
    var loadError: String?

    /// Whether the next episode overlay is visible
    var showNextEpisodeOverlay = false

    /// Countdown seconds until next episode auto-plays
    var nextEpisodeCountdown = 10

    // MARK: - Menu States

    var showSubtitleMenu = false
    var showAudioMenu = false
    var showSettingsMenu = false

    // MARK: - Settings

    var playbackSpeed: Float = 1.0
    let speedOptions: [Float] = [0.5, 0.75, 1.0, 1.25, 1.5, 2.0]

    // MARK: - Fullscreen

    var isFullscreen = false

    // MARK: - Private State

    /// Task for hiding controls after delay
    private var hideControlsTask: Task<Void, Never>?

    /// Task for progress reporting
    private var progressReportingTask: Task<Void, Never>?

    /// Task for next episode countdown
    private var countdownTask: Task<Void, Never>?

    /// Pistes choisies dans la fiche de l'épisode avant le lancement.
    ///
    /// La fiche proposait de sélectionner une piste audio et des sous-titres,
    /// puis `onPlay` jetait les deux index : le lecteur repartait toujours sur
    /// les pistes par défaut du fichier. Elles sont maintenant appliquées une
    /// fois le média chargé.
    private let preferredAudioIndex: Int?
    private let preferredSubtitleIndex: Int?

    /// Flag to prevent marking watched multiple times
    private var hasMarkedAsWatched = false

    /// L'utilisateur a refusé l'épisode suivant pour ce média.
    ///
    /// `cancelNextEpisode()` ne faisait que remettre `showNextEpisodeOverlay` à
    /// `false` : le tick de progression repassait dans
    /// `triggerNextEpisodeOverlayIfNeeded()` la seconde d'après, le garde-fou
    /// `!showNextEpisodeOverlay` était de nouveau vrai, et l'overlay revenait.
    /// Le refus doit tenir jusqu'à la fin du média — le modèle est recréé à
    /// chaque épisode, donc le drapeau se réinitialise tout seul.
    private var hasDismissedNextEpisodeOverlay = false

    /// Un seul saut automatique de générique par média
    private var hasAutoSkippedIntro = false

    /// Flag to track if user manually seeked
    private var userDidSeek = false

    /// Flag to prevent double playback stopped reports
    private var hasReportedStopped = false

    /// Rapport final déjà en vol (émis par `dismiss()`), que `onDisappear()`
    /// doit attendre avant de prévenir la vue parente (RFR-05).
    private var pendingReportTask: Task<Void, Never>?

    // MARK: - Skip Intro/Outro Segments

    /// Available skip segments for current media
    var mediaSegments: [JellyfinAPI.MediaSegment] = []

    /// Current active segment that can be skipped (nil = no skip button shown)
    var currentSkipSegment: JellyfinAPI.MediaSegment? {
        let currentTime = player.currentTime
        return mediaSegments.first { segment in
            currentTime >= segment.start && currentTime < segment.end
        }
    }

    /// Whether skip button should be visible
    var showSkipButton: Bool {
        currentSkipSegment != nil
    }

    /// Label for skip button based on segment type
    var skipButtonLabel: String {
        guard let segment = currentSkipSegment else { return "Passer" }
        switch segment.type {
        case .intro: return "Passer l'intro"
        case .outro: return "Passer le générique"
        case .recap: return "Passer le récap"
        case .preview: return "Passer l'aperçu"
        }
    }

    // MARK: - Callbacks

    /// Called when player should dismiss
    var onDismiss: (() -> Void)?

    /// Called when playback ends (to refresh parent view)
    var onPlaybackEnded: (() -> Void)?

    /// Called to play next episode
    var onPlayNext: ((JellyfinItem) -> Void)?

    /// Called to play previous episode
    var onPlayPrevious: ((JellyfinItem) -> Void)?

    // MARK: - Computed Properties

    private var userId: String {
        Session.userId
    }

    private var currentEpisodeIndex: Int? {
        // First try to match by exact ID (most reliable if IDs match between endpoints)
        if let index = allEpisodes.firstIndex(where: { $0.id == currentItem.id }) {
            return index
        }

        // Fallback: match by Season and Episode numbers if they exist
        // This solves the issue where an episode launched from "Continue Watching"
        // has a different ID than the same episode fetched from the Season endpoint
        if let currentSeasonNum = currentItem.parentIndexNumber,
            let currentEpNum = currentItem.indexNumber,
            let index = allEpisodes.firstIndex(where: {
                $0.parentIndexNumber == currentSeasonNum && $0.indexNumber == currentEpNum
            })
        {
            Logger.debug(
                "[Player] Found currentItem by Season \(currentSeasonNum) Ep \(currentEpNum) fallback"
            )
            return index
        }

        if !allEpisodes.isEmpty {
            Logger.warning(
                "[Player] currentItem '\(currentItem.name)' not found in allEpisodes[\(allEpisodes.count)]"
            )
        }
        return nil
    }

    var nextEpisode: JellyfinItem? {
        guard let index = currentEpisodeIndex, index + 1 < allEpisodes.count else { return nil }
        return allEpisodes[index + 1]
    }

    var previousEpisode: JellyfinItem? {
        guard let index = currentEpisodeIndex, index > 0 else { return nil }
        return allEpisodes[index - 1]
    }

    var hasNextEpisode: Bool { nextEpisode != nil }
    var hasPreviousEpisode: Bool { previousEpisode != nil }

    /// Subtitle track name for display
    var selectedSubtitleName: String {
        if player.currentSubtitleIndex == -1 {
            return "Désactivé"
        }
        return player.subtitleTracks.first { $0.id == player.currentSubtitleIndex }?.name
            ?? "Sous-titres"
    }

    /// Audio track name for display
    var selectedAudioName: String {
        player.audioTracks.first { $0.id == player.currentAudioIndex }?.name ?? "Audio"
    }

    /// Volume icon based on current state
    var volumeIcon: String {
        if player.isMuted || player.volume == 0 {
            return "speaker.slash.fill"
        } else if player.volume < 0.3 {
            return "speaker.wave.1.fill"
        } else if player.volume < 0.7 {
            return "speaker.wave.2.fill"
        } else {
            return "speaker.wave.3.fill"
        }
    }

    /// Estimated end time string
    var estimatedEndTime: String {
        let remainingTime = player.duration - player.currentTime
        guard remainingTime > 0 else { return "--:--" }

        let endDate = Date().addingTimeInterval(remainingTime)
        let formatter = DateFormatter()
        formatter.dateFormat = "HH:mm"
        return formatter.string(from: endDate)
    }

    // MARK: - Initialization

    init(
        item: JellyfinItem,
        allEpisodes: [JellyfinItem] = [],
        preferredAudioIndex: Int? = nil,
        preferredSubtitleIndex: Int? = nil
    ) {
        self.currentItem = item
        self.allEpisodes = allEpisodes
        self.preferredAudioIndex = preferredAudioIndex
        self.preferredSubtitleIndex = preferredSubtitleIndex
        self.coordinator = PlayerEngineCoordinator()

        // Debug: log episode navigation info
        let index = allEpisodes.firstIndex(where: { $0.id == item.id })
        let hasNext = index != nil && (index! + 1) < allEpisodes.count
        Logger.debug(
            "[Player] Init: \(item.name), engine: \(coordinator.activeEngineName), episodes: \(allEpisodes.count), currentIndex: \(index ?? -1), hasNext: \(hasNext)"
        )
    }

    // MARK: - Lifecycle

    /// Called when the view appears - loads media and starts playback
    func onAppear() {
        loadMedia()
        setupMediaKeyHandler()
    }

    /// Called when the view disappears - clean up resources
    ///
    /// L'ordre compte : le rapport au serveur est *attendu* avant de prévenir la
    /// vue parente. Avant, `reportPlaybackStopped()` lançait un `Task` non
    /// attendu puis `onPlaybackEnded?()` partait immédiatement, si bien que les
    /// appelants compensaient par un `Task.sleep(500 ms)` codé en dur — trop
    /// court dès que le serveur est distant ou lent (RFR-05).
    func onDisappear() {
        progressReportingTask?.cancel()
        hideControlsTask?.cancel()
        countdownTask?.cancel()

        // Capturer l'état du lecteur AVANT de détruire le moteur
        let report = makeFinalReport()

        coordinator.cleanup()

        // CRITICAL: Clear singleton callbacks to prevent memory leak
        // MediaKeyHandler.shared retains closures that capture self
        clearMediaKeyHandlerCallbacks()
        MediaKeyHandler.shared.deactivate()

        let notifyParent = onPlaybackEnded
        let alreadyInFlight = pendingReportTask
        Task {
            await alreadyInFlight?.value
            await Self.submit(report)
            await MainActor.run { notifyParent?() }
        }
    }

    /// Clears all callbacks from the MediaKeyHandler singleton
    /// Prevents memory leaks when PlayerViewModel is destroyed
    private func clearMediaKeyHandlerCallbacks() {
        let handler = MediaKeyHandler.shared
        handler.onTogglePlayPause = nil
        handler.onPlay = nil
        handler.onPause = nil
        handler.onSeekForward = nil
        handler.onSeekBackward = nil
        handler.onNextTrack = nil
        handler.onPreviousTrack = nil
    }

    // MARK: - Media Loading

    private func loadMedia() {
        isLoading = true
        loadError = nil

        Task {
            do {
                // Load playback URL and skip segments in parallel
                async let urlTask = JellyfinAPI.shared.getPlaybackURL(itemId: currentItem.id)
                async let segmentsTask = JellyfinAPI.shared.getMediaSegments(itemId: currentItem.id)

                let url = try await urlTask
                mediaSegments = await segmentsTask

                Logger.debug("[Player] Loaded \(mediaSegments.count) skip segments")

                // Get resume position from userData (ticks -> seconds)
                // 1 tick = 100 nanoseconds, so 10_000_000 ticks = 1 second
                let resumePositionTicks = currentItem.userData?.playbackPositionTicks ?? 0
                // « Reprendre la lecture » est enfin lu (UX-01)
                let resumePositionSeconds =
                    AppSettings.resumePlayback
                    ? TimeInterval(resumePositionTicks) / 10_000_000.0
                    : 0

                if resumePositionSeconds > 0 {
                    Logger.info("[Player] Resuming from \(Int(resumePositionSeconds))s")
                }

                // Load with resume position
                player.loadMedia(url: url, startTime: resumePositionSeconds)

                // Brief wait for player to set up
                try await Task.sleep(for: .milliseconds(100))

                // Vitesse par défaut choisie par l'utilisateur (UX-01)
                let preferredSpeed = AppSettings.defaultPlaybackSpeed
                if preferredSpeed != 1.0 {
                    setPlaybackSpeed(preferredSpeed)
                }

                applyPreferredTracks()

                player.play()
                isLoading = false

                // Report playback start
                await JellyfinAPI.shared.reportPlaybackStart(
                    itemId: currentItem.id,
                    userId: userId
                )

                // Start progress reporting
                startProgressReporting()

            } catch {
                loadError = error.localizedDescription
                isLoading = false
            }
        }
    }

    /// Applique les pistes choisies dans la fiche, si l'utilisateur en a choisi.
    private func applyPreferredTracks() {
        if let audio = preferredAudioIndex {
            Logger.debug("[Player] Piste audio choisie dans la fiche : \(audio)")
            player.selectAudio(index: audio)
        }
        if let subtitle = preferredSubtitleIndex {
            Logger.debug("[Player] Sous-titres choisis dans la fiche : \(subtitle)")
            player.selectSubtitle(index: subtitle)
        }
    }

    /// Skip the current intro/outro segment
    func skipCurrentSegment() {
        guard let segment = currentSkipSegment else {
            Logger.warning("[Player] skipCurrentSegment called but no active segment")
            return
        }

        guard player.duration > 0 else {
            Logger.warning("[Player] Cannot skip - duration is 0")
            return
        }

        Logger.info(
            "[Player] Skipping \(segment.type.rawValue) from \(Int(segment.start))s to \(Int(segment.end))s"
        )

        // Calculate how many seconds to skip forward
        let secondsToSkip = (segment.end + 0.5) - player.currentTime

        if secondsToSkip > 0 {
            // Use seekBy which is more reliable than position-based seek
            player.seekBy(seconds: secondsToSkip)
        }

        userDidSeek = true
        showControlsTemporarily()
    }

    // MARK: - Playback Controls

    func togglePlayPause() {
        if player.isPlaying {
            player.pause()
        } else {
            player.play()
        }
        showControlsTemporarily()
    }

    func seekBackward() {
        player.seekBy(seconds: -AppSettings.seekStepSeconds)
        userDidSeek = true
        showControlsTemporarily()
    }

    func seekForward() {
        player.seekBy(seconds: AppSettings.seekStepSeconds)
        userDidSeek = true
        showControlsTemporarily()
    }

    func seek(to position: Float) {
        player.seek(to: position)
        userDidSeek = true
    }

    func adjustVolume(delta: Float) {
        let newVolume = max(0, min(1, player.volume + delta))
        player.setVolume(newVolume)
        showControlsTemporarily()
    }

    func setVolume(_ value: Float) {
        player.setVolume(value)
    }

    func setPlaybackSpeed(_ speed: Float) {
        playbackSpeed = speed
        player.setPlaybackRate(speed)
    }

    func toggleFullscreen() {
        if let window = NSApplication.shared.windows.first {
            window.toggleFullScreen(nil)
            // Check actual state after a small delay to let macOS animate
            Task { @MainActor in
                try? await Task.sleep(for: .milliseconds(100))
                if let window = NSApplication.shared.windows.first {
                    isFullscreen = window.styleMask.contains(.fullScreen)
                }
            }
        }
    }

    /// Update fullscreen state based on actual window state
    func updateFullscreenState() {
        if let window = NSApplication.shared.windows.first {
            isFullscreen = window.styleMask.contains(.fullScreen)
        }
    }

    // MARK: - Controls Visibility

    func showControlsTemporarily() {
        withAnimation(.easeInOut(duration: 0.25)) {
            showControls = true
        }
        scheduleHideControls()
    }

    func scheduleHideControls() {
        hideControlsTask?.cancel()
        hideControlsTask = Task {
            try? await Task.sleep(for: .seconds(AppSettings.controlsHideDelay))
            if !Task.isCancelled && player.isPlaying {
                await MainActor.run {
                    withAnimation(.easeInOut(duration: 0.25)) {
                        showControls = false
                    }
                }
            }
        }
    }

    func toggleControls() {
        withAnimation(.easeInOut(duration: 0.25)) {
            showControls.toggle()
        }
        if showControls {
            scheduleHideControls()
        }
    }

    // MARK: - Progress Reporting

    private func startProgressReporting() {
        progressReportingTask?.cancel()

        progressReportingTask = Task {
            while !Task.isCancelled {
                try? await Task.sleep(for: .seconds(10))
                guard !Task.isCancelled else { break }

                if player.isPlaying {
                    await JellyfinAPI.shared.reportPlaybackProgress(
                        itemId: currentItem.id,
                        userId: userId,
                        ticks: player.positionTicks,
                        isPaused: !player.isPlaying
                    )
                }
            }
        }
    }

    /// Ce qu'il reste à dire au serveur quand le lecteur se ferme.
    struct FinalReport: Sendable {
        let itemId: String
        let userId: String
        let ticks: Int64
        /// `true` → marquer comme vu ; `false` → enregistrer une position de reprise.
        let markPlayed: Bool
    }

    /// Seuil au-delà duquel une fermeture vaut « vu », aligné sur le `MaxResumePct`
    /// de Jellyfin. En dessous, on enregistre une position de reprise (RFR-06).
    private static let watchedOnCloseThreshold = 0.90

    /// Marge, en secondes, en deçà de laquelle la lecture est considérée finie.
    ///
    /// Exprimée en secondes et non en pourcentage : 3 % d'un épisode de 11 min
    /// font 20 secondes, 3 % d'un film de 2 h en font plus de trois minutes.
    static let endOfMediaTolerance: TimeInterval = 3.0

    private func makeFinalReport() -> FinalReport? {
        guard !hasReportedStopped else {
            Logger.debug("[Player] rapport final déjà émis, ignoré")
            return nil
        }
        hasReportedStopped = true

        let progress = player.duration > 0 ? player.currentTime / player.duration : 0

        // Quitter à 91 % — générique de fin, épisode qui traîne — ne marquait
        // rien comme vu : le titre restait dans « Reprendre la lecture » avec une
        // barre quasi pleine. C'est exactement le symptôme signalé (RFR-06).
        if !hasMarkedAsWatched && progress >= Self.watchedOnCloseThreshold {
            hasMarkedAsWatched = true
            Logger.info("[Player] Fermeture à \(Int(progress * 100))% → marqué comme vu")
            return FinalReport(
                itemId: currentItem.id, userId: userId,
                ticks: player.positionTicks, markPlayed: true)
        }

        if hasMarkedAsWatched {
            return FinalReport(
                itemId: currentItem.id, userId: userId,
                ticks: player.positionTicks, markPlayed: true)
        }

        // Threshold: Don't save if < 30s AND < 2% progress (unless user seeked)
        let minTimeThreshold: TimeInterval = 30
        let minProgressThreshold: Double = 0.02

        if !userDidSeek && player.currentTime < minTimeThreshold && progress < minProgressThreshold
        {
            Logger.debug(
                "[Player] Skipping progress report: \(Int(player.currentTime))s / \(Int(progress * 100))%"
            )
            return nil
        }

        Logger.info(
            "[Player] Reporting playback stopped at \(Int(player.currentTime))s (\(Int(progress * 100))%)"
        )
        return FinalReport(
            itemId: currentItem.id, userId: userId,
            ticks: player.positionTicks, markPlayed: false)
    }

    /// Envoie le rapport final et **attend** la réponse du serveur.
    private static func submit(_ report: FinalReport?) async {
        guard let report else { return }

        if report.markPlayed {
            try? await JellyfinAPI.shared.markPlayed(
                itemId: report.itemId, userId: report.userId)
        }

        await JellyfinAPI.shared.reportPlaybackStopped(
            itemId: report.itemId,
            userId: report.userId,
            ticks: report.markPlayed ? 0 : report.ticks
        )
    }

    // MARK: - Episode Navigation

    /// Passe automatiquement le générique d'ouverture, si l'utilisateur l'a
    /// demandé dans les Réglages — la clé existait, personne ne la lisait (UX-01).
    func autoSkipIntroIfNeeded() {
        guard AppSettings.skipIntroAutomatically,
            let segment = currentSkipSegment,
            segment.type == .intro,
            !hasAutoSkippedIntro
        else { return }

        hasAutoSkippedIntro = true
        skipCurrentSegment()
    }

    func checkProgressForNextEpisode() {
        guard player.duration > 0 else { return }

        let progress = player.currentTime / player.duration

        // Check if in outro segment - trigger next episode overlay early
        if let segment = currentSkipSegment, segment.type == .outro {
            hasReachedEndThreshold = true  // Track this for late episode loading
            if !hasMarkedAsWatched {
                markAsWatched()
            }
            triggerNextEpisodeOverlayIfNeeded()
            return
        }

        // At 93% progress, mark as watched and show next episode overlay
        if progress >= 0.93 {
            hasReachedEndThreshold = true  // Track this for late episode loading
            if !hasMarkedAsWatched {
                markAsWatched()
            }
            triggerNextEpisodeOverlayIfNeeded()
        }
    }

    /// Show next episode overlay and start countdown if conditions are met
    private func triggerNextEpisodeOverlayIfNeeded() {
        guard nextEpisode != nil else {
            Logger.debug("[Player] No next episode available for overlay")
            return
        }
        guard !showNextEpisodeOverlay else {
            // Already showing
            return
        }
        guard !hasDismissedNextEpisodeOverlay else {
            // L'utilisateur a fait « Annuler » : on ne le redemande plus.
            return
        }
        // Les deux réglages « Afficher overlay » et « Lecture automatique »
        // n'avaient aucun effet (UX-01)
        guard AppSettings.showNextEpisodeOverlay || AppSettings.autoPlayNextEpisode else {
            return
        }

        if AppSettings.showNextEpisodeOverlay {
            Logger.info("[Player] Showing next episode overlay")
            withAnimation(.easeInOut(duration: 0.3)) {
                showNextEpisodeOverlay = true
            }
        }

        if AppSettings.autoPlayNextEpisode {
            startCountdown()
        }
    }

    /// Called when media playback ends
    func handleMediaEnded() {
        Logger.debug(
            "[Player] handleMediaEnded() called - allEpisodes: \(allEpisodes.count), nextEpisode: \(nextEpisode?.name ?? "nil")"
        )

        // On ne ferme le lecteur que si la lecture est vraiment au bout.
        //
        // L'ancien garde-fou — `progress > 0.85 || hasMarkedAsWatched` — laissait
        // passer deux cas. À 85 %, il reste plus de dix minutes d'un film : un
        // événement de fin parasite fermait la vidéo en pleine scène. Et surtout
        // `hasMarkedAsWatched` devient vrai dès l'entrée dans le générique de
        // fin ; à partir de là le garde-fou était neutralisé et *n'importe quel*
        // incident de flux suffisait à sortir de la vidéo.
        let remaining = player.duration - player.currentTime
        let progress = player.duration > 0 ? player.currentTime / player.duration : 0
        guard player.duration > 0, remaining <= Self.endOfMediaTolerance else {
            Logger.warning(
                "[Player] Fin ignorée : il reste \(Int(remaining))s (\(Int(progress * 100)) %)")
            return
        }

        Logger.info(
            "[Player] Media ended at \(Int(player.currentTime))s / \(Int(player.duration))s (\(Int(progress * 100))%)"
        )

        if let next = nextEpisode, !hasDismissedNextEpisodeOverlay {
            // Auto-play next episode
            Logger.info("[Player] Auto-playing next episode: \(next.name)")
            playNextEpisode()
        } else {
            // Pas d'épisode suivant, ou l'utilisateur l'a refusé : on ferme le
            // lecteur et on revient à l'écran précédent.
            Logger.info(
                "[Player] Dismissing player (next episode: \(nextEpisode == nil ? "aucun" : "refusé"))"
            )
            onDismiss?()
        }
    }

    private func markAsWatched() {
        guard !hasMarkedAsWatched else { return }
        hasMarkedAsWatched = true

        Task {
            do {
                try await JellyfinAPI.shared.markPlayed(itemId: currentItem.id, userId: userId)
                Logger.success("[VideoPlayer] Marked as watched: \(currentItem.name)")
            } catch {
                Logger.error("[VideoPlayer] Failed to mark as watched: \(error)")
            }
        }
    }

    private func startCountdown() {
        nextEpisodeCountdown = 10
        countdownTask?.cancel()
        countdownTask = Task {
            while !Task.isCancelled && nextEpisodeCountdown > 0 {
                try? await Task.sleep(for: .seconds(1))
                guard !Task.isCancelled else { break }
                nextEpisodeCountdown -= 1
            }
            if !Task.isCancelled && nextEpisodeCountdown <= 0 {
                playNextEpisode()
            }
        }
    }

    func playNextEpisode() {
        guard let next = nextEpisode else { return }
        countdownTask?.cancel()

        withAnimation(.easeInOut(duration: 0.3)) {
            showNextEpisodeOverlay = false
        }

        Logger.info("[VideoPlayer] Playing next episode: \(next.name)")
        onPlayNext?(next)
    }

    func playPreviousEpisode() {
        guard let prev = previousEpisode else { return }
        Logger.info("[VideoPlayer] Playing previous episode: \(prev.name)")
        onPlayPrevious?(prev)
    }

    func cancelNextEpisode() {
        countdownTask?.cancel()
        hasDismissedNextEpisodeOverlay = true
        withAnimation(.easeInOut(duration: 0.3)) {
            showNextEpisodeOverlay = false
        }
    }

    // MARK: - Media Keys

    private func setupMediaKeyHandler() {
        let handler = MediaKeyHandler.shared

        handler.onTogglePlayPause = { [weak self] in
            self?.player.togglePlayPause()
        }

        handler.onPlay = { [weak self] in
            self?.player.play()
        }

        handler.onPause = { [weak self] in
            self?.player.pause()
        }

        // Les touches média sautaient de 10 s en dur, sans suivre le réglage
        // appliqué aux boutons et aux flèches.
        handler.onSeekForward = { [weak self] in
            guard let self else { return }
            self.player.seekBy(seconds: AppSettings.seekStepSeconds)
            self.userDidSeek = true
        }

        handler.onSeekBackward = { [weak self] in
            guard let self else { return }
            self.player.seekBy(seconds: -AppSettings.seekStepSeconds)
            self.userDidSeek = true
        }

        handler.onNextTrack = { [weak self] in
            guard let self, let next = self.nextEpisode else { return }
            self.onPlayNext?(next)
        }

        handler.onPreviousTrack = { [weak self] in
            guard let self, let prev = self.previousEpisode else { return }
            self.onPlayPrevious?(prev)
        }

        handler.activate()
    }

    // MARK: - Dismiss

    func dismiss() {
        Logger.info("[VideoPlayer] Back button pressed")
        // Le rapport est capturé ici et envoyé par `onDisappear`, qui l'attend
        // avant de prévenir la vue parente (RFR-05).
        let report = makeFinalReport()
        player.stop()
        onDismiss?()

        pendingReportTask = Task { await Self.submit(report) }
    }

    // MARK: - Time Formatting

    func formatTime(_ time: TimeInterval) -> String {
        let hours = Int(time) / 3600
        let minutes = (Int(time) % 3600) / 60
        let seconds = Int(time) % 60

        if hours > 0 {
            return String(format: "%d:%02d:%02d", hours, minutes, seconds)
        }
        return String(format: "%d:%02d", minutes, seconds)
    }
}
