//
//  LoadingView.swift
//  Crunchyflix
//
//  Custom animated loading screen with Sakura logo animation
//

import SwiftUI

// MARK: - Main Loading View Style

struct SakuraLoadingStyle: ProgressViewStyle {
    @State private var isAnimating = false
    @State private var pulseScale: CGFloat = 1.0
    @State private var rotation: Double = 0
    @State private var glowOpacity: Double = 0.3
    @State private var petalRotation: Double = 0
    @State private var dotOpacity: [Double] = [0.3, 0.3, 0.3]

    func makeBody(configuration: Configuration) -> some View {
        ZStack {
            // Background gradient removed to match app theme
            // backgroundGradient

            VStack(spacing: 50) {
                // Animated Sakura Logo
                sakuraLogoAnimation

                // Brand name
                brandText

                // Loading dots
                loadingDots
            }
        }
    }

    // MARK: - Background

    private var backgroundGradient: some View {
        LinearGradient(
            gradient: Gradient(colors: [
                Color(red: 0.05, green: 0.05, blue: 0.1),
                Color(red: 0.1, green: 0.05, blue: 0.12),
                Color(red: 0.05, green: 0.05, blue: 0.1),
            ]),
            startPoint: .topLeading,
            endPoint: .bottomTrailing
        )
        .ignoresSafeArea()
    }

    // MARK: - Sakura Logo Animation

    private var sakuraLogoAnimation: some View {
        ZStack {
            // Outer glow rings
            ForEach(0..<3, id: \.self) { index in
                Circle()
                    .stroke(
                        LinearGradient(
                            colors: [
                                Color.appAccent.opacity(0.4 - Double(index) * 0.1),
                                Color.appAccent.opacity(0.2 - Double(index) * 0.05),
                            ],
                            startPoint: .topLeading,
                            endPoint: .bottomTrailing
                        ),
                        lineWidth: 2
                    )
                    .frame(width: 140 + CGFloat(index) * 35, height: 140 + CGFloat(index) * 35)
                    .scaleEffect(pulseScale + CGFloat(index) * 0.03)
                    .opacity(glowOpacity - Double(index) * 0.1)
            }

            // Rotating particles (mini sakura petals)
            ForEach(0..<8, id: \.self) { index in
                Circle()
                    .fill(Color.appAccent.opacity(0.4))
                    .frame(width: 6, height: 6)
                    .offset(y: -90)
                    .rotationEffect(.degrees(Double(index) * 45 + petalRotation))
                    .opacity(glowOpacity)
            }

            // Main Sakura Logo with glow
            ZStack {
                // Glow effect behind logo
                SakuraLogo(size: 100)
                    .blur(radius: 20)
                    .opacity(glowOpacity)

                // Main logo
                SakuraLogo(size: 100)
                    .shadow(color: Color.appAccent.opacity(0.5), radius: 15, x: 0, y: 0)
            }
            .scaleEffect(pulseScale)
            .rotationEffect(.degrees(rotation))
        }
        .onAppear {
            startAnimations()
        }
    }

    // MARK: - Brand Text

    private var brandText: some View {
        HStack(spacing: 0) {
            Text("Crunchy")
                .font(.clashDisplay(.bold, size: 28))
                .foregroundColor(.white)
            Text("flix")
                .font(.clashDisplay(.bold, size: 28))
                .foregroundStyle(
                    LinearGradient(
                        colors: [.appAccent, .appAccent.opacity(0.7)],
                        startPoint: .leading,
                        endPoint: .trailing
                    )
                )
        }
        .opacity(isAnimating ? 1.0 : 0.7)
        .motionAwareAnimation(
            Animation.easeInOut(duration: 1.5).repeatForever(autoreverses: true),
            value: isAnimating
        )
    }

    // MARK: - Loading Dots

    private var loadingDots: some View {
        HStack(spacing: 10) {
            ForEach(0..<3, id: \.self) { index in
                Circle()
                    .fill(Color.appAccent)
                    .frame(width: 10, height: 10)
                    .opacity(dotOpacity[index])
                    .scaleEffect(dotOpacity[index] > 0.5 ? 1.3 : 1.0)
            }
        }
        .onAppear {
            animateDots()
        }
    }

    // MARK: - Animations

    private func startAnimations() {
        isAnimating = true

        // Mouvement réduit : état statique lisible, aucune boucle infinie (UI-05)
        guard !MotionPreferences.reduceMotion else {
            pulseScale = 1.0
            glowOpacity = 0.4
            return
        }

        // Pulse animation
        withAnimation(
            Animation.easeInOut(duration: 1.5)
                .repeatForever(autoreverses: true)
        ) {
            pulseScale = 1.1
            glowOpacity = 0.6
        }

        // Subtle rotation
        withAnimation(
            Animation.linear(duration: 30)
                .repeatForever(autoreverses: false)
        ) {
            rotation = 360
        }

        // Particle rotation (faster)
        withAnimation(
            Animation.linear(duration: 8)
                .repeatForever(autoreverses: false)
        ) {
            petalRotation = 360
        }
    }

    private func animateDots() {
        guard !MotionPreferences.reduceMotion else {
            dotOpacity = [1.0, 1.0, 1.0]
            return
        }

        for index in 0..<3 {
            DispatchQueue.main.asyncAfter(deadline: .now() + Double(index) * 0.25) {
                withAnimation(
                    Animation.easeInOut(duration: 0.5)
                        .repeatForever(autoreverses: true)
                ) {
                    dotOpacity[index] = 1.0
                }
            }
        }
    }
}

// MARK: - Compact Loading Indicator (for inline use)

struct CompactLoadingStyle: ProgressViewStyle {
    @State private var rotation: Double = 0
    @State private var scale: CGFloat = 1.0

    var size: CGFloat = 40
    var showText: Bool = true

    func makeBody(configuration: Configuration) -> some View {
        VStack(spacing: 12) {
            ZStack {
                // Spinning ring
                Circle()
                    .stroke(
                        AngularGradient(
                            gradient: Gradient(colors: [
                                .appAccent.opacity(0.1),
                                .appAccent,
                                .appAccent.opacity(0.5),
                                .appAccent.opacity(0.1),
                            ]),
                            center: .center
                        ),
                        style: StrokeStyle(lineWidth: 3, lineCap: .round)
                    )
                    .frame(width: size, height: size)
                    .rotationEffect(.degrees(rotation))

                // Center Sakura
                SakuraLogo(size: size * 0.6)
                    .scaleEffect(scale)
            }

            if showText {
                Text("Chargement...")
                    .font(.caption)
                    .foregroundColor(.secondary)
            }
        }
        .onAppear {
            guard !MotionPreferences.reduceMotion else { return }

            withAnimation(
                Animation.linear(duration: 1)
                    .repeatForever(autoreverses: false)
            ) {
                rotation = 360
            }

            withAnimation(
                Animation.easeInOut(duration: 0.8)
                    .repeatForever(autoreverses: true)
            ) {
                scale = 1.15
            }
        }
    }
}

// MARK: - Style Extensions

extension ProgressViewStyle where Self == SakuraLoadingStyle {
    static var sakura: SakuraLoadingStyle { .init() }
}

extension ProgressViewStyle where Self == CompactLoadingStyle {
    static func compact(size: CGFloat = 40, showText: Bool = true) -> CompactLoadingStyle {
        CompactLoadingStyle(size: size, showText: showText)
    }
    static var compact: CompactLoadingStyle { .init() }
}

// MARK: - Backwards Compatibility
// Keep these for existing code to prevent compilation errors before we update them all
struct SakuraLoadingView: View {
    var body: some View {
        ProgressView()
            .progressViewStyle(.sakura)
    }
}

struct CompactLoadingView: View {
    var size: CGFloat = 40
    var showText: Bool = true

    var body: some View {
        ProgressView()
            .progressViewStyle(.compact(size: size, showText: showText))
    }
}

// MARK: - Preview

#Preview("Full Loading") {
    SakuraLoadingView()
}

#Preview("Compact Loading") {
    VStack(spacing: 40) {
        CompactLoadingView()
        CompactLoadingView(size: 30, showText: false)
    }
    .padding()
    .background(Color.black)
}
