//
//  MPVPlayerWrapper.swift
//  Crunchyflix
//
//  libmpv wrapper with Render API for SwiftUI integration
//  Uses mpv_render_context for GPU-accelerated video output
//  Conforms to PlayerEngine protocol for unified player interface
//
//  REQUIRES: Mpv.xcframework + mpv headers in bridging header
//

import AppKit
import Observation
import SwiftUI

// MARK: - MPV Player Errors

enum MPVPlayerError: LocalizedError {
    case initializationFailed(String)
    case renderContextFailed(String)
    case commandFailed(String)
    case frameworkNotFound

    var errorDescription: String? {
        switch self {
        case .initializationFailed(let msg):
            return "MPV initialization failed: \(msg)"
        case .renderContextFailed(let msg):
            return "Render context creation failed: \(msg)"
        case .commandFailed(let msg):
            return "MPV command failed: \(msg)"
        case .frameworkNotFound:
            return "libmpv.xcframework not found in project"
        }
    }
}

// MARK: - MPV Player Wrapper

/// Native libmpv video player with Render API
/// Uses CVDisplayLink for 120Hz ProMotion synchronization
@MainActor
@Observable
final class MPVPlayerWrapper: PlayerEngine {

    // MARK: - PlayerEngine State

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

    /// Tolérance, en secondes, pour considérer qu'on est réellement en fin de média.
    ///
    /// `keep-open=yes` fait que mpv se met en pause sur la dernière image au lieu
    /// de décharger le fichier : une vraie fin se reconnaît donc à la position,
    /// pas au seul drapeau `eof-reached`, que mpv lève aussi sur un incident de
    /// flux (coupure HTTP, cache vidé) en plein milieu de la lecture.
    private static let endOfMediaTolerance: TimeInterval = 2.0

    /// La position de lecture est-elle réellement à la fin du média ?
    private var isAtRealEnd: Bool {
        guard duration > 0 else { return false }
        return currentTime >= duration - Self.endOfMediaTolerance
    }

    // Tracks
    var subtitleTracks: [TrackInfo] = []
    var audioTracks: [TrackInfo] = []
    var currentSubtitleIndex: Int = -1
    var currentAudioIndex: Int = 0

    // MARK: - MPV Core

    /// MPV handle
    private(set) var mpv: OpaquePointer?

    /// Flag to prevent access after cleanup (thread-safe)
    private var isDestroyed = false

    /// Event observation task
    private var eventTask: Task<Void, Never>?

    /// Relais entre le callback de réveil mpv (thread arbitraire) et la boucle
    /// d'événements Swift.
    private var wakeupBridge: MPVWakeupBridge?

    /// Current media URL
    private(set) var currentURL: URL?

    /// Reference to OpenGL view for FPS updates
    weak var glView: MPVOpenGLView?

    // MARK: - Initialization

    /// Creates a new mpv player instance
    /// - Throws: MPVPlayerError if initialization fails
    init() throws {
        // Create mpv context
        guard let ctx = mpv_create() else {
            throw MPVPlayerError.initializationFailed("mpv_create() returned nil")
        }
        mpv = ctx

        // Set mandatory macOS options BEFORE initialize
        setMandatoryOptions()

        // Initialize mpv
        let initResult = mpv_initialize(ctx)
        guard initResult == 0 else {
            let errorStr = String(cString: mpv_error_string(initResult))
            mpv_destroy(ctx)
            mpv = nil
            throw MPVPlayerError.initializationFailed(errorStr)
        }

        // Observe properties for state updates
        observeProperties()

        // Start event loop
        startEventLoop()

        Logger.success("[MPV] Player initialized successfully!")
    }

    // Note: cleanup() is called by PlayerViewModel.onDisappear()
    // to avoid MainActor isolation issues in deinit

    // MARK: - Private Setup

    /// Set mandatory mpv options for macOS with render API (vo=libmpv)
    private func setMandatoryOptions() {
        guard let mpv = mpv else { return }

        // Video output - use libmpv for render API integration
        // This allows embedding video in NSOpenGLView
        mpv_set_option_string(mpv, "vo", "libmpv")

        // === HARDWARE DECODING ===
        // videotoolbox-copy: Required for Dolby Vision profiles 5/8 on macOS.
        // Copies decoded frames from GPU → CPU → GPU, enabling DV→HDR10 conversion.
        // Slightly slower than zero-copy "videotoolbox" but necessary for DV compatibility.
        // Désactivable dans les Réglages : sur certains fichiers le décodage
        // matériel produit une image noire ou saccadée, et il n'existait aucun
        // moyen de basculer en logiciel sans recompiler.
        if AppSettings.hardwareAcceleration {
            mpv_set_option_string(mpv, "hwdec", "videotoolbox-copy")
            mpv_set_option_string(mpv, "hwdec-codecs", "all")
        } else {
            mpv_set_option_string(mpv, "hwdec", "no")
            Logger.info("[MPV] Décodage matériel désactivé dans les Réglages")
        }

        // Enable video
        mpv_set_option_string(mpv, "vid", "auto")

        // Keep audio working
        mpv_set_option_string(mpv, "ao", "coreaudio")

        // Frame dropping for performance
        mpv_set_option_string(mpv, "framedrop", "decoder+vo")

        // Video sync mode
        mpv_set_option_string(mpv, "video-sync", "audio")

        // === 4K OPTIMIZATIONS (buffer/cache only - safe for subtitles) ===

        // Larger demuxer buffers for 4K streaming (50-80 Mbps content)
        mpv_set_option_string(mpv, "demuxer-max-bytes", "200M")  // 200MB buffer
        mpv_set_option_string(mpv, "demuxer-max-back-bytes", "75M")  // 75MB back buffer
        mpv_set_option_string(mpv, "demuxer-readahead-secs", "15")  // 15 seconds readahead

        // Network streaming cache
        mpv_set_option_string(mpv, "cache", "yes")
        mpv_set_option_string(mpv, "cache-secs", "30")  // 30 seconds cache
        mpv_set_option_string(mpv, "cache-pause-wait", "5")  // Wait 5 secs before pausing
        mpv_set_option_string(mpv, "cache-pause", "no")  // Don't auto-pause on low cache

        // Larger stream buffer for network
        mpv_set_option_string(mpv, "stream-buffer-size", "2M")  // 2MB stream buffer

        // Network timeout for Jellyfin
        mpv_set_option_string(mpv, "network-timeout", "60")  // 60 sec timeout

        // High quality profile (includes good default scaling)
        mpv_set_option_string(mpv, "profile", "high-quality")

        // === HDR / DOLBY VISION / PREMIUM FORMATS ===

        // HDR passthrough - signal the display to switch to HDR mode
        // when the content is HDR and the display supports it
        mpv_set_option_string(mpv, "target-colorspace-hint", "yes")

        // GPU-based tone mapping for HDR→SDR conversion when display is SDR
        // Hable (filmic) preserves highlight detail better than mobius/reinhard
        mpv_set_option_string(mpv, "tone-mapping", "hable")
        mpv_set_option_string(mpv, "tone-mapping-param", "0.3")  // Shoulder sharpness
        mpv_set_option_string(mpv, "tone-mapping-mode", "auto")

        // HDR peak detection — dynamically measures content brightness
        // for frame-accurate tone mapping (critical for DV/HDR10+)
        mpv_set_option_string(mpv, "hdr-compute-peak", "auto")

        // Gamut mapping — perceptual for best color accuracy on wide-gamut displays
        mpv_set_option_string(mpv, "gamut-mapping-mode", "perceptual")

        // GPU API — OpenGL with render API integration
        mpv_set_option_string(mpv, "gpu-api", "opengl")

        // Wide color gamut (P3/Rec.2020) — auto-detect display capabilities
        mpv_set_option_string(mpv, "target-prim", "auto")
        mpv_set_option_string(mpv, "target-trc", "auto")

        // Use display ICC profile for accurate color reproduction
        mpv_set_option_string(mpv, "icc-profile-auto", "yes")

        // === DOLBY ATMOS / SPATIAL AUDIO ===

        // Use auto-safe channels - let macOS handle audio output
        mpv_set_option_string(mpv, "audio-channels", "auto-safe")

        // Disable S/PDIF passthrough - use software decoding for compatibility
        // S/PDIF passthrough requires external receiver and blocks playback without one
        mpv_set_option_string(mpv, "audio-spdif", "")

        // High quality audio resampling
        mpv_set_option_string(mpv, "audio-samplerate", "48000")
        mpv_set_option_string(mpv, "audio-format", "float")

        // === SUBTITLES & AUDIO PREFERENCES ===

        // Priorité audio / sous-titres : issue des Réglages, plus codée en dur (UX-01)
        if let alang = AppSettings.audioLanguagePriority {
            mpv_set_option_string(mpv, "alang", alang)
        }

        if let slang = AppSettings.subtitleLanguagePriority {
            mpv_set_option_string(mpv, "slang", slang)
            mpv_set_option_string(mpv, "sid", "auto")
        } else {
            // « Aucune préférence » : pas de piste de sous-titres imposée
            mpv_set_option_string(mpv, "sid", "no")
        }

        // Enable embedded subtitles
        mpv_set_option_string(mpv, "sub-auto", "fuzzy")

        // Force subtitles to render with libass (for ASS/SSA styling)
        mpv_set_option_string(mpv, "sub-ass", "yes")

        // Keep original ASS styling - libass handles scaling via PlayResX/PlayResY automatically
        mpv_set_option_string(mpv, "sub-ass-override", "no")

        // Subtitle font fallback — la taille suit le réglage, elle était figée à 40.
        // Elle ne s'applique qu'aux sous-titres non stylés : `sub-ass-override=no`
        // laisse volontairement les ASS/SSA garder leur propre mise en forme.
        mpv_set_option_string(mpv, "sub-font", "Sans")
        mpv_set_option_string(mpv, "sub-font-size", "\(AppSettings.subtitleFontSize)")

        // Disable OSD (we have our own UI)
        mpv_set_option_string(mpv, "osd-level", "0")

        // Keep the player open when finished (for episode navigation)
        mpv_set_option_string(mpv, "keep-open", "yes")

        // Sortie terminal : verbeuse en DEBUG uniquement. En Release, mpv journalisait
        // l'URL de streaming complète — jeton `api_key` compris — sur stderr, donc dans
        // le log unifié macOS lisible depuis Console.app (SEC-03).
        #if DEBUG
            mpv_set_option_string(mpv, "terminal", "yes")
            mpv_set_option_string(mpv, "msg-level", "all=v")
        #else
            mpv_set_option_string(mpv, "terminal", "no")
            mpv_set_option_string(mpv, "msg-level", "all=error")
        #endif
    }

    // MARK: - Dynamic Buffering Strategy

    /// Adjust buffering strategy based on playback type
    /// Transcoding uses smaller buffers (lower bitrate), Direct Play uses larger buffers for 4K
    func setBufferingStrategy(isTranscoding: Bool, estimatedBitrateMbps: Int? = nil) {
        guard let mpv = mpv else { return }

        if isTranscoding {
            // Transcoding: lower bitrate content, smaller buffers, more cache time
            mpv_set_option_string(mpv, "demuxer-max-bytes", "50M")
            mpv_set_option_string(mpv, "demuxer-max-back-bytes", "25M")
            mpv_set_option_string(mpv, "demuxer-readahead-secs", "30")
            mpv_set_option_string(mpv, "cache-secs", "60")
            Logger.debug("[MPV] Buffering: Transcoding mode (50MB buffer, 60s cache)")
        } else {
            // Direct Play: potentially 4K high bitrate, large buffers
            let bufferSize: String
            if let bitrate = estimatedBitrateMbps, bitrate > 60 {
                // 4K HDR content (60+ Mbps) - maximum buffers
                bufferSize = "300M"
            } else if let bitrate = estimatedBitrateMbps, bitrate > 30 {
                // 4K SDR / high quality 1080p (30-60 Mbps)
                bufferSize = "200M"
            } else {
                // Standard 1080p (< 30 Mbps)
                bufferSize = "150M"
            }

            mpv_set_option_string(mpv, "demuxer-max-bytes", bufferSize)
            mpv_set_option_string(mpv, "demuxer-max-back-bytes", "75M")
            mpv_set_option_string(mpv, "demuxer-readahead-secs", "15")
            mpv_set_option_string(mpv, "cache-secs", "30")
            Logger.debug("[MPV] Buffering: Direct Play mode (\(bufferSize) buffer, 30s cache)")
        }
    }

    /// Observe mpv properties for state updates
    private func observeProperties() {
        guard let mpv = mpv else { return }

        // Observe playback state
        mpv_observe_property(mpv, 0, "pause", MPV_FORMAT_FLAG)
        mpv_observe_property(mpv, 1, "time-pos", MPV_FORMAT_DOUBLE)
        mpv_observe_property(mpv, 2, "duration", MPV_FORMAT_DOUBLE)
        mpv_observe_property(mpv, 3, "volume", MPV_FORMAT_DOUBLE)
        mpv_observe_property(mpv, 4, "mute", MPV_FORMAT_FLAG)
        mpv_observe_property(mpv, 5, "eof-reached", MPV_FORMAT_FLAG)
        mpv_observe_property(mpv, 6, "paused-for-cache", MPV_FORMAT_FLAG)
        mpv_observe_property(mpv, 7, "seekable", MPV_FORMAT_FLAG)

        // Observe video FPS for dynamic render timer
        mpv_observe_property(mpv, 8, "container-fps", MPV_FORMAT_DOUBLE)

        // Observe track list changes
        mpv_observe_property(mpv, 9, "track-list", MPV_FORMAT_NONE)

        // === HDR Format Detection ===
        // Observe color primaries and transfer characteristics to detect HDR/DV content
        mpv_observe_property(mpv, 10, "video-params/primaries", MPV_FORMAT_STRING)
        mpv_observe_property(mpv, 11, "video-params/gamma", MPV_FORMAT_STRING)
        mpv_observe_property(mpv, 12, "video-params/sig-peak", MPV_FORMAT_DOUBLE)
    }

    /// Démarre la boucle d'événements, réveillée par mpv.
    ///
    /// L'implémentation précédente réveillait une `Task` toutes les 16 ms pendant
    /// toute la lecture pour appeler `mpv_wait_event(mpv, 0)` en non bloquant.
    /// Comme la classe est `@MainActor`, chaque itération réquisitionnait le
    /// thread principal 60 fois par seconde, même sans le moindre événement.
    /// `mpv_set_wakeup_callback` est le mécanisme prévu par la bibliothèque :
    /// mpv prévient quand il a quelque chose à dire, on vide la file, on se
    /// rendort. Zéro polling (PRF-03).
    private func startEventLoop() {
        guard let mpv = mpv else { return }

        let bridge = MPVWakeupBridge()
        wakeupBridge = bridge

        mpv_set_wakeup_callback(
            mpv,
            { context in
                // Appelé depuis un thread mpv arbitraire : ne rien faire d'autre
                // que signaler, surtout pas toucher à l'état @MainActor.
                guard let context else { return }
                Unmanaged<MPVWakeupBridge>.fromOpaque(context)
                    .takeUnretainedValue()
                    .signal()
            },
            Unmanaged.passUnretained(bridge).toOpaque()
        )

        eventTask = Task { [weak self] in
            // Vider ce qui serait déjà en file avant le premier réveil
            await self?.processEvents()

            for await _ in bridge.stream {
                guard let self, !Task.isCancelled, !self.isDestroyed else { break }
                await self.processEvents()
            }
        }
    }

    /// Process mpv events on MainActor
    private func processEvents() async {
        guard let mpv = mpv, !isDestroyed else { return }

        // Process all pending events
        while true {
            let event = mpv_wait_event(mpv, 0)  // 0 = non-blocking
            guard let event = event else { break }

            let eventId = event.pointee.event_id
            if eventId == MPV_EVENT_NONE { break }

            handleEvent(event)
        }
    }

    /// Handle a single mpv event
    private func handleEvent(_ event: UnsafePointer<mpv_event>) {
        let eventId = event.pointee.event_id

        switch eventId {
        case MPV_EVENT_PROPERTY_CHANGE:
            handlePropertyChange(event)

        case MPV_EVENT_FILE_LOADED:
            Logger.info("[MPV] File loaded successfully")
            isBuffering = false
            refreshTracks()
            detectHDRFormat()
            adjustSubtitleScaleForVideoResolution()

        case MPV_EVENT_END_FILE:
            // END_FILE est aussi émis quand on décharge le fichier pour en
            // charger un autre ou pour fermer le lecteur : sans la vérification
            // de position, ces déchargements passaient pour une fin de média.
            isPlaying = false
            if isAtRealEnd {
                Logger.info("[MPV] Fin de lecture à \(Int(currentTime))s / \(Int(duration))s")
                isEnded = true
            } else {
                Logger.debug(
                    "[MPV] Fichier déchargé à \(Int(currentTime))s / \(Int(duration))s — pas une fin de média"
                )
            }

        case MPV_EVENT_START_FILE:
            Logger.info("[MPV] Starting file...")
            isBuffering = true
            isEnded = false

        case MPV_EVENT_PLAYBACK_RESTART:
            Logger.info("[MPV] Playback restart")
            isBuffering = false

        case MPV_EVENT_LOG_MESSAGE:
            // Could log mpv messages here
            break

        default:
            break
        }
    }

    /// Handle property change events
    private func handlePropertyChange(_ event: UnsafePointer<mpv_event>) {
        guard let propPtr = event.pointee.data?.assumingMemoryBound(to: mpv_event_property.self)
        else { return }
        let prop = propPtr.pointee

        guard let namePtr = prop.name else { return }
        let name = String(cString: namePtr)

        switch name {
        case "pause":
            if prop.format == MPV_FORMAT_FLAG, let data = prop.data {
                let paused = data.assumingMemoryBound(to: Int32.self).pointee != 0
                isPlaying = !paused
            }

        case "time-pos":
            if prop.format == MPV_FORMAT_DOUBLE, let data = prop.data {
                currentTime = data.assumingMemoryBound(to: Double.self).pointee
            }

        case "duration":
            if prop.format == MPV_FORMAT_DOUBLE, let data = prop.data {
                duration = data.assumingMemoryBound(to: Double.self).pointee
                Logger.debug("[MPV] Duration: \(duration)s")
            }

        case "volume":
            if prop.format == MPV_FORMAT_DOUBLE, let data = prop.data {
                let vol = data.assumingMemoryBound(to: Double.self).pointee
                volume = Float(vol / 100.0)
            }

        case "mute":
            if prop.format == MPV_FORMAT_FLAG, let data = prop.data {
                isMuted = data.assumingMemoryBound(to: Int32.self).pointee != 0
            }

        case "eof-reached":
            // mpv lève `eof-reached` dès que le démultiplexeur n'a plus rien à
            // lire — y compris sur une coupure de flux au milieu du fichier.
            // Pris au pied de la lettre, ce drapeau faisait sortir le lecteur
            // avant la fin. On ne le retient qu'arrivé à la vraie fin.
            if prop.format == MPV_FORMAT_FLAG, let data = prop.data {
                let reachedEOF = data.assumingMemoryBound(to: Int32.self).pointee != 0
                if reachedEOF {
                    if isAtRealEnd {
                        isEnded = true
                    } else {
                        Logger.warning(
                            "[MPV] eof-reached à \(Int(currentTime))s / \(Int(duration))s — flux interrompu, pas une fin de média"
                        )
                    }
                } else {
                    isEnded = false
                }
            }

        case "paused-for-cache":
            if prop.format == MPV_FORMAT_FLAG, let data = prop.data {
                isBuffering = data.assumingMemoryBound(to: Int32.self).pointee != 0
            }

        case "seekable":
            if prop.format == MPV_FORMAT_FLAG, let data = prop.data {
                isSeekable = data.assumingMemoryBound(to: Int32.self).pointee != 0
            }

        case "container-fps":
            // Video FPS detected - update render timer to match
            if prop.format == MPV_FORMAT_DOUBLE, let data = prop.data {
                let fps = data.assumingMemoryBound(to: Double.self).pointee
                if fps > 0 {
                    Logger.debug("[MPV] 🎞️ Video FPS detected: \(fps)")
                    glView?.updateFrameRate(fps)
                }
            }

        case "track-list":
            // Refresh tracks when list changes
            refreshTracks()

        case "video-params/primaries", "video-params/gamma":
            // HDR format may have changed (e.g. mid-stream DV RPU switch)
            if prop.format == MPV_FORMAT_STRING, let data = prop.data {
                let value = String(cString: data.assumingMemoryBound(to: UnsafePointer<CChar>.self).pointee)
                Logger.info("[MPV] 🎨 \(name) = \(value)")
            }

        case "video-params/sig-peak":
            if prop.format == MPV_FORMAT_DOUBLE, let data = prop.data {
                let peak = data.assumingMemoryBound(to: Double.self).pointee
                if peak > 1.0 {
                    Logger.info("[MPV] 🔆 HDR signal peak: \(String(format: "%.1f", peak)) (HDR active)")
                }
            }

        default:
            break
        }
    }

    /// Refresh available tracks from MPV
    private func refreshTracks() {
        guard let mpv = mpv else { return }

        // Get track count
        var count: Int64 = 0
        mpv_get_property(mpv, "track-list/count", MPV_FORMAT_INT64, &count)

        var newAudioTracks: [TrackInfo] = []
        var newSubtitleTracks: [TrackInfo] = []
        var newAudioIndex = -1
        var newSubtitleIndex = -1

        for i in 0..<count {
            // Get track type
            guard let typeC = mpv_get_property_string(mpv, "track-list/\(i)/type") else { continue }
            let type = String(cString: typeC)
            mpv_free(typeC)

            // Get ID
            var id: Int64 = 0
            mpv_get_property(mpv, "track-list/\(i)/id", MPV_FORMAT_INT64, &id)

            // Get Selected flag
            var selected: Int32 = 0
            mpv_get_property(mpv, "track-list/\(i)/selected", MPV_FORMAT_FLAG, &selected)

            // Build name: Title or (Lang - Title) or Lang or ID
            var name = "Unknown"

            if let titleC = mpv_get_property_string(mpv, "track-list/\(i)/title") {
                let title = String(cString: titleC)
                name = title
                mpv_free(titleC)
            }

            if let langC = mpv_get_property_string(mpv, "track-list/\(i)/lang") {
                let lang = String(cString: langC).uppercased()
                if name != "Unknown" && !name.isEmpty {
                    name = "\(lang) - \(name)"
                } else {
                    name = lang
                }
                mpv_free(langC)
            }

            if name == "Unknown" {
                name = "Track \(id)"
            }

            let track = TrackInfo(id: Int(id), name: name)

            if type == "audio" {
                newAudioTracks.append(track)
                if selected != 0 {
                    newAudioIndex = Int(id)
                }
            } else if type == "sub" {
                newSubtitleTracks.append(track)
                if selected != 0 {
                    newSubtitleIndex = Int(id)
                }
            }
        }

        // Update on main thread
        Task { @MainActor in
            self.audioTracks = newAudioTracks
            self.subtitleTracks = newSubtitleTracks
            self.currentAudioIndex = newAudioIndex
            self.currentSubtitleIndex = newSubtitleIndex

            Logger.debug(
                "[MPV] Tracks updated: \(newAudioTracks.count) Audio, \(newSubtitleTracks.count) Subs"
            )
        }
    }

    /// Log video resolution for debugging
    /// libass handles ASS subtitle scaling automatically via PlayResY - no manual intervention needed
    private func adjustSubtitleScaleForVideoResolution() {
        guard let mpv = mpv else { return }

        // Get video resolution
        var videoWidth: Int64 = 0
        var videoHeight: Int64 = 0
        mpv_get_property(mpv, "width", MPV_FORMAT_INT64, &videoWidth)
        mpv_get_property(mpv, "height", MPV_FORMAT_INT64, &videoHeight)

        guard videoWidth > 0 && videoHeight > 0 else {
            Logger.debug("[MPV] Could not get video dimensions")
            return
        }

        Logger.info("[MPV] Video resolution: \(videoWidth)x\(videoHeight)")

        // For 4K/1440p video, force PlayRes to match video resolution
        // This DISABLES libass auto-scaling (PlayRes = video = no scaling)
        // Use case: ASS scripts with 1080p PlayRes but fonts sized for 4K
        if videoHeight >= 2000 {
            let forceStyle = "PlayResX=\(videoWidth),PlayResY=\(videoHeight)"
            mpv_set_property_string(mpv, "sub-ass-style-overrides", forceStyle)
            Logger.info(
                "[MPV] Forcing PlayRes to \(videoWidth)x\(videoHeight) (disabling libass scale)")
        } else if videoHeight >= 1400 {
            let forceStyle = "PlayResX=\(videoWidth),PlayResY=\(videoHeight)"
            mpv_set_property_string(mpv, "sub-ass-style-overrides", forceStyle)
            Logger.info("[MPV] Forcing PlayRes to \(videoWidth)x\(videoHeight)")
        }
        // For 1080p/720p videos, let libass use script's PlayRes
    }

    // MARK: - HDR Format Detection

    /// Detect and log the HDR format of the currently playing content
    /// Adjusts tone mapping strategy based on detected format
    private func detectHDRFormat() {
        guard let mpv = mpv else { return }

        // Read color primaries (bt.709 = SDR, bt.2020 = HDR/DV)
        let primaries: String
        if let p = mpv_get_property_string(mpv, "video-params/primaries") {
            primaries = String(cString: p)
            mpv_free(p)
        } else {
            primaries = "unknown"
        }

        // Read transfer characteristics (smpte2084 = PQ/HDR10, arib-std-b67 = HLG, bt.1886 = SDR)
        let gamma: String
        if let g = mpv_get_property_string(mpv, "video-params/gamma") {
            gamma = String(cString: g)
            mpv_free(g)
        } else {
            gamma = "unknown"
        }

        // Read signal peak (> 1.0 = HDR content)
        var sigPeak: Double = 1.0
        mpv_get_property(mpv, "video-params/sig-peak", MPV_FORMAT_DOUBLE, &sigPeak)

        // Read pixel format for DV detection
        let pixfmt: String
        if let pf = mpv_get_property_string(mpv, "video-params/pixelformat") {
            pixfmt = String(cString: pf)
            mpv_free(pf)
        } else {
            pixfmt = "unknown"
        }

        // Determine HDR type
        let hdrType: String
        if gamma == "smpte2084" || gamma == "pq" {
            if primaries == "bt.2020" {
                hdrType = sigPeak > 40.0 ? "Dolby Vision (PQ + high peak)" : "HDR10 (PQ)"
            } else {
                hdrType = "HDR10 (PQ, non-BT.2020)"
            }
        } else if gamma == "arib-std-b67" {
            hdrType = "HLG"
        } else if primaries == "bt.2020" {
            hdrType = "Wide Color Gamut (BT.2020, SDR transfer)"
        } else {
            hdrType = "SDR"
        }

        Logger.info("[MPV] 🎨 Video format detected: \(hdrType)")
        Logger.info("[MPV]    Primaries: \(primaries), Transfer: \(gamma), Peak: \(String(format: "%.1f", sigPeak)), PixFmt: \(pixfmt)")

        // For HLG content, use a different tone mapping curve
        if gamma == "arib-std-b67" {
            mpv_set_property_string(mpv, "tone-mapping", "bt.2390")
            Logger.info("[MPV] 🎨 Switched tone mapping to bt.2390 for HLG content")
        }
    }

    // MARK: - PlayerEngine Protocol

    var positionTicks: Int64 {
        Int64(currentTime * 10_000_000)
    }

    func loadMedia(url: URL, startTime: TimeInterval) {
        Logger.player("[MPV] Loading: \(url)")

        currentURL = url
        hasError = false
        errorMessage = nil
        isBuffering = true
        isEnded = false

        guard let mpv = mpv, !isDestroyed else {
            hasError = true
            errorMessage = "MPV not initialized"
            return
        }

        // Set start position BEFORE loading (MPV requires this)
        if startTime > 0 {
            mpv_set_option_string(mpv, "start", "\(Int(startTime))")
        }

        // Load the file — via mpv_command() avec un tableau d'arguments plutôt que
        // mpv_command_string(), qui parse guillemets, échappements et « ; » : une URL
        // venue du serveur pouvait y injecter une commande mpv arbitraire (SEC-05).
        let result = sendCommand(["loadfile", url.absoluteString, "replace"])

        if result < 0 {
            let errorStr = String(cString: mpv_error_string(result))
            Logger.error("[MPV] loadfile failed: \(errorStr)")
            hasError = true
            errorMessage = errorStr
            return
        }
    }

    /// Envoie une commande mpv sous forme de tableau d'arguments (aucun parsing,
    /// donc aucune surface d'injection). Renvoie le code d'erreur mpv.
    @discardableResult
    private func sendCommand(_ arguments: [String]) -> Int32 {
        guard let mpv = mpv else { return -1 }

        // Tableau de C-strings terminé par nil, tel qu'attendu par mpv_command()
        let owned: [UnsafeMutablePointer<CChar>?] = arguments.map { strdup($0) }
        defer { owned.forEach { free($0) } }

        var cStrings: [UnsafePointer<CChar>?] = owned.map { UnsafePointer($0) }
        cStrings.append(nil)

        return cStrings.withUnsafeMutableBufferPointer { buffer in
            mpv_command(mpv, buffer.baseAddress)
        }
    }

    func play() {
        Logger.player("[MPV] Play")
        guard let mpv = mpv else { return }

        var no: Int32 = 0
        mpv_set_property(mpv, "pause", MPV_FORMAT_FLAG, &no)
    }

    func pause() {
        Logger.player("[MPV] Pause")
        guard let mpv = mpv else { return }

        var yes: Int32 = 1
        mpv_set_property(mpv, "pause", MPV_FORMAT_FLAG, &yes)
    }

    func togglePlayPause() {
        if isPlaying {
            pause()
        } else {
            play()
        }
    }

    func stop() {
        Logger.player("[MPV] Stop")
        guard mpv != nil else { return }

        sendCommand(["stop"])
        isPlaying = false
        currentTime = 0
    }

    func cleanup() {
        Logger.player("[MPV] Cleanup")

        // CRITICAL: Set destroyed flag FIRST to stop event processing
        isDestroyed = true

        // Détacher le callback avant de détruire le cœur mpv, sinon il peut
        // encore être appelé pendant la destruction.
        if let mpv = mpv {
            mpv_set_wakeup_callback(mpv, nil, nil)
        }
        wakeupBridge?.finish()
        wakeupBridge = nil

        eventTask?.cancel()
        eventTask = nil

        // CRITICAL: Cleanup render context in view BEFORE destroying mpv core
        // Otherwise mpv_terminate_destroy waits for render context to free (deadlock)
        // Must be called synchronously!
        glView?.cleanup()

        if let mpv = mpv {
            mpv_terminate_destroy(mpv)
            self.mpv = nil
        }
    }

    func seek(to position: Float) {
        guard let mpv = mpv else { return }

        let clampedPosition = max(0, min(1, position))
        let targetSeconds = duration * Double(clampedPosition)

        Logger.debug("[MPV] Seeking to \(targetSeconds)s")

        var target = targetSeconds
        mpv_set_property(mpv, "time-pos", MPV_FORMAT_DOUBLE, &target)
    }

    func seekBy(seconds: TimeInterval) {
        guard mpv != nil else { return }

        Logger.debug("[MPV] SeekBy \(seconds)s")

        sendCommand(["seek", "\(seconds)", "relative"])
    }

    func setVolume(_ value: Float) {
        guard let mpv = mpv else { return }

        volume = max(0, min(1, value))
        var mpvVolume = Double(volume * 100)
        mpv_set_property(mpv, "volume", MPV_FORMAT_DOUBLE, &mpvVolume)
    }

    func toggleMute() {
        guard let mpv = mpv else { return }

        isMuted.toggle()
        var muteFlag: Int32 = isMuted ? 1 : 0
        mpv_set_property(mpv, "mute", MPV_FORMAT_FLAG, &muteFlag)
    }

    func selectSubtitle(index: Int) {
        guard let mpv = mpv else { return }

        currentSubtitleIndex = index

        if index == -1 {
            mpv_set_property_string(mpv, "sid", "no")
        } else {
            mpv_set_property_string(mpv, "sid", "\(index)")
        }

        Logger.debug("[MPV] Selected subtitle track: \(index)")
    }

    func selectAudio(index: Int) {
        guard let mpv = mpv else { return }

        currentAudioIndex = index
        mpv_set_property_string(mpv, "aid", "\(index)")
        Logger.debug("[MPV] Selected audio track ID: \(index)")

        // --- Smart Subtitle Logic ---
        // Check language of the selected audio track
        if let audioLang = getTrackLanguage(for: index, type: "audio") {
            Logger.debug("[MPV] New audio language: \(audioLang)")

            // Define French codes
            let frenchCodes = ["fr", "fre", "fra", "français", "french"]
            let isFrenchAudio = frenchCodes.contains(audioLang.lowercased())

            if !isFrenchAudio {
                // Audio is NOT French -> Force French subtitles
                Logger.debug("[MPV] Foreign audio detected. Searching for French subtitles...")
                if let frSubId = findTrack(type: "sub", languages: frenchCodes) {
                    selectSubtitle(index: frSubId)
                    Logger.debug("[MPV] Auto-enabled French subtitles (ID: \(frSubId))")
                } else {
                    Logger.warning("[MPV] No French subtitles found.")
                }
            } else {
                // Audio IS French -> Disable full subs (or switch to forced if identifiable)
                // "sid=no" disables subtitles completely.
                // "sid=auto" might pick forced forced tracks if marked correctly.
                Logger.debug("[MPV] French audio detected. Disabling full subtitles.")

                // Try to find a forced French track?
                // Detecting "forced" reliably via property string is hard without iterating all.
                // For now, let's set to "no" as requested for "text pas en francais" (implies forced usually burned or separate forced track).
                // If a "Foreign Audio" track exists, it's usually marked default.
                // Let's try 'auto' which usually respects 'default'/'forced' flags better than 'no'.
                mpv_set_property_string(mpv, "sid", "auto")
            }
        }
    }

    func setPlaybackRate(_ rate: Float) {
        guard let mpv = mpv else { return }

        var speed = Double(rate)
        mpv_set_property(mpv, "speed", MPV_FORMAT_DOUBLE, &speed)
        Logger.debug("[MPV] Playback rate: \(rate)x")
    }

    // MARK: - Private Helpers

    /// Get the language code for a track ID
    private func getTrackLanguage(for id: Int, type: String) -> String? {
        guard let mpv = mpv else { return nil }

        // We need to find the index in track-list that matches this ID
        var count: Int64 = 0
        mpv_get_property(mpv, "track-list/count", MPV_FORMAT_INT64, &count)

        for i in 0..<count {
            // Check type
            guard let typeC = mpv_get_property_string(mpv, "track-list/\(i)/type") else { continue }
            let t = String(cString: typeC)
            mpv_free(typeC)

            if t != type { continue }

            // Check ID
            var trackId: Int64 = 0
            mpv_get_property(mpv, "track-list/\(i)/id", MPV_FORMAT_INT64, &trackId)

            if Int(trackId) == id {
                // Found it, get lang
                if let langC = mpv_get_property_string(mpv, "track-list/\(i)/lang") {
                    let lang = String(cString: langC)
                    mpv_free(langC)
                    return lang
                }
                return nil
            }
        }
        return nil
    }

    /// Find a track ID matching type and one of the languages
    private func findTrack(type: String, languages: [String]) -> Int? {
        guard let mpv = mpv else { return nil }

        var count: Int64 = 0
        mpv_get_property(mpv, "track-list/count", MPV_FORMAT_INT64, &count)

        for i in 0..<count {
            guard let typeC = mpv_get_property_string(mpv, "track-list/\(i)/type") else { continue }
            let t = String(cString: typeC)
            mpv_free(typeC)

            if t != type { continue }

            if let langC = mpv_get_property_string(mpv, "track-list/\(i)/lang") {
                let lang = String(cString: langC).lowercased()
                mpv_free(langC)

                if languages.contains(lang) {
                    var id: Int64 = 0
                    mpv_get_property(mpv, "track-list/\(i)/id", MPV_FORMAT_INT64, &id)
                    return Int(id)
                }
            }
        }
        return nil
    }

    func makePlayerView() -> AnyView {
        // Use Metal rendering view with mpv handle
        AnyView(
            MPVMetalViewRepresentable(mpvHandle: mpv, wrapper: self)
        )
    }
}

// MARK: - Audio Only View (Temporary)

/// Temporary view showing MPV is playing audio only
struct MPVAudioOnlyView: View {
    let wrapper: MPVPlayerWrapper

    var body: some View {
        ZStack {
            Color.black

            VStack(spacing: 16) {
                Image(systemName: "waveform")
                    .font(.clashDisplay(.regular, size: 64))
                    .foregroundStyle(.white.opacity(0.6))
                    .symbolEffect(.variableColor.iterative, isActive: wrapper.isPlaying)

                Text("MPV Player - Audio Only Mode")
                    .font(.headline)
                    .foregroundStyle(.white.opacity(0.8))

                Text("Video rendering requires Metal implementation")
                    .font(.caption)
                    .foregroundStyle(.white.opacity(0.4))

                if wrapper.isPlaying {
                    Text("♪ Playing audio...")
                        .font(.caption)
                        .foregroundStyle(.green.opacity(0.8))
                }
            }
        }
    }
}

// MARK: - Wakeup Bridge

/// Relaie les réveils de mpv — émis depuis un thread mpv arbitraire — vers la
/// boucle d'événements `async` du wrapper.
///
/// Le tampon ne garde que le dernier signal : `processEvents()` vide de toute
/// façon la file entière à chaque réveil, donc empiler les signaux n'apporterait
/// rien et ferait tourner la boucle à vide.
private final class MPVWakeupBridge: @unchecked Sendable {

    let stream: AsyncStream<Void>
    private let continuation: AsyncStream<Void>.Continuation

    init() {
        var captured: AsyncStream<Void>.Continuation!
        stream = AsyncStream(bufferingPolicy: .bufferingNewest(1)) { captured = $0 }
        continuation = captured
    }

    func signal() {
        continuation.yield(())
    }

    func finish() {
        continuation.finish()
    }
}
