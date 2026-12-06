import SwiftUI

/// Le rayon intérieur suit celui de l'image sans dépasser la moitié de la touche.
func obsidianActionRadius(mediaRadius: CGFloat, inset: CGFloat, height: CGFloat) -> CGFloat {
    min(max(4, mediaRadius - inset), height / 2)
}

/// Shared by the actual card action and the non-interactive settings preview.
struct ObsidianPlayFace: View {
    let title: String
    let radius: CGFloat
    let family: ObsidianFamily
    var highlighted = false

    var body: some View {
        let shape = RoundedRectangle(cornerRadius: radius, style: .continuous)
        HStack(spacing: 7) {
            Image(systemName: "play.fill")
            Text(title)
                .lineLimit(1)
        }
        .font(.clashDisplay(.semibold, size: 14))
        .foregroundStyle(Color(hex: 0x191218))
        .padding(.horizontal, 12)
        .frame(maxWidth: .infinity)
        .frame(height: 36)
        .background {
            shape.fill(family.playGradient)
                .shadow(color: .black.opacity(0.55), radius: highlighted ? 6 : 3, y: 2)
        }
        .overlay {
            shape.strokeBorder(
                LinearGradient(
                    colors: [.white.opacity(highlighted ? 0.9 : 0.65), .black.opacity(0.24)],
                    startPoint: .top, endPoint: .bottom),
                lineWidth: 1
            ).allowsHitTesting(false)
        }
        .contentShape(shape)
    }
}

struct ObsidianPlayButton: View {
    let title: String
    let radius: CGFloat
    let action: () -> Void
    var onFocusChange: (Bool) -> Void = { _ in }

    @FocusState private var isFocused: Bool
    @AccessibilityFocusState private var accessibilityFocused: Bool
    @State private var isHovered = false

    var body: some View {
        Button(action: action) {
            ObsidianPlayFace(
                title: title, radius: radius, family: ThemeManager.shared.obsidianFamily,
                highlighted: isHovered || isFocused)
        }
        .buttonStyle(.plain)
        .linkPointer()
        .focused($isFocused)
        .accessibilityFocused($accessibilityFocused)
        .onHover { isHovered = $0 }
        .onChange(of: isFocused || accessibilityFocused) { _, focused in onFocusChange(focused) }
        .obsidianActionFocus(isFocused, radius: radius)
    }
}

struct ObsidianFavoriteButton: View {
    let isFavorite: Bool
    let radius: CGFloat
    let action: () -> Void
    var onFocusChange: (Bool) -> Void = { _ in }

    @FocusState private var isFocused: Bool
    @AccessibilityFocusState private var accessibilityFocused: Bool
    @State private var isHovered = false

    var body: some View {
        let shape = RoundedRectangle(cornerRadius: radius, style: .continuous)
        let family = ThemeManager.shared.obsidianFamily
        let top = Color(hex: ObsidianFamily.mix(0x30292E, family.low, isHovered ? 0.24 : 0.11))
        Button(action: action) {
            Image(systemName: isFavorite ? "heart.fill" : "heart")
                .font(.system(size: 15, weight: .semibold))
                .foregroundStyle(isFavorite ? family.highlight : .white)
                .frame(width: 36, height: 36)
                .background(
                    LinearGradient(
                        colors: [top, Color(hex: 0x151217)], startPoint: .topLeading,
                        endPoint: .bottomTrailing), in: shape
                )
                .overlay {
                    shape.strokeBorder(
                        LinearGradient(
                            colors: [.white.opacity(0.8), .white.opacity(0.44)],
                            startPoint: .top, endPoint: .bottom), lineWidth: 1
                    )
                    .allowsHitTesting(false)
                }
                .shadow(color: .black.opacity(0.45), radius: 4, y: 2)
                .contentShape(shape)
        }
        .buttonStyle(.plain)
        .linkPointer()
        .focused($isFocused)
        .accessibilityFocused($accessibilityFocused)
        .onHover { isHovered = $0 }
        .onChange(of: isFocused || accessibilityFocused) { _, focused in onFocusChange(focused) }
        .accessibilityLabel(isFavorite ? "Retirer des favoris" : "Ajouter aux favoris")
        .obsidianActionFocus(isFocused, radius: radius)
    }
}

extension View {
    /// A double keyline stays legible against either end of the image range.
    func obsidianActionFocus(_ isFocused: Bool, radius: CGFloat) -> some View {
        overlay {
            if isFocused {
                let shape = RoundedRectangle(cornerRadius: radius, style: .continuous)
                shape.strokeBorder(.black, lineWidth: 4)
                    .overlay(shape.strokeBorder(.white, lineWidth: 2))
                    .allowsHitTesting(false)
            }
        }
    }

    /// Inactive controls still accept keyboard/VoiceOver focus, but not invisible mouse clicks.
    func obsidianActionVisibility(_ shown: Bool) -> some View {
        opacity(shown ? 1 : 0).allowsHitTesting(shown)
    }
}
