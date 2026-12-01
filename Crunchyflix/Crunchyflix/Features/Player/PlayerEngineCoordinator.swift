//
//  PlayerEngineCoordinator.swift
//  Crunchyflix
//
//  Manages player engine selection with automatic fallback
//  Primary: libmpv | Fallback: VLCKit
//

import Observation
import SwiftUI

// MARK: - Player Engine Coordinator

/// Coordinates between mpv (primary) and VLC (fallback) players
/// Automatically falls back to VLC if mpv initialization fails
@MainActor
@Observable
final class PlayerEngineCoordinator {

    // MARK: - Properties

    /// The currently active player engine
    private(set) var activeEngine: any PlayerEngine

    /// The underlying VLC player (lazy - only created when needed as fallback)
    private var _vlcEngine: VLCPlayerWrapper?
    private var vlcEngine: VLCPlayerWrapper {
        if _vlcEngine == nil {
            _vlcEngine = VLCPlayerWrapper()
            Logger.debug("[PlayerEngine] VLC fallback initialized (lazy)")
        }
        return _vlcEngine!
    }

    /// The underlying mpv player (nil if unavailable/failed)
    private var mpvEngine: MPVPlayerWrapper?

    /// Whether we're using the fallback (VLC) engine
    var isFallbackActive: Bool {
        activeEngine is VLCPlayerWrapper
    }

    /// Name of the currently active engine
    var activeEngineName: String {
        isFallbackActive ? "VLCKit" : "libmpv"
    }

    // MARK: - State Forwarding (from active engine)

    var isPlaying: Bool { activeEngine.isPlaying }
    var currentTime: TimeInterval { activeEngine.currentTime }
    var duration: TimeInterval { activeEngine.duration }
    var isBuffering: Bool { activeEngine.isBuffering }
    var hasError: Bool { activeEngine.hasError }
    var errorMessage: String? { activeEngine.errorMessage }
    var isSeekable: Bool { activeEngine.isSeekable }
    var isEnded: Bool { activeEngine.isEnded }
    var volume: Float { activeEngine.volume }
    var isMuted: Bool { activeEngine.isMuted }
    var subtitleTracks: [TrackInfo] { activeEngine.subtitleTracks }
    var audioTracks: [TrackInfo] { activeEngine.audioTracks }
    var currentSubtitleIndex: Int { activeEngine.currentSubtitleIndex }
    var currentAudioIndex: Int { activeEngine.currentAudioIndex }
    var positionTicks: Int64 { activeEngine.positionTicks }

    // MARK: - Initialization

    init() {
        // PERFORMANCE: VLC is now lazy-initialized, only created when actually used as fallback
        // This saves ~50MB RAM and avoids log spam when MPV is the primary engine

        // Le réglage « Lecteur vidéo » est enfin lu (UX-01). Il ne propose plus
        // qu'AVPlayer/MPV — deux choix dont l'un n'existait pas — mais mpv et
        // VLC, les deux moteurs réellement implémentés.
        if PlayerType.preferred == .vlc {
            let vlc = VLCPlayerWrapper()
            self.mpvEngine = nil
            self._vlcEngine = vlc
            self.activeEngine = vlc
            Logger.info("[PlayerEngine] VLCKit choisi dans les Réglages")
            return
        }

        // Primary: Try MPV first, fallback to VLC if it fails
        do {
            let mpv = try MPVPlayerWrapper()
            self.mpvEngine = mpv
            self.activeEngine = mpv
            Logger.success("[PlayerEngine] 🎬 Using libmpv (primary)")
        } catch {
            // Fallback to VLC - create directly (can't use computed vlcEngine before init complete)
            self.mpvEngine = nil
            let vlc = VLCPlayerWrapper()
            self._vlcEngine = vlc
            self.activeEngine = vlc
            Logger.warning(
                "[PlayerEngine] ⚠️ mpv unavailable: \(error.localizedDescription). Using VLC fallback."
            )
        }
    }

    // MARK: - Engine Switching

    /// Switch to VLC fallback engine
    func switchToFallback() {
        guard !isFallbackActive else { return }

        Logger.warning("[PlayerEngine] Switching to VLC fallback")
        mpvEngine?.cleanup()
        activeEngine = vlcEngine
    }

    /// Attempt to switch back to mpv
    func attemptMpvReactivation() {
        guard isFallbackActive else { return }

        do {
            let mpv = try MPVPlayerWrapper()
            _vlcEngine?.cleanup()
            self.mpvEngine = mpv
            self.activeEngine = mpv
            Logger.success("[PlayerEngine] Reactivated libmpv")
        } catch {
            Logger.warning("[PlayerEngine] mpv reactivation failed: \(error.localizedDescription)")
        }
    }

    // MARK: - PlayerEngine Protocol Forwarding

    func loadMedia(url: URL, startTime: TimeInterval) {
        activeEngine.loadMedia(url: url, startTime: startTime)
    }

    func play() {
        activeEngine.play()
    }

    func pause() {
        activeEngine.pause()
    }

    func togglePlayPause() {
        activeEngine.togglePlayPause()
    }

    func stop() {
        activeEngine.stop()
    }

    func cleanup() {
        mpvEngine?.cleanup()
        _vlcEngine?.cleanup()  // Only cleanup if VLC was actually created
    }

    func seek(to position: Float) {
        activeEngine.seek(to: position)
    }

    func seekBy(seconds: TimeInterval) {
        activeEngine.seekBy(seconds: seconds)
    }

    func setVolume(_ value: Float) {
        activeEngine.setVolume(value)
    }

    func toggleMute() {
        activeEngine.toggleMute()
    }

    func selectSubtitle(index: Int) {
        activeEngine.selectSubtitle(index: index)
    }

    func selectAudio(index: Int) {
        activeEngine.selectAudio(index: index)
    }

    func setPlaybackRate(_ rate: Float) {
        activeEngine.setPlaybackRate(rate)
    }

    func makePlayerView() -> AnyView {
        activeEngine.makePlayerView()
    }
}
