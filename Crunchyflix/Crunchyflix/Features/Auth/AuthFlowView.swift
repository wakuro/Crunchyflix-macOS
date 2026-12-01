//
//  AuthFlowView.swift
//  Crunchyflix
//
//  Authentication Flow Container
//  Manages: ServerSelectionView -> LoginView
//

import SwiftUI

// MARK: - Auth Step Enum

enum AuthStep {
    case serverSelection
    case login
}

// MARK: - Auth Flow View

struct AuthFlowView: View {

    @Environment(AppCoordinator.self) var coordinator
    @State private var currentStep: AuthStep = .serverSelection
    @State private var serverURL: String = ""
    @State private var serverInfo: ServerInfo?

    var body: some View {
        VStack {
            // Header with Logo
            VStack(spacing: 12) {
                SakuraLogo(size: 60)

                Text("Crunchyflix")
                    .font(.displayLarge)
                    .foregroundColor(.textPrimary)

                Text("Connectez-vous à votre serveur Jellyfin")
                    .font(.bodyText)
                    .foregroundColor(.textSecondary)
            }
            .padding(.top, 60)

            Spacer()

            // Dynamic Content
            Group {
                switch currentStep {
                case .serverSelection:
                    ServerSelectionView(
                        serverURL: $serverURL,
                        serverInfo: $serverInfo,
                        onContinue: {
                            withAnimation(.easeInOut(duration: 0.3)) {
                                currentStep = .login
                            }
                        }
                    )
                    .transition(
                        .asymmetric(
                            insertion: .move(edge: .leading).combined(with: .opacity),
                            removal: .move(edge: .leading).combined(with: .opacity)
                        ))

                case .login:
                    LoginView(
                        serverURL: serverURL,
                        serverInfo: serverInfo,
                        onBack: {
                            withAnimation(.easeInOut(duration: 0.3)) {
                                currentStep = .serverSelection
                            }
                        }
                    )
                    .transition(
                        .asymmetric(
                            insertion: .move(edge: .trailing).combined(with: .opacity),
                            removal: .move(edge: .trailing).combined(with: .opacity)
                        ))
                }
            }

            Spacer()

            // Footer
            Text("Crunchyflix v1.0 • Jellyfin Client")
                .font(.caption)
                .foregroundColor(.textTertiary)
                .padding(.bottom, 30)
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
    }
}

// MARK: - Server Selection View

struct ServerSelectionView: View {

    @Environment(AppCoordinator.self) private var coordinator
    @Binding var serverURL: String
    @Binding var serverInfo: ServerInfo?
    var onContinue: () -> Void

    @State private var isConnecting: Bool = false
    @State private var errorMessage: String?

    var body: some View {
        VStack(spacing: 24) {
            Image(systemName: "server.rack")
                .font(.clashDisplay(.regular, size: 48))
                .foregroundColor(.appAccent)

            Text("Connexion au Serveur")
                .font(.headline)
                .foregroundColor(.textPrimary)

            // URL Input
            VStack(alignment: .leading, spacing: 8) {
                HStack {
                    Image(systemName: "link")
                        .foregroundColor(.textTertiary)
                    TextField("jellyfin.example.com", text: $serverURL)
                        .accessibilityLabel("Adresse du serveur Jellyfin")
                        .textFieldStyle(.plain)
                        .foregroundColor(.textPrimary)
                        .onSubmit { connectToServer() }

                    if isConnecting {
                        ProgressView()
                            .scaleEffect(0.7)
                    }
                }
                .padding()
                .background(
                    RoundedRectangle(cornerRadius: 12)
                        .fill(.ultraThinMaterial)
                )
                .overlay(
                    RoundedRectangle(cornerRadius: 12)
                        .stroke(Color.white.opacity(0.1), lineWidth: 1)
                )

                // Error message
                if let error = errorMessage {
                    Text(error)
                        .font(.caption)
                        .foregroundColor(.red)
                }

                // Help text for URL
                Text("Exemple: jellyfin.example.com ou 192.168.1.10:8096")
                    .font(.smallCaption)
                    .foregroundColor(.textTertiary)
            }
            .frame(maxWidth: 400)

            // Single connect button
            Button(action: connectToServer) {
                HStack(spacing: 8) {
                    if isConnecting {
                        ProgressView()
                            .scaleEffect(0.8)
                    }
                    Text(isConnecting ? "Connexion..." : "Connecter")
                }
                .frame(minWidth: 150)
            }
            .buttonStyle(.cinemaPrimary)
            .disabled(serverURL.isEmpty || isConnecting)
            .opacity(serverURL.isEmpty ? 0.6 : 1)

            // Connexion en clair vers une adresse publique : identifiants et
            // jeton transitent en HTTP lisible (SEC-06)
            if !serverURL.isEmpty,
                JellyfinAPI.normalizeServerURL(serverURL).hasPrefix("http://")
            {
                Label(
                    "HTTP ne chiffre ni ton mot de passe ni ta session. Utilise HTTPS si ton serveur le permet.",
                    systemImage: "exclamationmark.triangle.fill"
                )
                .font(.clashDisplay(.regular, size: 12))
                .foregroundColor(.warningAmber)
                .fixedSize(horizontal: false, vertical: true)
                .frame(maxWidth: 380, alignment: .leading)
            }
        }
        .padding(40)
        .cinemaGlassStyle(radius: 24)
        .frame(maxWidth: 500)
    }

    private func connectToServer() {
        guard !serverURL.isEmpty, !isConnecting else { return }

        isConnecting = true
        errorMessage = nil

        // Un seul chemin d'enregistrement du serveur : celui du coordinateur,
        // qui écrit à la fois ConfigManager et UserDefaults (BUG-11).
        let normalizedURL = coordinator.normalizeServerURL(serverURL)

        Task {
            do {
                let info = try await coordinator.connectToServer(url: normalizedURL)
                await MainActor.run {
                    serverInfo = info
                    serverURL = normalizedURL
                    isConnecting = false
                    onContinue()
                }
            } catch let error as JellyfinAPIError {
                await MainActor.run {
                    errorMessage = error.localizedDescription
                    isConnecting = false
                }
            } catch {
                await MainActor.run {
                    errorMessage = "Impossible de contacter le serveur"
                    isConnecting = false
                }
            }
        }
    }
}

// MARK: - Login View

struct LoginView: View {

    @Environment(AppCoordinator.self) var coordinator

    var serverURL: String
    var serverInfo: ServerInfo?
    var onBack: () -> Void

    @State private var username: String = ""
    @State private var password: String = ""
    @State private var isLoading: Bool = false
    @State private var errorMessage: String?

    var body: some View {
        VStack(spacing: 24) {
            // Back button
            HStack {
                Button(action: onBack) {
                    HStack(spacing: 6) {
                        Image(systemName: "chevron.left")
                        Text("Retour")
                    }
                    .font(.body)
                    .foregroundColor(.textSecondary)
                }
                .buttonStyle(.plain)

                Spacer()
            }

            Image(systemName: "person.circle.fill")
                .font(.clashDisplay(.regular, size: 48))
                .foregroundColor(.appAccent)

            Text("Connexion")
                .font(.headline)
                .foregroundColor(.textPrimary)

            // Server info
            HStack(spacing: 8) {
                Image(systemName: "server.rack")
                    .foregroundColor(.green)
                Text(serverInfo?.serverName ?? serverURL)
                    .foregroundColor(.textSecondary)
            }
            .font(.caption)

            // Input fields
            VStack(spacing: 16) {
                // Username Input
                HStack {
                    Image(systemName: "person")
                        .foregroundColor(.textTertiary)
                    TextField("Nom d'utilisateur", text: $username)
                        .accessibilityLabel("Nom d’utilisateur")
                        .textFieldStyle(.plain)
                        .foregroundColor(.textPrimary)
                        .autocorrectionDisabled()
                }
                .padding()
                .background(
                    RoundedRectangle(cornerRadius: 12)
                        .fill(.ultraThinMaterial)
                )
                .overlay(
                    RoundedRectangle(cornerRadius: 12)
                        .stroke(Color.white.opacity(0.1), lineWidth: 1)
                )

                // Password Input
                HStack {
                    Image(systemName: "lock")
                        .foregroundColor(.textTertiary)
                    SecureField("Mot de passe", text: $password)
                        .accessibilityLabel("Mot de passe")
                        .textFieldStyle(.plain)
                        .foregroundColor(.textPrimary)
                        .onSubmit { login() }
                }
                .padding()
                .background(
                    RoundedRectangle(cornerRadius: 12)
                        .fill(.ultraThinMaterial)
                )
                .overlay(
                    RoundedRectangle(cornerRadius: 12)
                        .stroke(Color.white.opacity(0.1), lineWidth: 1)
                )
            }
            .frame(maxWidth: 350)

            // Error message
            if let error = errorMessage {
                Text(error)
                    .font(.caption)
                    .foregroundColor(.red)
                    .multilineTextAlignment(.center)
            }

            // Login button
            Button(action: login) {
                HStack {
                    if isLoading {
                        ProgressView()
                            .scaleEffect(0.8)
                    }
                    Text(isLoading ? "Connexion..." : "Se connecter")
                }
            }
            .buttonStyle(.cinemaPrimary)
            .disabled(username.isEmpty || password.isEmpty || isLoading)
            .opacity(username.isEmpty || password.isEmpty ? 0.6 : 1)
        }
        .padding(40)
        .cinemaGlassStyle(radius: 24)
        .frame(maxWidth: 500)
    }

    private func login() {
        guard !username.isEmpty, !password.isEmpty else { return }

        isLoading = true
        errorMessage = nil

        Task {
            do {
                try await coordinator.login(
                    serverURL: serverURL,
                    username: username,
                    password: password
                )
            } catch let error as JellyfinAPIError {
                errorMessage = error.localizedDescription
            } catch {
                errorMessage = "Erreur de connexion"
            }
            isLoading = false
        }
    }
}

#Preview {
    ZStack {
        CinemaBackgroundView()
        AuthFlowView()
    }
    .environment(AppCoordinator())
}
