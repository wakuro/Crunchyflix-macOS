import SwiftUI

/// Keep a quiet backing behind text even when the blurred image is pure black
/// in light mode (or pure white in dark mode). The slider controls the top coat.
struct ObsidianGlassBackground: View {
    var body: some View {
        let palette = ThemeManager.shared.palette
        if palette.surfaceOpacity >= 1 {
            palette.surface
        } else {
            Rectangle().fill(.ultraThinMaterial)
                .overlay(palette.background.opacity(ObsidianTokens.glassBackingOpacity))
                .overlay(palette.surface.opacity(palette.surfaceOpacity))
        }
    }
}
