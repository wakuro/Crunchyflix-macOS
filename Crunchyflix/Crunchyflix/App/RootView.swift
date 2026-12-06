//
//  RootView.swift
//  Crunchyflix
//
//  Root View - Switches between Auth and Main flows
//

import SwiftUI

struct RootView: View {

    @Environment(\.colorScheme) private var systemScheme
    @Environment(\.colorSchemeContrast) private var systemContrast
    @Environment(\.accessibilityReduceTransparency) private var reduceTransparency

    @State private var coordinator = AppCoordinator()
    @State private var networkMonitor = NetworkMonitor.shared

    var body: some View {
        let theme = ThemeManager.shared
        let obsidianScheme = theme.currentSkin == .obsidian ? theme.obsidian.mode.resolve(systemScheme) : nil
        ZStack {
            // Background (always visible)
            VisionBackgroundView()

            // Content based on state
            Group {
                if coordinator.isLoading {
                    // Loading State
                    LoadingView()
                        .transition(.opacity)
                } else if coordinator.isAuthenticated {
                    // Main Flow
                    MainFlowView()
                        .transition(
                            .asymmetric(
                                insertion: .opacity.combined(with: .scale(scale: 1.02)),
                                removal: .opacity
                            ))
                } else if coordinator.showProfileSelection {
                    // Profile Selection (Netflix-style)
                    ProfileSelectionView()
                        .transition(
                            .asymmetric(
                                insertion: .opacity.combined(with: .scale(scale: 1.02)),
                                removal: .opacity
                            ))
                } else {
                    // Auth Flow
                    AuthFlowView()
                        .transition(
                            .asymmetric(
                                insertion: .opacity.combined(with: .scale(scale: 0.98)),
                                removal: .opacity
                            ))
                }
            }
            .animation(.easeInOut(duration: 0.5), value: coordinator.isAuthenticated)
            .animation(.easeInOut(duration: 0.5), value: coordinator.showProfileSelection)
            .animation(.easeInOut(duration: 0.3), value: coordinator.isLoading)

            // Offline banner overlay
            VStack {
                OfflineBannerView()
                    .padding(.top, 60)
                Spacer()
            }
        }
        .environment(coordinator)
        .environment(networkMonitor)
        // Observe the host *outside* the override. Switching back to System must
        // see macOS even when this subtree was forced into the opposite scheme.
        .transformEnvironment(\.colorScheme) { scheme in
            if let obsidianScheme { scheme = obsidianScheme }
        }
        .tint(obsidianScheme == nil ? nil : theme.accentColor)
        .onChange(of: systemScheme, initial: true) { _, value in ThemeManager.shared.systemScheme = value }
        .onChange(of: systemContrast, initial: true) { _, value in ThemeManager.shared.increasedContrast = value == .increased }
        .onChange(of: reduceTransparency, initial: true) { _, value in ThemeManager.shared.reducedTransparency = value }
    }
}

// MARK: - Loading View

struct LoadingView: View {

    @State private var isAnimating = false

    var body: some View {
        VStack(spacing: 24) {
            // App Icon
            ZStack {
                Circle()
                    .fill(.ultraThinMaterial)
                    .frame(width: 100, height: 100)

                SakuraLogo(size: 55)
                    .scaleEffect(isAnimating ? 1.1 : 0.9)
                    .motionAwareAnimation(
                        .easeInOut(duration: 0.8).repeatForever(autoreverses: true),
                        value: isAnimating
                    )
            }

            Text("Crunchyflix")
                .font(.displayMedium)
                .foregroundColor(.textPrimary)

            ProgressView()
                .progressViewStyle(.circular)
                .tint(.white)
                .scaleEffect(1.2)
        }
        .onAppear {
            isAnimating = true
        }
    }
}

#Preview {
    RootView()
}
