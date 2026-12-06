//
//  PlayerSubViews.swift
//  Crunchyflix
//
//  Sub-views for VideoPlayerView - Optimized for performance
//  Each component is isolated to prevent unnecessary redraws
//

import SwiftUI

// MARK: - Design Constants

enum PlayerMetrics {
    // Layout
    static let controlBarHeight: CGFloat = 80
    static let topBarHeight: CGFloat = 60
    static let buttonSize: CGFloat = 44
    static let largeButtonSize: CGFloat = 80
    static let progressBarHeight: CGFloat = 5
    static let progressBarExpandedHeight: CGFloat = 8

    // Spacing
    static let controlSpacing: CGFloat = 24
    static let compactSpacing: CGFloat = 12

    // Animation
    static let fadeDelay: TimeInterval = 3.0
    static let animationDuration: Double = 0.25

    // HUD Margins (floating controls)
    static let hudMargin: CGFloat = 24
    static let hudCornerRadius: CGFloat = 16
}

// MARK: - Progress Bar View (Isolated for Performance)

/// Isolated progress bar to prevent full player view redraws every second.
/// Uses local hover state that doesn't affect parent view.
struct PlayerProgressBarView: View {
    let currentTime: TimeInterval
    let duration: TimeInterval
    let onSeek: (Float) -> Void

    @State private var isHoveringProgress = false

    // State for the actual playhead visual (either playback time or drag time)
    // We update this locally during drag, and let it follow currentTime during normal play
    @State private var localProgress: CGFloat = 0

    // Tracks if we are currently dragging the scrubber
    @GestureState private var dragOffset: CGFloat? = nil

    private var progress: CGFloat {
        guard duration > 0 else { return 0 }
        return CGFloat(currentTime / duration)
    }

    /// True if the user is actively dragging the seekbar
    private var isDragging: Bool {
        dragOffset != nil
    }

    /// Display progress - during drag show preview, otherwise show actual
    private var displayProgress: CGFloat {
        if let dragVal = dragOffset {
            return dragVal
        }
        return localProgress
    }

    var body: some View {
        GeometryReader { geo in
            ZStack(alignment: .leading) {
                // Background track
                RoundedRectangle(cornerRadius: 4)
                    .fill(Color.white.opacity(0.2))
                    .frame(
                        height: isHoveringProgress || isDragging
                            ? PlayerMetrics.progressBarExpandedHeight
                            : PlayerMetrics.progressBarHeight
                    )

                // Progress fill with glow
                RoundedRectangle(cornerRadius: 4)
                    .fill(
                        LinearGradient(
                            colors: [Color.playerAccent, Color.playerAccent.opacity(0.8)],
                            startPoint: .leading,
                            endPoint: .trailing
                        )
                    )
                    .frame(
                        width: geo.size.width * displayProgress,
                        height: isHoveringProgress || isDragging
                            ? PlayerMetrics.progressBarExpandedHeight
                            : PlayerMetrics.progressBarHeight
                    )
                    .shadow(
                        color: Color.playerAccent.opacity(0.5),
                        radius: isHoveringProgress || isDragging ? 8 : 4
                    )

                // Scrubber handle
                if (isHoveringProgress || isDragging) && duration > 0 {
                    Circle()
                        .fill(Color.white)
                        .frame(width: 16, height: 16)
                        .shadow(color: .black.opacity(0.3), radius: 4)
                        .offset(x: geo.size.width * displayProgress - 8)
                }
            }
            .frame(height: 20)
            .contentShape(Rectangle())
            .gesture(
                DragGesture(minimumDistance: 0)
                    .updating($dragOffset) { value, state, _ in
                        state = max(0, min(1, value.location.x / geo.size.width))
                    }
                    .onEnded { value in
                        let finalProgress = Float(max(0, min(1, value.location.x / geo.size.width)))
                        // Ensure immediate sync with local scrubber to prevent jump back
                        localProgress = CGFloat(finalProgress)
                        onSeek(finalProgress)
                    }
            )
            .onHover { isHoveringProgress = $0 }
            // Sync with actual player time when NOT dragging
            .onChange(of: currentTime) { _, _ in
                if !isDragging {
                    localProgress = progress
                }
            }
            .onAppear {
                localProgress = progress
            }
        }
        .frame(height: 20)
        .animation(.easeOut(duration: 0.1), value: isHoveringProgress)
        // Disable explicit drag animation to ensure instant 1:1 cursor tracking
        .animation(isDragging ? nil : .linear(duration: 0.1), value: displayProgress)
        // La barre n'exposait ni valeur ni plage à VoiceOver (UI-03)
        .accessibilityElement()
        .accessibilityLabel("Progression de la lecture")
        .accessibilityValue(accessibilityTimeDescription)
        .accessibilityAdjustableAction { direction in
            guard duration > 0 else { return }
            let step = Float(10 / duration)  // 10 secondes
            let current = Float(progress)
            switch direction {
            case .increment: onSeek(min(1, current + step))
            case .decrement: onSeek(max(0, current - step))
            @unknown default: break
            }
        }
    }

    /// « 12 minutes 30 sur 24 minutes », lisible par VoiceOver.
    private var accessibilityTimeDescription: String {
        func spoken(_ time: TimeInterval) -> String {
            let total = Int(time.isFinite ? max(0, time) : 0)
            let minutes = total / 60
            let seconds = total % 60
            if minutes == 0 { return "\(seconds) secondes" }
            return seconds == 0
                ? "\(minutes) minutes" : "\(minutes) minutes \(seconds) secondes"
        }
        guard duration > 0 else { return spoken(currentTime) }
        return "\(spoken(currentTime)) sur \(spoken(duration))"
    }
}

// MARK: - Player Icon Button

struct PlayerIconButton: View {
    enum Size {
        case small, regular

        var dimension: CGFloat {
            switch self {
            case .small: return 36
            case .regular: return 44
            }
        }

        var iconSize: CGFloat {
            switch self {
            case .small: return 16
            case .regular: return 20
            }
        }
    }

    let icon: String
    let size: Size
    /// Libellé VoiceOver. Tous les boutons icône-seule du lecteur étaient muets (UI-03).
    let accessibilityLabel: String
    let action: () -> Void

    @State private var isHovered = false

    init(
        icon: String, size: Size, accessibilityLabel: String,
        action: @escaping () -> Void
    ) {
        self.icon = icon
        self.size = size
        self.accessibilityLabel = accessibilityLabel
        self.action = action
    }

    var body: some View {
        Button(action: action) {
            Image(systemName: icon)
                .font(.system(size: size.iconSize, weight: .medium))
                .foregroundColor(.white)
                .frame(width: size.dimension, height: size.dimension)
                .background(
                    Circle()
                        .fill(.ultraThinMaterial)
                        .overlay(
                            Circle()
                                .fill(Color.white.opacity(isHovered ? 0.15 : 0.05))
                        )
                )
        }
        .buttonStyle(.plain)
        .scaleEffect(isHovered ? 1.05 : 1.0)
        .animation(.easeOut(duration: 0.15), value: isHovered)
        .onHover { isHovered = $0 }
        .help(accessibilityLabel)
        .accessibilityLabel(accessibilityLabel)
    }
}

// MARK: - Player Text Button

struct PlayerTextButton: View {
    let icon: String
    let label: String
    /// Ce que la commande règle — « Sous-titres », « Piste audio » (UI-03).
    var accessibilityName: String = ""
    let action: () -> Void

    @State private var isHovered = false

    var body: some View {
        Button(action: action) {
            HStack(spacing: 6) {
                Image(systemName: icon)
                    .font(.clashDisplay(.regular, size: 14))
                Text(label)
                    .font(.clashDisplay(.medium, size: 13))
                    .lineLimit(1)
            }
            .foregroundColor(.white)
            .padding(.horizontal, 12)
            .padding(.vertical, 8)
            .background(
                Capsule()
                    .fill(.ultraThinMaterial)
                    .overlay(
                        Capsule()
                            .fill(Color.white.opacity(isHovered ? 0.15 : 0.05))
                    )
            )
        }
        .buttonStyle(.plain)
        .onHover { isHovered = $0 }
        .accessibilityLabel(accessibilityName.isEmpty ? label : accessibilityName)
        .accessibilityValue(accessibilityName.isEmpty ? "" : label)
    }
}

// MARK: - Center Play/Pause Button

struct CenterPlayPauseButton: View {
    let isPlaying: Bool
    let action: () -> Void

    @State private var isHovering = false

    var body: some View {
        Button(action: action) {
            ZStack {
                // Glow effect
                Circle()
                    .fill(Color.playerAccent.opacity(isHovering ? 0.3 : 0.15))
                    .frame(width: PlayerMetrics.largeButtonSize + 20)
                    .blur(radius: 15)

                // Button background
                Circle()
                    .fill(.ultraThinMaterial)
                    .frame(width: PlayerMetrics.largeButtonSize)
                    .overlay(
                        Circle()
                            .stroke(Color.white.opacity(0.2), lineWidth: 1)
                    )

                // Icon
                Image(systemName: isPlaying ? "pause.fill" : "play.fill")
                    .font(.clashDisplay(.medium, size: 32))
                    .foregroundColor(.white)
                    .offset(x: isPlaying ? 0 : 3)
            }
        }
        .buttonStyle(.plain)
        .scaleEffect(isHovering ? 1.08 : 1.0)
        .animation(.spring(response: 0.3), value: isHovering)
        .onHover { isHovering = $0 }
        .help(isPlaying ? "Pause" : "Lecture")
        .accessibilityLabel(isPlaying ? "Pause" : "Lecture")
    }
}

// MARK: - Volume Control

struct PlayerVolumeControl: View {
    let volume: Float
    let isMuted: Bool
    let volumeIcon: String
    let onToggleMute: () -> Void
    let onSetVolume: (Float) -> Void

    var body: some View {
        HStack(spacing: 8) {
            Button(action: onToggleMute) {
                Image(systemName: volumeIcon)
                    .font(.clashDisplay(.regular, size: 16))
                    .foregroundColor(.white)
                    .frame(width: 24)
            }
            .buttonStyle(.plain)
            .help(isMuted ? "Rétablir le son" : "Couper le son")
            .accessibilityLabel(isMuted ? "Rétablir le son" : "Couper le son")

            // Volume slider
            ZStack(alignment: .leading) {
                RoundedRectangle(cornerRadius: 2)
                    .fill(Color.white.opacity(0.2))
                    .frame(width: 80, height: 4)

                RoundedRectangle(cornerRadius: 2)
                    .fill(Color.white)
                    .frame(width: 80 * CGFloat(isMuted ? 0 : volume), height: 4)
            }
            .gesture(
                DragGesture(minimumDistance: 0)
                    .onChanged { value in
                        let newVolume = Float(max(0, min(1, value.location.x / 80)))
                        onSetVolume(newVolume)
                    }
            )
            // Le curseur n'exposait ni valeur ni plage (UI-03)
            .accessibilityElement()
            .accessibilityLabel("Volume")
            .accessibilityValue("\(Int((isMuted ? 0 : volume) * 100)) %")
            .accessibilityAdjustableAction { direction in
                let step: Float = 0.05
                switch direction {
                case .increment: onSetVolume(min(1, volume + step))
                case .decrement: onSetVolume(max(0, volume - step))
                @unknown default: break
                }
            }
        }
    }
}

// MARK: - Next Episode Overlay

struct NextEpisodeOverlayView: View {
    let episode: JellyfinItem
    let countdown: Int
    let onPlay: () -> Void
    let onCancel: () -> Void

    var body: some View {
        VStack {
            Spacer()

            HStack(spacing: 16) {
                // Episode thumbnail
                ZStack {
                    JellyfinImageView.episodeThumbnail(item: episode, width: 320)
                        .frame(width: 160, height: 90)
                        .clipped()

                    // Play icon overlay
                    Image(systemName: "play.circle.fill")
                        .font(.clashDisplay(.regular, size: 32))
                        .foregroundColor(.white)
                        .shadow(color: .black.opacity(0.5), radius: 4)
                }
                .clipShape(RoundedRectangle(cornerRadius: 8))

                // Episode info
                VStack(alignment: .leading, spacing: 6) {
                    Text("Épisode suivant")
                        .font(.clashDisplay(.medium, size: 12))
                        .foregroundColor(.white.opacity(0.7))

                    Text(episode.name)
                        .font(.clashDisplay(.semibold, size: 16))
                        .foregroundColor(.white)
                        .lineLimit(1)

                    // Le compte à rebours n'existe que si la lecture automatique
                    // est activée ; sinon le texte annonçait un enchaînement qui
                    // n'arrivait jamais.
                    if AppSettings.autoPlayNextEpisode {
                        Text("Lecture dans \(countdown)s...")
                            .font(.clashDisplay(.regular, size: 13))
                            .foregroundColor(.playerAccent)
                    }
                }

                Spacer()

                // Actions
                VStack(spacing: 10) {
                    Button(action: onPlay) {
                        HStack(spacing: 6) {
                            Image(systemName: "play.fill")
                            Text("Lecture")
                        }
                        .font(.clashDisplay(.semibold, size: 14))
                        .foregroundColor(.black)
                        .padding(.horizontal, 20)
                        .padding(.vertical, 10)
                        .background(Color.playerAccent, in: Capsule())
                    }
                    .buttonStyle(.plain)

                    Button(action: onCancel) {
                        Text("Annuler")
                            .font(.clashDisplay(.medium, size: 13))
                            .foregroundColor(.white.opacity(0.7))
                    }
                    .buttonStyle(.plain)
                }
            }
            .padding(20)
            .background(.ultraThinMaterial)
            .background(Color.black.opacity(0.4))
            .clipShape(RoundedRectangle(cornerRadius: PlayerMetrics.hudCornerRadius))
            .padding(.horizontal, 40)
            .padding(.bottom, 100)
        }
    }
}

// MARK: - Track Menu Overlay

struct TrackMenuOverlay: View {
    let title: String
    let tracks: [TrackInfo]
    let currentIndex: Int
    let onSelect: (Int) -> Void
    let onClose: () -> Void

    var body: some View {
        ZStack {
            Color.black.opacity(0.4)
                .onTapGesture { onClose() }

            VStack(spacing: 0) {
                // Header
                HStack {
                    Text(title)
                        .font(.clashDisplay(.semibold, size: 20))
                        .foregroundColor(.white)

                    Spacer()

                    Button(action: onClose) {
                        Image(systemName: "xmark")
                            .font(.clashDisplay(.medium, size: 16))
                            .foregroundColor(.white)
                    }
                    .buttonStyle(.plain)
                }
                .padding()

                Divider()
                    .background(Color.white.opacity(0.2))

                // Track list
                ScrollView {
                    VStack(spacing: 0) {
                        ForEach(tracks) { track in
                            Button(action: { onSelect(track.id) }) {
                                HStack {
                                    Text(track.name)
                                        .foregroundColor(.white)

                                    Spacer()

                                    if track.id == currentIndex {
                                        Image(systemName: "checkmark")
                                            .foregroundColor(.playerAccent)
                                    }
                                }
                                .padding(.horizontal, 16)
                                .padding(.vertical, 12)
                                .background(
                                    track.id == currentIndex
                                        ? Color.white.opacity(0.1) : Color.clear
                                )
                            }
                            .buttonStyle(.plain)
                        }
                    }
                }
                .frame(maxHeight: 300)
            }
            .frame(width: 350)
            .background(.ultraThinMaterial)
            .background(Color.black.opacity(0.3))
            .clipShape(RoundedRectangle(cornerRadius: PlayerMetrics.hudCornerRadius))
        }
    }
}

// MARK: - Settings Menu Overlay

struct SettingsMenuOverlay: View {
    let currentSpeed: Float
    let speedOptions: [Float]
    let onSelectSpeed: (Float) -> Void
    let onClose: () -> Void

    var body: some View {
        ZStack {
            Color.black.opacity(0.4)
                .onTapGesture { onClose() }

            VStack(spacing: 0) {
                // Header
                HStack {
                    Text("Paramètres")
                        .font(.clashDisplay(.semibold, size: 20))
                        .foregroundColor(.white)

                    Spacer()

                    Button(action: onClose) {
                        Image(systemName: "xmark")
                            .font(.clashDisplay(.medium, size: 16))
                            .foregroundColor(.white)
                    }
                    .buttonStyle(.plain)
                }
                .padding()

                Divider()
                    .background(Color.white.opacity(0.2))

                // Playback Speed Section
                VStack(alignment: .leading, spacing: 12) {
                    Text("Vitesse de lecture")
                        .font(.clashDisplay(.medium, size: 14))
                        .foregroundColor(.white.opacity(0.7))
                        .padding(.horizontal, 16)
                        .padding(.top, 12)

                    ScrollView(.horizontal, showsIndicators: false) {
                        HStack(spacing: 8) {
                            ForEach(speedOptions, id: \.self) { speed in
                                Button(action: { onSelectSpeed(speed) }) {
                                    Text(
                                        speed == 1.0
                                            ? "Normal" : "\(String(format: "%.2g", speed))x"
                                    )
                                    .font(.clashDisplay(.medium, size: 14))
                                    .foregroundColor(currentSpeed == speed ? .black : .white)
                                    .padding(.horizontal, 16)
                                    .padding(.vertical, 8)
                                    .background(
                                        currentSpeed == speed
                                            ? Color.playerAccent
                                            : Color.white.opacity(0.1),
                                        in: Capsule()
                                    )
                                }
                                .buttonStyle(.plain)
                            }
                        }
                        .padding(.horizontal, 16)
                    }
                    .padding(.bottom, 16)
                }
            }
            .frame(width: 380)
            .background(.ultraThinMaterial)
            .background(Color.black.opacity(0.3))
            .clipShape(RoundedRectangle(cornerRadius: PlayerMetrics.hudCornerRadius))
        }
    }
}
