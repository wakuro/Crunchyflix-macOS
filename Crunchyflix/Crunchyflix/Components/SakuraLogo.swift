//
//  SakuraLogo.swift
//  Crunchyflix
//
//  Custom Sakura/Cherry Blossom Logo
//

import SwiftUI

// MARK: - Sakura Logo View

struct SakuraLogo: View {

    var size: CGFloat = 40
    var petalColor: Color = .appAccent
    var centerColor: Color = .appAccent.opacity(0.8)

    var body: some View {
        Canvas { context, canvasSize in
            let center = CGPoint(x: canvasSize.width / 2, y: canvasSize.height / 2)
            let scale = min(canvasSize.width, canvasSize.height) / 100

            // Draw 5 petals
            for rotation in stride(from: 0, to: 360, by: 72) {
                var petalPath = createPetalPath(scale: scale)

                let transform = CGAffineTransform(translationX: center.x, y: center.y)
                    .rotated(by: CGFloat(rotation) * .pi / 180)

                petalPath = petalPath.applying(transform)

                context.fill(petalPath, with: .color(petalColor))
            }

            // Draw center circle
            let centerCircle = Path(
                ellipseIn: CGRect(
                    x: center.x - 4 * scale,
                    y: center.y - 4 * scale,
                    width: 8 * scale,
                    height: 8 * scale
                ))
            context.fill(centerCircle, with: .color(centerColor))

            // Draw inner petal cuts (darker notches for depth)
            for rotation in stride(from: 0, to: 360, by: 72) {
                var notchPath = createNotchPath(scale: scale)

                let transform = CGAffineTransform(translationX: center.x, y: center.y)
                    .rotated(by: CGFloat(rotation) * .pi / 180)

                notchPath = notchPath.applying(transform)

                context.fill(notchPath, with: .color(Color.black.opacity(0.15)))
            }
        }
        .frame(width: size, height: size)
    }

    // MARK: - Path Creation

    private func createPetalPath(scale: CGFloat) -> Path {
        Path { path in
            // Main petal shape
            path.move(to: CGPoint(x: 0, y: 0))

            // Left curve
            path.addCurve(
                to: CGPoint(x: -12 * scale, y: -42 * scale),
                control1: CGPoint(x: -10 * scale, y: -15 * scale),
                control2: CGPoint(x: -18 * scale, y: -30 * scale)
            )

            // Top notch (heart shape)
            path.addCurve(
                to: CGPoint(x: 0 * scale, y: -35 * scale),
                control1: CGPoint(x: -5 * scale, y: -35 * scale),
                control2: CGPoint(x: -2 * scale, y: -35 * scale)
            )

            path.addCurve(
                to: CGPoint(x: 12 * scale, y: -42 * scale),
                control1: CGPoint(x: 2 * scale, y: -35 * scale),
                control2: CGPoint(x: 5 * scale, y: -35 * scale)
            )

            // Right curve back to center
            path.addCurve(
                to: CGPoint(x: 0, y: 0),
                control1: CGPoint(x: 18 * scale, y: -30 * scale),
                control2: CGPoint(x: 10 * scale, y: -15 * scale)
            )

            path.closeSubpath()
        }
    }

    private func createNotchPath(scale: CGFloat) -> Path {
        Path { path in
            // Small inner notch for depth
            path.move(to: CGPoint(x: 0, y: -8 * scale))

            path.addCurve(
                to: CGPoint(x: -5 * scale, y: -18 * scale),
                control1: CGPoint(x: -4 * scale, y: -10 * scale),
                control2: CGPoint(x: -7 * scale, y: -14 * scale)
            )

            path.addCurve(
                to: CGPoint(x: 0 * scale, y: -15 * scale),
                control1: CGPoint(x: -2 * scale, y: -15 * scale),
                control2: CGPoint(x: -1 * scale, y: -15 * scale)
            )

            path.addCurve(
                to: CGPoint(x: 5 * scale, y: -18 * scale),
                control1: CGPoint(x: 1 * scale, y: -15 * scale),
                control2: CGPoint(x: 2 * scale, y: -15 * scale)
            )

            path.addCurve(
                to: CGPoint(x: 0, y: -8 * scale),
                control1: CGPoint(x: 7 * scale, y: -14 * scale),
                control2: CGPoint(x: 4 * scale, y: -10 * scale)
            )

            path.closeSubpath()
        }
    }
}

// MARK: - Simplified Sakura (Shape version)

struct SakuraShape: Shape {
    func path(in rect: CGRect) -> Path {
        let scale = min(rect.width, rect.height) / 100
        let center = CGPoint(x: rect.midX, y: rect.midY)

        var combinedPath = Path()

        // Draw 5 petals
        for rotation in stride(from: 0, to: 360, by: 72) {
            var petalPath = createPetal(scale: scale)

            let transform = CGAffineTransform(translationX: center.x, y: center.y)
                .rotated(by: CGFloat(rotation) * .pi / 180)

            petalPath = petalPath.applying(transform)
            combinedPath.addPath(petalPath)
        }

        return combinedPath
    }

    private func createPetal(scale: CGFloat) -> Path {
        Path { path in
            path.move(to: CGPoint(x: 0, y: 0))

            path.addCurve(
                to: CGPoint(x: -12 * scale, y: -42 * scale),
                control1: CGPoint(x: -10 * scale, y: -15 * scale),
                control2: CGPoint(x: -18 * scale, y: -30 * scale)
            )

            path.addCurve(
                to: CGPoint(x: 0 * scale, y: -35 * scale),
                control1: CGPoint(x: -5 * scale, y: -35 * scale),
                control2: CGPoint(x: -2 * scale, y: -35 * scale)
            )

            path.addCurve(
                to: CGPoint(x: 12 * scale, y: -42 * scale),
                control1: CGPoint(x: 2 * scale, y: -35 * scale),
                control2: CGPoint(x: 5 * scale, y: -35 * scale)
            )

            path.addCurve(
                to: CGPoint(x: 0, y: 0),
                control1: CGPoint(x: 18 * scale, y: -30 * scale),
                control2: CGPoint(x: 10 * scale, y: -15 * scale)
            )

            path.closeSubpath()
        }
    }
}

// MARK: - Color Extension for Hex

extension Color {
    init(hex: String) {
        let hex = hex.trimmingCharacters(in: CharacterSet.alphanumerics.inverted)
        var int: UInt64 = 0
        Scanner(string: hex).scanHexInt64(&int)
        let a: UInt64
        let r: UInt64
        let g: UInt64
        let b: UInt64
        switch hex.count {
        case 3:  // RGB (12-bit)
            (a, r, g, b) = (255, (int >> 8) * 17, (int >> 4 & 0xF) * 17, (int & 0xF) * 17)
        case 6:  // RGB (24-bit)
            (a, r, g, b) = (255, int >> 16, int >> 8 & 0xFF, int & 0xFF)
        case 8:  // ARGB (32-bit)
            (a, r, g, b) = (int >> 24, int >> 16 & 0xFF, int >> 8 & 0xFF, int & 0xFF)
        default:
            (a, r, g, b) = (1, 1, 1, 0)
        }

        self.init(
            .sRGB,
            red: Double(r) / 255,
            green: Double(g) / 255,
            blue: Double(b) / 255,
            opacity: Double(a) / 255
        )
    }
}

// MARK: - Sakura Colors

extension Color {
    static let sakuraPink = Color(hex: "E0BFB8")
    static let sakuraGold = Color(hex: "E0BFB8")
    static let sakuraDark = Color(hex: "C9A8A1")
}

// MARK: - Preview

#Preview("Sakura Logo") {
    ZStack {
        Color.black.ignoresSafeArea()

        VStack(spacing: 40) {
            // Different sizes
            HStack(spacing: 30) {
                SakuraLogo(size: 30)
                SakuraLogo(size: 50)
                SakuraLogo(size: 80)
            }

            // With text
            HStack(spacing: 12) {
                SakuraLogo(size: 32)
                Text("Crunchyflix")
                    .font(.clashDisplay(.bold, size: 24))
                    .foregroundColor(.white)
            }
            .padding(.horizontal, 24)
            .padding(.vertical, 14)
            .background(.ultraThinMaterial, in: Capsule())

            // Shape version (single color)
            SakuraShape()
                .fill(Color.sakuraPink)
                .frame(width: 60, height: 60)
        }
    }
}
