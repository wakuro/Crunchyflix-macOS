//
//  PlayerEngine.swift
//  Crunchyflix
//
//  Protocol abstraction for video players (mpv primary, VLC fallback)
//  Allows seamless switching between player implementations
//

import SwiftUI

// MARK: - Track Info (Shared)

/// Represents a subtitle or audio track
struct TrackInfo: Identifiable, Sendable {
    let id: Int
    let name: String
}

// MARK: - Player Engine Protocol

/// Unified protocol for video player implementations
/// Both MPVPlayerWrapper and VLCPlayerWrapper conform to this protocol
@MainActor
protocol PlayerEngine: AnyObject {

    // MARK: - State Properties

    /// Whether the player is currently playing
    var isPlaying: Bool { get }

    /// Current playback position in seconds
    var currentTime: TimeInterval { get }

    /// Total duration of the media in seconds
    var duration: TimeInterval { get }

    /// Whether the player is buffering
    var isBuffering: Bool { get }

    /// Whether an error occurred
    var hasError: Bool { get }

    /// Error message if hasError is true
    var errorMessage: String? { get }

    /// Whether the media is seekable
    var isSeekable: Bool { get }

    /// Whether playback has ended
    var isEnded: Bool { get }

    /// Current volume (0.0 to 1.0)
    var volume: Float { get }

    /// Whether audio is muted
    var isMuted: Bool { get }

    // MARK: - Tracks

    /// Available subtitle tracks
    var subtitleTracks: [TrackInfo] { get }

    /// Available audio tracks
    var audioTracks: [TrackInfo] { get }

    /// Currently selected subtitle track index (-1 for disabled)
    var currentSubtitleIndex: Int { get }

    /// Currently selected audio track index
    var currentAudioIndex: Int { get }

    /// Current position in Jellyfin ticks (for progress reporting)
    var positionTicks: Int64 { get }

    // MARK: - Lifecycle

    /// Prepare media for playback
    /// - Parameters:
    ///   - url: Media URL
    ///   - startTime: Start position in seconds
    func loadMedia(url: URL, startTime: TimeInterval)

    /// Start or resume playback
    func play()

    /// Pause playback
    func pause()

    /// Toggle between play and pause
    func togglePlayPause()

    /// Stop playback
    func stop()

    /// Release all resources
    func cleanup()

    // MARK: - Seeking

    /// Seek to a position (0.0 to 1.0)
    func seek(to position: Float)

    /// Seek by a time offset in seconds
    func seekBy(seconds: TimeInterval)

    // MARK: - Volume

    /// Set playback volume (0.0 to 1.0)
    func setVolume(_ value: Float)

    /// Toggle mute state
    func toggleMute()

    // MARK: - Tracks

    /// Select a subtitle track by index
    func selectSubtitle(index: Int)

    /// Select an audio track by index
    func selectAudio(index: Int)

    /// Set playback speed (0.5 to 2.0)
    func setPlaybackRate(_ rate: Float)

    // MARK: - View

    /// Create the player view for SwiftUI embedding
    @ViewBuilder func makePlayerView() -> AnyView
}

// MARK: - Player Engine Type

/// Enum to identify which player is active
enum PlayerEngineType: String {
    case mpv = "libmpv"
    case vlc = "VLCKit"
}
