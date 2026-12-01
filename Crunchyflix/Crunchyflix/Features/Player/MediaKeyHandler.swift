//
//  MediaKeyHandler.swift
//  Crunchyflix
//
//  Gère les touches média du clavier macOS (Play/Pause/Next/Prev)
//  Permet de contrôler le lecteur même si l'app n'est pas au premier plan
//

import Combine
import Foundation
import MediaPlayer

/// Gestionnaire des touches média macOS pour contrôler la lecture
/// Utilise MPRemoteCommandCenter pour intercepter les touches F7/F8/F9
@MainActor
final class MediaKeyHandler: ObservableObject {

    static let shared = MediaKeyHandler()

    // Callbacks pour les commandes
    var onPlay: (() -> Void)?
    var onPause: (() -> Void)?
    var onTogglePlayPause: (() -> Void)?
    var onNextTrack: (() -> Void)?
    var onPreviousTrack: (() -> Void)?
    var onSeekForward: (() -> Void)?
    var onSeekBackward: (() -> Void)?

    // Now Playing Info
    @Published var nowPlayingTitle: String = ""
    @Published var nowPlayingSubtitle: String = ""
    @Published var nowPlayingDuration: TimeInterval = 0
    @Published var nowPlayingCurrentTime: TimeInterval = 0
    @Published var isPlaying: Bool = false

    private let commandCenter = MPRemoteCommandCenter.shared()
    private let nowPlayingInfoCenter = MPNowPlayingInfoCenter.default()

    private init() {}

    /// Active l'écoute des touches média
    func activate() {
        #if os(macOS)
            // Play command
            commandCenter.playCommand.isEnabled = true
            commandCenter.playCommand.addTarget { [weak self] _ in
                self?.onPlay?()
                return .success
            }

            // Pause command
            commandCenter.pauseCommand.isEnabled = true
            commandCenter.pauseCommand.addTarget { [weak self] _ in
                self?.onPause?()
                return .success
            }

            // Toggle Play/Pause command
            commandCenter.togglePlayPauseCommand.isEnabled = true
            commandCenter.togglePlayPauseCommand.addTarget { [weak self] _ in
                self?.onTogglePlayPause?()
                return .success
            }

            // Next track command
            commandCenter.nextTrackCommand.isEnabled = true
            commandCenter.nextTrackCommand.addTarget { [weak self] _ in
                self?.onNextTrack?()
                return .success
            }

            // Previous track command
            commandCenter.previousTrackCommand.isEnabled = true
            commandCenter.previousTrackCommand.addTarget { [weak self] _ in
                self?.onPreviousTrack?()
                return .success
            }

            // Skip forward command (15s)
            commandCenter.skipForwardCommand.isEnabled = true
            commandCenter.skipForwardCommand.preferredIntervals = [10]
            commandCenter.skipForwardCommand.addTarget { [weak self] _ in
                self?.onSeekForward?()
                return .success
            }

            // Skip backward command (15s)
            commandCenter.skipBackwardCommand.isEnabled = true
            commandCenter.skipBackwardCommand.preferredIntervals = [10]
            commandCenter.skipBackwardCommand.addTarget { [weak self] _ in
                self?.onSeekBackward?()
                return .success
            }

            Logger.player("Activated media key handling")
        #endif
    }

    /// Désactive l'écoute des touches média
    func deactivate() {
        #if os(macOS)
            commandCenter.playCommand.removeTarget(nil)
            commandCenter.pauseCommand.removeTarget(nil)
            commandCenter.togglePlayPauseCommand.removeTarget(nil)
            commandCenter.nextTrackCommand.removeTarget(nil)
            commandCenter.previousTrackCommand.removeTarget(nil)
            commandCenter.skipForwardCommand.removeTarget(nil)
            commandCenter.skipBackwardCommand.removeTarget(nil)

            // Clear now playing info
            nowPlayingInfoCenter.nowPlayingInfo = nil

            Logger.player("Deactivated media key handling")
        #endif
    }

    /// Met à jour les informations "Now Playing" affichées dans le Control Center
    func updateNowPlayingInfo(
        title: String,
        subtitle: String? = nil,
        duration: TimeInterval,
        currentTime: TimeInterval,
        isPlaying: Bool,
        artworkData: Data? = nil
    ) {
        #if os(macOS)
            var info: [String: Any] = [
                MPMediaItemPropertyTitle: title,
                MPMediaItemPropertyPlaybackDuration: duration,
                MPNowPlayingInfoPropertyElapsedPlaybackTime: currentTime,
                MPNowPlayingInfoPropertyPlaybackRate: isPlaying ? 1.0 : 0.0,
                MPMediaItemPropertyMediaType: MPMediaType.movie.rawValue,
            ]

            if let subtitle = subtitle {
                info[MPMediaItemPropertyArtist] = subtitle
            }

            nowPlayingInfoCenter.nowPlayingInfo = info

            // Update published properties
            self.nowPlayingTitle = title
            self.nowPlayingSubtitle = subtitle ?? ""
            self.nowPlayingDuration = duration
            self.nowPlayingCurrentTime = currentTime
            self.isPlaying = isPlaying
        #endif
    }
}
