//
//  VideoPlayerView.swift
//  Crunchyflix
//
//  Cinema Class Video Player with MVVM Architecture
//  macOS Native - VLCKit Integration
//

import SwiftUI

// MARK: - Video Player View

/// Cinema-class video player following macOS HIG.
/// Uses MVVM architecture with PlayerViewModel for all business logic.
struct VideoPlayerView: View {

    // MARK: - Properties

    let item: JellyfinItem
    var onDismiss: () -> Void = {}
    var onPlaybackEnded: (() -> Void)? = nil

    // Episode Navigation
    var allEpisodes: [JellyfinItem] = []
    var onPlayNext: ((JellyfinItem) -> Void)? = nil
    var onPlayPrevious: ((JellyfinItem) -> Void)? = nil

    // MARK: - ViewModel

    @State private var viewModel: PlayerViewModel

    // MARK: - Local UI State (not part of business logic)

    @State private var isHoveringPlayPause = false

    // MARK: - Initialization

    init(
        item: JellyfinItem,
        onDismiss: @escaping () -> Void = {},
        onPlaybackEnded: (() -> Void)? = nil,
        allEpisodes: [JellyfinItem] = [],
        onPlayNext: ((JellyfinItem) -> Void)? = nil,
        onPlayPrevious: ((JellyfinItem) -> Void)? = nil,
        preferredAudioIndex: Int? = nil,
        preferredSubtitleIndex: Int? = nil
    ) {
        self.item = item
        self.onDismiss = onDismiss
        self.onPlaybackEnded = onPlaybackEnded
        self.allEpisodes = allEpisodes
        self.onPlayNext = onPlayNext
        self.onPlayPrevious = onPlayPrevious

        // Initialize ViewModel
        _viewModel = State(
            initialValue: PlayerViewModel(
                item: item,
                allEpisodes: allEpisodes,
                preferredAudioIndex: preferredAudioIndex,
                preferredSubtitleIndex: preferredSubtitleIndex
            ))
    }

    // MARK: - Body

    var body: some View {
        ZStack {
            // Video Layer
            videoLayer

            // Loading Overlay
            if viewModel.isLoading {
                loadingOverlay
                    .allowsHitTesting(false)
            }

            // Error Overlay
            if let error = viewModel.loadError {
                errorOverlay(error)
            }

            // Controls Overlay (floating HUD)
            if viewModel.showControls && !viewModel.isLoading && viewModel.loadError == nil {
                controlsOverlay
                    .transition(
                        .opacity.animation(.easeInOut(duration: PlayerMetrics.animationDuration)))
            }

            // Skip Intro/Outro Button (always visible when in segment, regardless of controls)
            if viewModel.showSkipButton {
                VStack {
                    Spacer()
                    HStack {
                        Spacer()
                        Button(action: { viewModel.skipCurrentSegment() }) {
                            HStack(spacing: 8) {
                                Image(systemName: "forward.fill")
                                    .font(.clashDisplay(.semibold, size: 14))
                                Text(viewModel.skipButtonLabel)
                                    .font(.clashDisplay(.semibold, size: 14))
                            }
                            .padding(.horizontal, 20)
                            .padding(.vertical, 12)
                            .background(.ultraThinMaterial)
                            .background(Color.white.opacity(0.1))
                            .clipShape(Capsule())
                            .overlay(
                                Capsule().stroke(Color.white.opacity(0.3), lineWidth: 1)
                            )
                            .shadow(color: .black.opacity(0.3), radius: 8, y: 4)
                        }
                        .buttonStyle(.plain)
                        .foregroundColor(.white)
                    }
                    .padding(.trailing, 40)
                    .padding(.bottom, 120)  // Above the player controls
                }
                .transition(.move(edge: .trailing).combined(with: .opacity))
                .animation(
                    .spring(response: 0.4, dampingFraction: 0.8), value: viewModel.showSkipButton)
            }

            // Next Episode Overlay
            if viewModel.showNextEpisodeOverlay, let next = viewModel.nextEpisode {
                NextEpisodeOverlayView(
                    episode: next,
                    countdown: viewModel.nextEpisodeCountdown,
                    onPlay: { viewModel.playNextEpisode() },
                    onCancel: { viewModel.cancelNextEpisode() }
                )
                .transition(.move(edge: .bottom).combined(with: .opacity))
            }

            // Menus
            if viewModel.showSubtitleMenu {
                TrackMenuOverlay(
                    title: "Sous-titres",
                    tracks: viewModel.player.subtitleTracks,
                    currentIndex: viewModel.player.currentSubtitleIndex,
                    onSelect: { index in
                        viewModel.player.selectSubtitle(index: index)
                        viewModel.showSubtitleMenu = false
                    },
                    onClose: { viewModel.showSubtitleMenu = false }
                )
            }

            if viewModel.showAudioMenu {
                TrackMenuOverlay(
                    title: "Piste audio",
                    tracks: viewModel.player.audioTracks,
                    currentIndex: viewModel.player.currentAudioIndex,
                    onSelect: { index in
                        viewModel.player.selectAudio(index: index)
                        viewModel.showAudioMenu = false
                    },
                    onClose: { viewModel.showAudioMenu = false }
                )
            }

            if viewModel.showSettingsMenu {
                SettingsMenuOverlay(
                    currentSpeed: viewModel.playbackSpeed,
                    speedOptions: viewModel.speedOptions,
                    onSelectSpeed: { speed in
                        viewModel.setPlaybackSpeed(speed)
                    },
                    onClose: { viewModel.showSettingsMenu = false }
                )
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .background(Color.black)
        .transformEnvironment(\.colorScheme) { scheme in
            if ThemeManager.shared.currentSkin == .obsidian { scheme = .dark }
        }
        .ignoresSafeArea()
        // Lifecycle
        .onAppear {
            setupCallbacks()
            viewModel.onAppear()
        }
        .onDisappear {
            viewModel.onDisappear()
        }
        // State observers
        .onChange(of: viewModel.player.isPlaying) { _, isPlaying in
            if isPlaying {
                viewModel.scheduleHideControls()
            }
        }
        .onChange(of: viewModel.player.currentTime) { oldValue, newValue in
            // PERFORMANCE: Throttle from 60x/s to 1x/s by checking only on second change
            // This reduces CPU overhead by ~98% while still detecting 93% threshold
            if Int(newValue) != Int(oldValue) {
                viewModel.autoSkipIntroIfNeeded()
                viewModel.checkProgressForNextEpisode()
            }
        }
        .onChange(of: viewModel.player.isEnded) { _, ended in
            if ended {
                viewModel.handleMediaEnded()
            }
        }
        // Sync allEpisodes when they're loaded after player creation (race condition fix)
        .onChange(of: allEpisodes) { _, newEpisodes in
            // Always update if new episodes are available (not just when empty)
            if !newEpisodes.isEmpty {
                let previousCount = viewModel.allEpisodes.count
                viewModel.allEpisodes = newEpisodes
                Logger.debug(
                    "[VideoPlayer] allEpisodes updated: \(previousCount) -> \(newEpisodes.count), currentItem can find index: \(newEpisodes.firstIndex(where: { $0.id == viewModel.currentItem.id }) != nil)"
                )
            }
        }
        .onChange(of: viewModel.showControls) { _, showControls in
            // Hide cursor when controls disappear (native macOS behavior)
            NSCursor.setHiddenUntilMouseMoves(!showControls)
        }
    }

    // MARK: - Setup

    private func setupCallbacks() {
        viewModel.onDismiss = onDismiss
        viewModel.onPlaybackEnded = onPlaybackEnded
        viewModel.onPlayNext = onPlayNext
        viewModel.onPlayPrevious = onPlayPrevious
    }

    // MARK: - Video Layer

    private var videoLayer: some View {
        // Use coordinator's makePlayerView() which returns the correct view for active engine
        viewModel.coordinator.makePlayerView()
            .background(Color.black)
            .contentShape(Rectangle())
            // Keyboard shortcuts attached directly to the video view
            .focusable()
            .focusEffectDisabled()
            .onKeyPress(.space) {
                viewModel.togglePlayPause()
                return .handled
            }
            .onKeyPress(.escape) {
                viewModel.dismiss()
                return .handled
            }
            .onKeyPress(.leftArrow) {
                viewModel.seekBackward()
                return .handled
            }
            .onKeyPress(.rightArrow) {
                viewModel.seekForward()
                return .handled
            }
            .onKeyPress(.upArrow) {
                viewModel.adjustVolume(delta: Constants.Player.volumeStep)
                return .handled
            }
            .onKeyPress(.downArrow) {
                viewModel.adjustVolume(delta: -Constants.Player.volumeStep)
                return .handled
            }
            .onKeyPress("f") {
                viewModel.toggleFullscreen()
                return .handled
            }
            .onKeyPress("m") {
                viewModel.player.toggleMute()
                return .handled
            }
            // Gestures
            .onTapGesture(count: 2) {
                viewModel.toggleFullscreen()
            }
            .onTapGesture(count: 1) {
                viewModel.toggleControls()
            }
            .onHover { hovering in
                if hovering {
                    viewModel.showControlsTemporarily()
                }
            }
    }

    // MARK: - Loading Overlay

    private var loadingOverlay: some View {
        ZStack {
            Color.black.opacity(0.7)

            VStack(spacing: 20) {
                ProgressView()
                    .scaleEffect(2)
                    .tint(.white)

                Text(viewModel.player.isBuffering ? "Mise en mémoire tampon..." : "Chargement...")
                    .font(.clashDisplay(.regular, size: 16))
                    .foregroundColor(.white.opacity(0.8))
            }
        }
    }

    // MARK: - Error Overlay

    private func errorOverlay(_ message: String) -> some View {
        ZStack {
            Color.black.opacity(0.9)

            VStack(spacing: 20) {
                Image(systemName: "exclamationmark.triangle.fill")
                    .font(.clashDisplay(.regular, size: 50))
                    .foregroundColor(.playerAccent)

                Text("Erreur de lecture")
                    .font(.clashDisplay(.bold, size: 24))
                    .foregroundColor(.white)

                Text(message)
                    .font(.clashDisplay(.regular, size: 16))
                    .foregroundColor(.white.opacity(0.7))
                    .multilineTextAlignment(.center)

                Button("Réessayer") {
                    viewModel.loadError = nil
                    viewModel.onAppear()
                }
                .buttonStyle(.cinemaPrimary)
                .padding(.top, 10)
            }
            .padding(40)
        }
    }

    // MARK: - Controls Overlay (Floating HUD)

    private var controlsOverlay: some View {
        ZStack {
            // Top gradient (non-interactive)
            VStack {
                LinearGradient(
                    colors: [.black.opacity(0.7), .clear],
                    startPoint: .top,
                    endPoint: .bottom
                )
                .frame(height: 120)

                Spacer()
            }
            .allowsHitTesting(false)

            // Bottom gradient (non-interactive)
            VStack {
                Spacer()

                LinearGradient(
                    colors: [.clear, .black.opacity(0.85)],
                    startPoint: .top,
                    endPoint: .bottom
                )
                .frame(height: 200)
            }
            .allowsHitTesting(false)

            // Top Bar
            VStack {
                topBar
                Spacer()
            }

            // Center Controls
            centerControls

            // Bottom Controls
            VStack {
                Spacer()
                bottomControls
            }
        }
    }

    // MARK: - Top Bar

    private var topBar: some View {
        HStack(spacing: PlayerMetrics.controlSpacing) {
            // Back button
            PlayerIconButton(icon: "chevron.left", size: .regular, accessibilityLabel: "Retour") {
                viewModel.dismiss()
            }

            // Title and metadata
            VStack(alignment: .leading, spacing: 4) {
                Text(item.name)
                    .font(.clashDisplay(.semibold, size: 20))
                    .foregroundColor(.white)
                    .lineLimit(1)

                if let seriesName = item.seriesName {
                    Text(seriesName)
                        .font(.clashDisplay(.regular, size: 14))
                        .foregroundColor(.white.opacity(0.7))
                }
            }

            Spacer()
        }
        .padding(.horizontal, PlayerMetrics.hudMargin)
        .padding(.top, 50)
    }

    // MARK: - Center Controls

    private var centerControls: some View {
        HStack(spacing: 40) {
            // Skip backward
            PlayerIconButton(
                icon: "gobackward.10", size: .regular,
                accessibilityLabel: "Reculer de 10 secondes"
            ) {
                viewModel.seekBackward()
            }

            // Play/Pause (large)
            CenterPlayPauseButton(
                isPlaying: viewModel.player.isPlaying,
                action: {
                    withAnimation(.spring(response: 0.3)) {
                        viewModel.togglePlayPause()
                    }
                    if viewModel.player.isPlaying {
                        viewModel.scheduleHideControls()
                    }
                }
            )

            // Skip forward
            PlayerIconButton(
                icon: "goforward.10", size: .regular,
                accessibilityLabel: "Avancer de 10 secondes"
            ) {
                viewModel.seekForward()
            }
        }
    }

    // MARK: - Bottom Controls

    private var bottomControls: some View {
        VStack(spacing: 16) {
            // Progress bar (isolated for performance)
            PlayerProgressBarView(
                currentTime: viewModel.player.currentTime,
                duration: viewModel.player.duration,
                onSeek: { position in
                    viewModel.seek(to: position)
                }
            )

            // Control buttons row
            HStack(spacing: PlayerMetrics.controlSpacing) {
                // Left: Episode navigation + Time display
                HStack(spacing: 12) {
                    // Previous Episode button (compact)
                    if viewModel.hasPreviousEpisode {
                        Button(action: { viewModel.playPreviousEpisode() }) {
                            Image(systemName: "backward.end.fill")
                                .font(.clashDisplay(.regular, size: 14))
                                .foregroundColor(.white.opacity(0.8))
                        }
                        .buttonStyle(.plain)
                        .help("Épisode précédent")
                    }

                    // Time display
                    HStack(spacing: 6) {
                        Text(viewModel.formatTime(viewModel.player.currentTime))
                            .font(.system(size: 14, weight: .medium).monospacedDigit())
                            .foregroundColor(.white)

                        Text("/")
                            .foregroundColor(.white.opacity(0.5))

                        Text(viewModel.formatTime(viewModel.player.duration))
                            .font(.system(size: 14).monospacedDigit())
                            .foregroundColor(.white.opacity(0.7))
                    }

                    // Next Episode button (compact)
                    if viewModel.hasNextEpisode {
                        Button(action: { viewModel.playNextEpisode() }) {
                            Image(systemName: "forward.end.fill")
                                .font(.clashDisplay(.regular, size: 14))
                                .foregroundColor(.white.opacity(0.8))
                        }
                        .buttonStyle(.plain)
                        .help("Épisode suivant")
                    }

                    // Estimated end time
                    if viewModel.player.duration > 0 {
                        Text("• Fin à \(viewModel.estimatedEndTime)")
                            .font(.clashDisplay(.regular, size: 12))
                            .foregroundColor(.white.opacity(0.5))
                    }
                }
                .frame(minWidth: 200, alignment: .leading)

                Spacer()

                // Right: Controls
                HStack(spacing: PlayerMetrics.compactSpacing) {
                    // Subtitles
                    PlayerTextButton(
                        icon: "captions.bubble",
                        label: viewModel.selectedSubtitleName,
                        accessibilityName: "Sous-titres"
                    ) {
                        viewModel.showSubtitleMenu.toggle()
                    }

                    // Audio
                    PlayerTextButton(
                        icon: "waveform",
                        label: viewModel.selectedAudioName,
                        accessibilityName: "Piste audio"
                    ) {
                        viewModel.showAudioMenu.toggle()
                    }

                    // Volume
                    PlayerVolumeControl(
                        volume: viewModel.player.volume,
                        isMuted: viewModel.player.isMuted,
                        volumeIcon: viewModel.volumeIcon,
                        onToggleMute: { viewModel.player.toggleMute() },
                        onSetVolume: { viewModel.setVolume($0) }
                    )

                    // Settings
                    PlayerIconButton(
                        icon: "gearshape.fill", size: .small,
                        accessibilityLabel: "Réglages de lecture"
                    ) {
                        viewModel.showSettingsMenu.toggle()
                    }

                    // Fullscreen
                    PlayerIconButton(
                        icon: viewModel.isFullscreen
                            ? "arrow.down.right.and.arrow.up.left"
                            : "arrow.up.left.and.arrow.down.right",
                        size: .small,
                        accessibilityLabel: viewModel.isFullscreen
                            ? "Quitter le plein écran" : "Plein écran"
                    ) {
                        viewModel.toggleFullscreen()
                    }
                }
            }
        }
        .padding(.horizontal, PlayerMetrics.hudMargin)
        .padding(.bottom, 20)
    }
}

// MARK: - Preview

#Preview("Video Player") {
    VideoPlayerView(
        item: JellyfinItem(
            id: "episode1",
            name: "L'attaque des titans - S1E1",
            type: "Episode",
            collectionType: nil,
            runTimeTicks: 1_440_000_000_000,
            imageTags: nil,
            backdropImageTags: nil,
            parentIndexNumber: 1,
            indexNumber: 1,
            parentId: nil,
            productionYear: 2013,
            overview: "Après un siècle de paix, l'humanité fait face à une nouvelle menace.",
            premiereDate: "2013-04-07T00:00:00.0000000Z",
            userData: nil,
            seriesName: "L'attaque des titans",
            seriesId: "aot123",
            seasonId: nil,
            genres: ["Animation", "Action"],
            people: nil,
            officialRating: "TV-MA",
            communityRating: 9.1,
            criticRating: nil,
            tagline: nil,
            status: nil,
            endDate: nil,
            remoteTrailers: nil,
            parentBackdropImageTags: nil,
            seriesPrimaryImageTag: nil,
            parentThumbImageTag: nil,
            parentThumbItemId: nil,
            parentLogoImageTag: nil,
            parentLogoItemId: nil
        )
    )
    .frame(width: 1200, height: 700)
}
