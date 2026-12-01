//
//  OfflineIndicatorView.swift
//  Crunchyflix
//
//  Displays network connectivity status indicator
//  Shows offline mode warning and allows toggling
//

import SwiftUI

/// A small indicator showing the current network status
struct OfflineIndicatorView: View {

    @Environment(NetworkMonitor.self) private var networkMonitor
    @State private var isHovered = false

    var body: some View {
        if !networkMonitor.isEffectivelyOnline {
            HStack(spacing: 8) {
                Image(systemName: "wifi.slash")
                    .font(.clashDisplay(.medium, size: 14))

                Text(statusText)
                    .font(.clashDisplay(.medium, size: 13))
            }
            .foregroundColor(.white)
            .padding(.horizontal, 12)
            .padding(.vertical, 6)
            .background(
                Capsule()
                    .fill(statusColor.opacity(0.85))
            )
            .overlay(
                Capsule()
                    .stroke(Color.white.opacity(0.2), lineWidth: 1)
            )
            .scaleEffect(isHovered ? 1.05 : 1.0)
            .animation(.spring(response: 0.3), value: isHovered)
            .onHover { isHovered = $0 }
            .onTapGesture {
                if networkMonitor.isConnected {
                    networkMonitor.toggleOfflineMode()
                }
            }
            .help(helpText)
        }
    }

    private var statusText: String {
        if !networkMonitor.isConnected {
            return "Hors ligne"
        } else if networkMonitor.offlineModeEnabled {
            return "Mode hors ligne"
        } else {
            return "Connecté"
        }
    }

    private var statusColor: Color {
        if !networkMonitor.isConnected {
            return .red
        } else if networkMonitor.offlineModeEnabled {
            return .orange
        } else {
            return .green
        }
    }

    private var helpText: String {
        if !networkMonitor.isConnected {
            return "Aucune connexion internet"
        } else if networkMonitor.offlineModeEnabled {
            return "Cliquez pour désactiver le mode hors ligne"
        } else {
            return "Connecté via \(networkMonitor.connectionType.rawValue)"
        }
    }
}

/// A larger offline banner for prominent display
struct OfflineBannerView: View {

    @Environment(NetworkMonitor.self) private var networkMonitor
    @State private var isExpanded = true

    var body: some View {
        if !networkMonitor.isEffectivelyOnline {
            VStack(spacing: 0) {
                HStack(spacing: 16) {
                    // Icon
                    ZStack {
                        Circle()
                            .fill(Color.orange.opacity(0.2))
                            .frame(width: 44, height: 44)

                        Image(systemName: "wifi.slash")
                            .font(.clashDisplay(.semibold, size: 20))
                            .foregroundColor(.orange)
                    }

                    // Message
                    VStack(alignment: .leading, spacing: 4) {
                        Text(
                            networkMonitor.isConnected
                                ? "Mode hors ligne activé" : "Connexion perdue"
                        )
                        .font(.clashDisplay(.semibold, size: 15))
                        .foregroundColor(.white)

                        Text(descriptionText)
                            .font(.clashDisplay(.regular, size: 13))
                            .foregroundColor(.white.opacity(0.7))
                    }

                    Spacer()

                    // Actions
                    if networkMonitor.isConnected && networkMonitor.offlineModeEnabled {
                        Button(action: {
                            networkMonitor.setOfflineMode(false)
                        }) {
                            Text("Reconnecter")
                                .font(.clashDisplay(.medium, size: 13))
                                .foregroundColor(.orange)
                                .padding(.horizontal, 16)
                                .padding(.vertical, 8)
                                .background(Color.orange.opacity(0.15))
                                .cornerRadius(8)
                        }
                        .buttonStyle(.plain)
                    }

                    // Dismiss
                    Button(action: {
                        withAnimation(.easeInOut(duration: 0.25)) {
                            isExpanded = false
                        }
                    }) {
                        Image(systemName: "xmark")
                            .font(.clashDisplay(.medium, size: 12))
                            .foregroundColor(.white.opacity(0.6))
                            .padding(8)
                    }
                    .buttonStyle(.plain)
                }
                .padding(.horizontal, 20)
                .padding(.vertical, 12)
                .background(
                    RoundedRectangle(cornerRadius: 12)
                        .fill(Color.black.opacity(0.6))
                        .background(.ultraThinMaterial)
                        .clipShape(RoundedRectangle(cornerRadius: 12))
                )
                .overlay(
                    RoundedRectangle(cornerRadius: 12)
                        .stroke(Color.orange.opacity(0.3), lineWidth: 1)
                )
            }
            .padding(.horizontal, 20)
            .transition(
                .asymmetric(
                    insertion: .move(edge: .top).combined(with: .opacity),
                    removal: .opacity
                )
            )
            .opacity(isExpanded ? 1 : 0)
            .frame(height: isExpanded ? nil : 0)
            .clipped()
        }
    }

    private var descriptionText: String {
        if !networkMonitor.isConnected {
            return "Le contenu mis en cache est disponible"
        } else {
            return "Navigation en mode hors ligne"
        }
    }
}

/// A view modifier that adds offline status indicator to any view
struct OfflineStatusModifier: ViewModifier {
    enum Position {
        case topLeading
        case topTrailing
        case bottomLeading
        case bottomTrailing
    }

    let position: Position

    func body(content: Content) -> some View {
        content
            .overlay(alignment: overlayAlignment) {
                OfflineIndicatorView()
                    .padding(16)
            }
    }

    private var overlayAlignment: Alignment {
        switch position {
        case .topLeading: return .topLeading
        case .topTrailing: return .topTrailing
        case .bottomLeading: return .bottomLeading
        case .bottomTrailing: return .bottomTrailing
        }
    }
}

extension View {
    /// Adds an offline status indicator to the view
    func offlineIndicator(position: OfflineStatusModifier.Position = .topTrailing) -> some View {
        modifier(OfflineStatusModifier(position: position))
    }
}

#Preview("Offline Indicator") {
    ZStack {
        Color.black.ignoresSafeArea()

        VStack(spacing: 30) {
            OfflineIndicatorView()
            OfflineBannerView()
        }
        .padding()
    }
    .environment(NetworkMonitor.shared)
}
