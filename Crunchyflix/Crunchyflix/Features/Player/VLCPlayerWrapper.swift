//
//  VLCPlayerWrapper.swift
//  Crunchyflix
//
//  VLCUI wrapper for SwiftUI integration
//  Uses VLCUI library (same as Swiftfin) for reliable playback
//  Conforms to PlayerEngine protocol for unified player interface
//

import SwiftUI
import VLCUI

// MARK: - VLC Player Wrapper

@MainActor
@Observable
final class VLCPlayerWrapper: PlayerEngine {
    // MARK: - Published State (PlayerEngine Protocol)
    var isPlaying = false
    var currentTime: TimeInterval = 0
    var duration: TimeInterval = 0
    var volume: Float = 1.0
    var isMuted = false
    var isBuffering = false
    var hasError = false
    var errorMessage: String?
    var isSeekable = false
    var isEnded = false

    // Subtitle and Audio tracks
    var subtitleTracks: [TrackInfo] = []
    var audioTracks: [TrackInfo] = []
    var currentSubtitleIndex: Int = -1
    var currentAudioIndex: Int = 0

    // MARK: - VLCUI Proxy (controls player)
    let proxy = VLCVideoPlayer.Proxy()

    // Current media URL for reloading
    private(set) var currentURL: URL?
    private(set) var startPosition: TimeInterval = 0

    // MARK: - Internal Track Info (VLCUI specific)
    private struct VLCTrackInfo {
        let id: Int
        let name: String

        func toTrackInfo() -> TrackInfo {
            TrackInfo(id: id, name: name)
        }
    }

    // Throttle for callbacks
    private var lastUpdateTime: Date = .distantPast
    private let updateInterval: TimeInterval = 0.1  // 10 fps max for UI updates

    // MARK: - Initialization
    init() {
        Logger.debug("[VLCUI] Player wrapper initialized")
    }

    // MARK: - Cleanup
    func cleanup() {
        stop()
        currentURL = nil
    }

    // MARK: - Update from VLCUI callbacks

    /// Called by VLCUI when time/playback info updates
    /// Note: onTicksUpdated is deprecated but still functional in current VLCUI
    func updateFromTicks(milliseconds: Int, info: VLCVideoPlayer.PlaybackInformation) {
        // Throttle updates to prevent UI overload
        let now = Date()
        guard now.timeIntervalSince(lastUpdateTime) >= updateInterval else { return }
        lastUpdateTime = now

        // Update time
        currentTime = Double(milliseconds) / 1000.0
        duration = Double(info.length) / 1000.0
        isSeekable = info.isSeekable

        // Update tracks if available
        updateTracksFromInfo(info)
    }

    /// Called by VLCUI when state changes
    func updateFromState(state: VLCVideoPlayer.State, info: VLCVideoPlayer.PlaybackInformation) {
        switch state {
        case .playing:
            isPlaying = true
            isBuffering = false
            hasError = false
            isEnded = false  // Reset ended flag when playback starts
        case .paused:
            isPlaying = false
            isBuffering = false
        case .buffering:
            isBuffering = true
        case .stopped:
            isPlaying = false
            isBuffering = false
        case .error:
            isPlaying = false
            isBuffering = false
            hasError = true
            errorMessage = "Erreur de lecture"
        case .opening:
            isBuffering = true
        case .ended:
            isPlaying = false
            isBuffering = false
            // Même précaution que côté mpv : `.ended` arrive aussi sur un flux
            // coupé en cours de route, et faisait alors quitter la vidéo.
            if duration > 0 && currentTime >= duration - 2.0 {
                isEnded = true
            } else {
                Logger.warning(
                    "[VLCUI] .ended à \(Int(currentTime))s / \(Int(duration))s — pas une fin de média"
                )
            }
        case .esAdded:
            // Elementary stream added (tracks discovered)
            updateTracksFromInfo(info)
        @unknown default:
            break
        }

        // Update tracks
        updateTracksFromInfo(info)
    }

    /// Extract tracks from PlaybackInformation
    private func updateTracksFromInfo(_ info: VLCVideoPlayer.PlaybackInformation) {
        // Only update if we don't have tracks yet
        guard audioTracks.isEmpty || subtitleTracks.count <= 1 else { return }

        // Audio tracks
        if !info.audioTracks.isEmpty {
            audioTracks = info.audioTracks.map { track in
                TrackInfo(id: track.index, name: track.title)
            }
            Logger.debug("[VLCUI] Loaded \(audioTracks.count) audio tracks")
        }

        // Subtitle tracks (add "Désactivé" option)
        if !info.subtitleTracks.isEmpty {
            var subs = [TrackInfo(id: -1, name: "Désactivé")]
            subs += info.subtitleTracks.map { track in
                TrackInfo(id: track.index, name: track.title)
            }
            subtitleTracks = subs
            Logger.debug("[VLCUI] Loaded \(subtitleTracks.count - 1) subtitle tracks")

            // Piste de sous-titres correspondant au réglage de langue
            autoSelectPreferredSubtitles()
        }
    }

    /// Choisit la piste de sous-titres correspondant à la langue préférée.
    ///
    /// Le repli VLC cherchait le français en dur, quel que soit le réglage :
    /// un utilisateur ayant demandé l'anglais ou « Aucune préférence » se
    /// retrouvait avec des sous-titres français dès que mpv basculait sur VLC.
    private func autoSelectPreferredSubtitles() {
        // « Aucune préférence » : on ne force aucune piste.
        guard let priority = AppSettings.subtitleLanguagePriority else {
            Logger.info("[VLCUI] Aucune langue de sous-titres préférée, pas de sélection forcée")
            return
        }

        // `subtitleLanguagePriority` est une liste ordonnée de codes ISO
        // ("fr,fre,fra,en,eng") : le premier code qui trouve une piste gagne.
        for code in priority.split(separator: ",").map(String.init) {
            for track in subtitleTracks where track.id != -1 {
                if track.name.lowercased().contains(code.lowercased()) {
                    Logger.success("[VLCUI] Sous-titres « \(code) » retenus : \(track.name)")
                    selectSubtitle(index: track.id)
                    return
                }
            }
        }

        // Aucune correspondance : première piste disponible, hors « Désactivé ».
        if subtitleTracks.count > 1 {
            let firstTrack = subtitleTracks[1]
            Logger.info("[VLCUI] Aucune piste dans la langue voulue, repli sur : \(firstTrack.name)")
            selectSubtitle(index: firstTrack.id)
        }
    }

    // MARK: - Public Methods (PlayerEngine Protocol)

    /// Prepare to load media (PlayerEngine protocol)
    func loadMedia(url: URL, startTime: TimeInterval) {
        load(url: url, startTime: startTime)
    }

    /// Prepare to load media (call before adding VLCVideoPlayer to view)
    func load(url: URL, startTime: TimeInterval = 0) {

        // Reset state
        hasError = false
        errorMessage = nil
        isBuffering = true
        subtitleTracks = []
        audioTracks = []
        currentSubtitleIndex = -1
        currentAudioIndex = 0

        currentURL = url
        startPosition = startTime
    }

    /// Start playback
    func play() {
        Logger.player("Play")
        proxy.play()
        isPlaying = true
    }

    /// Pause playback
    func pause() {
        Logger.player("Pause")
        proxy.pause()
        isPlaying = false
    }

    /// Toggle play/pause
    func togglePlayPause() {
        if isPlaying {
            pause()
        } else {
            play()
        }
    }

    /// Stop playback
    func stop() {
        Logger.player("Stop")
        proxy.stop()
        isPlaying = false
        currentTime = 0
    }

    /// Seek to position (0.0 to 1.0)
    func seek(to position: Float) {
        let clampedPosition = max(0, min(1, position))
        let targetSeconds = duration * Double(clampedPosition)

        Logger.debug("[VLCUI] Seeking to \(targetSeconds)s (position \(clampedPosition))")

        // Use VLCUI setTime with Duration (Int seconds)
        proxy.setTime(.seconds(Int(targetSeconds)))

        // Update UI immediately
        currentTime = targetSeconds
    }

    /// Seek by time offset (seconds) - uses native VLCUI jumpForward/jumpBackward
    func seekBy(seconds: TimeInterval) {
        Logger.debug("[VLCUI] SeekBy \(seconds)s from \(currentTime)s")

        // Use native VLCUI jump methods with Duration
        let jumpSeconds = Int(abs(seconds))
        if seconds > 0 {
            proxy.jumpForward(.seconds(jumpSeconds))
        } else {
            proxy.jumpBackward(.seconds(jumpSeconds))
        }

        // Update UI immediately (estimate)
        let newTime = max(0, min(duration, currentTime + seconds))
        currentTime = newTime
    }

    /// Set volume (0.0 to 1.0)
    func setVolume(_ value: Float) {
        volume = value
        // Note: VLCUI doesn't have volume control via proxy, would need to use system volume
    }

    /// Toggle mute
    func toggleMute() {
        isMuted.toggle()
        // Note: VLCUI doesn't have mute control via proxy
    }

    /// Select subtitle track
    func selectSubtitle(index: Int) {
        currentSubtitleIndex = index
        proxy.setSubtitleTrack(.absolute(index))
        Logger.debug("[VLCUI] Selected subtitle track: \(index)")
    }

    /// Select audio track
    func selectAudio(index: Int) {
        currentAudioIndex = index
        proxy.setAudioTrack(.absolute(index))
        Logger.debug("[VLCUI] Selected audio track: \(index)")
    }

    /// Set playback rate (0.5 to 2.0)
    func setPlaybackRate(_ rate: Float) {
        proxy.setRate(.absolute(rate))
        Logger.debug("[VLCUI] Playback rate set to: \(rate)x")
    }

    /// Get current position as ticks (for Jellyfin reporting)
    var positionTicks: Int64 {
        Int64(currentTime * 10_000_000)
    }

    // MARK: - VLCVideoPlayer Configuration

    /// Create VLCVideoPlayer configuration for current media
    func makeConfiguration() -> VLCVideoPlayer.Configuration? {
        guard let url = currentURL else { return nil }

        return VLCVideoPlayer.Configuration(
            url: url,
            autoPlay: true,
            startTime: .seconds(Int(startPosition)),
            options: [
                // Hardware acceleration (VideoToolbox for Apple Silicon)
                "--avcodec-hw": "videotoolbox",
                "--videotoolbox-temp-deinterlace": true,

                // Larger buffers for 4K content
                "--network-caching": 5000,  // 5 seconds for 4K
                "--file-caching": 5000,
                "--live-caching": 5000,

                // Audio buffering to prevent audio glitches
                "--audio-time-stretch": true,
                "--audio-resampler": "soxr",

                // HTTP options
                "--http-reconnect": true,
                "--http-continuous": true,

                // Clock sync improvements
                "--clock-jitter": 0,
                "--clock-synchro": 0,

                // Audio/Video sync
                "--audio-desync": 0,
                "--drop-late-frames": true,
                "--skip-frames": true,

                // Video output optimization
                "--vout": "macosx",
                "--avcodec-fast": true,
                "--avcodec-threads": 0,  // Auto-detect threads
            ]
        )
    }

    // MARK: - PlayerEngine View Factory

    /// Create the player view for SwiftUI embedding (PlayerEngine protocol)
    func makePlayerView() -> AnyView {
        AnyView(VLCUIVideoView(player: self))
    }
}

// MARK: - VLCUI Video View (wrapper for easier integration)

struct VLCUIVideoView: View {
    let player: VLCPlayerWrapper

    var body: some View {
        if let config = player.makeConfiguration() {
            VLCVideoPlayer(configuration: config)
                .proxy(player.proxy)
                .onTicksUpdated { ticks, info in
                    player.updateFromTicks(milliseconds: ticks, info: info)
                }
                .onStateUpdated { state, info in
                    player.updateFromState(state: state, info: info)
                }
        } else {
            Color.black
                .overlay {
                    Text("Chargement...")
                        .foregroundStyle(.white)
                }
        }
    }
}

// MARK: - Preview

#Preview("VLCUI Player") {
    VLCUIVideoView(player: VLCPlayerWrapper())
        .frame(width: 800, height: 450)
        .background(Color.black)
}
