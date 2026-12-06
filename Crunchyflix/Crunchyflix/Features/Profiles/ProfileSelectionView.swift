//
//  ProfileSelectionView.swift
//  Crunchyflix
//
//  Netflix-style "Who's watching?" profile selection screen
//  - Fetches real user profiles from Jellyfin server
//  - Falls back to manual login if no public users are available
//  - Supports profile image upload to Jellyfin server
//  - Mémorise le jeton de session Jellyfin dans le Keychain (jamais le mot de passe)
//

import AppKit
import Kingfisher
import SwiftUI
import UniformTypeIdentifiers

// MARK: - Profile Selection View

struct ProfileSelectionView: View {
    @Environment(AppCoordinator.self) var coordinator

    @State private var users: [UserProfile] = []
    @State private var isLoading = true
    @State private var selectedUser: UserProfile?
    @State private var showPasswordPrompt = false
    @State private var showManualLogin = false
    @State private var showImagePicker = false
    @State private var username = ""
    @State private var password = ""
    /// Mémoriser la session = conserver le *jeton* Jellyfin dans le Keychain.
    /// Le mot de passe n'est jamais écrit sur disque (SEC-02).
    @State private var rememberSession = true
    @State private var errorMessage: String?
    @State private var hoveredUserId: String?
    @State private var isAuthenticating = false
    @State private var isUploadingImage = false
    @State private var animateIn = false

    private let columns = [
        GridItem(.adaptive(minimum: 150, maximum: 200), spacing: 40)
    ]

    var body: some View {
        ZStack {
            // Premium Background
            backgroundGradient

            VStack(spacing: 0) {
                Spacer()

                // Logo with animation
                logoSection
                    .opacity(animateIn ? 1 : 0)
                    .offset(y: animateIn ? 0 : -20)

                Spacer().frame(height: 30)

                // Title
                Text(showManualLogin ? "Connexion" : "Qui regarde ?")
                    .font(.clashDisplay(.semibold, size: 36))
                    .foregroundColor(.white)
                    .opacity(animateIn ? 1 : 0)
                    .offset(y: animateIn ? 0 : 10)

                Spacer().frame(height: 50)

                // Content
                if showManualLogin {
                    manualLoginForm
                        .opacity(animateIn ? 1 : 0)
                        .offset(y: animateIn ? 0 : 20)
                } else {
                    profilesGrid
                        .opacity(animateIn ? 1 : 0)
                        .offset(y: animateIn ? 0 : 20)
                }

                // Error message
                if let error = errorMessage, !showPasswordPrompt {
                    Text(error)
                        .font(.clashDisplay(.regular, size: 14))
                        .foregroundColor(.red.opacity(0.9))
                        .padding(.top, 20)
                        .transition(.opacity)
                }

                Spacer()

                // Footer
                footerSection
                    .opacity(animateIn ? 1 : 0)
            }
            .padding(.horizontal, 60)

            // Password prompt overlay
            if showPasswordPrompt, let user = selectedUser {
                passwordPromptOverlay(for: user)
                    .transition(.opacity.combined(with: .scale(scale: 0.95)))
            }
        }
        .onAppear {
            loadUsers()
            withAnimation(.easeOut(duration: 0.6).delay(0.1)) {
                animateIn = true
            }
        }
    }

    // MARK: - Background

    private var backgroundGradient: some View {
        ZStack {
            (ThemeManager.shared.currentSkin == .obsidian ? Color.appBackground : .black).ignoresSafeArea()

            LinearGradient(
                colors: [
                    Color.appAccent.opacity(0.1),
                    Color.clear,
                    Color.purple.opacity(0.05),
                ],
                startPoint: .topLeading,
                endPoint: .bottomTrailing
            )
            .ignoresSafeArea()

            RadialGradient(
                colors: [Color.clear, Color.black.opacity(ThemeManager.shared.currentSkin == .obsidian && ThemeManager.shared.obsidianScheme == .light ? 0.06 : 0.3)],
                center: .center,
                startRadius: 200,
                endRadius: 600
            )
            .ignoresSafeArea()
        }
    }

    // MARK: - Logo Section

    private var logoSection: some View {
        HStack(spacing: 12) {
            SakuraLogo(size: 40)

            Text("CRUNCHYFLIX")
                .font(.clashDisplay(.bold, size: 28))
                .foregroundStyle(
                    LinearGradient(
                        colors: [.appAccent, .appAccent.opacity(0.8)],
                        startPoint: .leading,
                        endPoint: .trailing
                    )
                )
                .tracking(3)
        }
    }

    // MARK: - Manual Login Form

    private var manualLoginForm: some View {
        VStack(spacing: 24) {
            ZStack {
                Circle()
                    .fill(
                        LinearGradient(
                            colors: [Color(hex: "667eea"), Color(hex: "764ba2")],
                            startPoint: .topLeading,
                            endPoint: .bottomTrailing
                        )
                    )
                    .frame(width: 100, height: 100)

                Image(systemName: "person.fill")
                    .font(.system(size: 40))
                    .foregroundColor(.white)
            }
            .shadow(color: Color(hex: "667eea").opacity(0.4), radius: 20, x: 0, y: 10)

            Text("Entrez vos identifiants Jellyfin")
                .font(.clashDisplay(.regular, size: 16))
                .foregroundColor(.textSecondary)

            VStack(alignment: .leading, spacing: 8) {
                Text("Nom d'utilisateur")
                    .font(.clashDisplay(.medium, size: 13))
                    .foregroundColor(.textSecondary)

                TextField("", text: $username)
                    .textFieldStyle(.plain)
                    .font(.clashDisplay(.regular, size: 16))
                    .padding()
                    .frame(width: 350)
                    .background(Color.white.opacity(0.08))
                    .cornerRadius(10)
                    .overlay(
                        RoundedRectangle(cornerRadius: 10)
                            .stroke(Color.white.opacity(0.15), lineWidth: 1)
                    )
            }

            VStack(alignment: .leading, spacing: 8) {
                Text("Mot de passe")
                    .font(.clashDisplay(.medium, size: 13))
                    .foregroundColor(.textSecondary)

                SecureField("", text: $password)
                    .textFieldStyle(.plain)
                    .font(.clashDisplay(.regular, size: 16))
                    .padding()
                    .frame(width: 350)
                    .background(Color.white.opacity(0.08))
                    .cornerRadius(10)
                    .overlay(
                        RoundedRectangle(cornerRadius: 10)
                            .stroke(Color.white.opacity(0.15), lineWidth: 1)
                    )
                    .onSubmit {
                        Task { await authenticateManually() }
                    }
            }

            // Remember session toggle
            Toggle(isOn: $rememberSession) {
                Text("Rester connecté sur ce Mac")
                    .font(.clashDisplay(.regular, size: 14))
                    .foregroundColor(.textSecondary)
            }
            .toggleStyle(.checkbox)
            .frame(width: 350, alignment: .leading)

            Button(action: {
                Task { await authenticateManually() }
            }) {
                HStack(spacing: 10) {
                    if isAuthenticating {
                        ProgressView()
                            .scaleEffect(0.8)
                            .tint(.cinemaBlack)
                    }
                    Text(isAuthenticating ? "Connexion..." : "Se connecter")
                }
                .font(.clashDisplay(.semibold, size: 16))
                // Blanc sur l'accent rose poudré : 1,71:1 (UI-02)
                .foregroundColor(.cinemaBlack)
                .frame(width: 350)
                .padding(.vertical, 14)
                .background(
                    LinearGradient(
                        colors: [.appAccent, .appAccent.opacity(0.8)],
                        startPoint: .leading,
                        endPoint: .trailing
                    )
                )
                .cornerRadius(10)
            }
            .buttonStyle(.plain)
            .disabled(isAuthenticating || username.isEmpty)
            .opacity(username.isEmpty ? 0.5 : 1)
            .padding(.top, 8)

            if !users.isEmpty {
                Button(action: {
                    withAnimation(.easeOut(duration: 0.3)) {
                        showManualLogin = false
                        errorMessage = nil
                    }
                }) {
                    Text("← Retour aux profils")
                        .font(.clashDisplay(.regular, size: 14))
                        .foregroundColor(.textSecondary)
                }
                .buttonStyle(.plain)
                .padding(.top, 8)
            }
        }
        .padding(40)
    }

    // MARK: - Profiles Grid

    @ViewBuilder
    private var profilesGrid: some View {
        if isLoading {
            VStack(spacing: 16) {
                ProgressView()
                    .scaleEffect(1.5)
                    .tint(.appAccent)

                Text("Chargement des profils...")
                    .font(.clashDisplay(.regular, size: 14))
                    .foregroundColor(.textSecondary)
            }
            .padding(60)
        } else if users.isEmpty {
            VStack(spacing: 20) {
                Image(systemName: "person.crop.circle.badge.questionmark")
                    .font(.system(size: 56))
                    .foregroundStyle(
                        LinearGradient(
                            colors: [.appAccent, .appAccent.opacity(0.6)],
                            startPoint: .top,
                            endPoint: .bottom
                        )
                    )

                Text("Profils publics non disponibles")
                    .font(.clashDisplay(.medium, size: 18))
                    .foregroundColor(.white)

                Text(
                    "Le serveur n'expose pas les profils publiquement.\nConnectez-vous avec vos identifiants."
                )
                .font(.clashDisplay(.regular, size: 14))
                .foregroundColor(.textSecondary)
                .multilineTextAlignment(.center)

                Button(action: {
                    withAnimation(.easeOut(duration: 0.3)) {
                        showManualLogin = true
                    }
                }) {
                    HStack(spacing: 8) {
                        Image(systemName: "person.badge.key")
                        Text("Connexion manuelle")
                    }
                    .font(.clashDisplay(.semibold, size: 15))
                    .foregroundColor(.white)
                    .padding(.horizontal, 28)
                    .padding(.vertical, 14)
                    .background(
                        LinearGradient(
                            colors: [.appAccent, .appAccent.opacity(0.8)],
                            startPoint: .leading,
                            endPoint: .trailing
                        )
                    )
                    .cornerRadius(10)
                }
                .buttonStyle(.plain)
                .padding(.top, 8)
            }
            .padding(60)
        } else {
            VStack(spacing: 30) {
                // Horizontal layout for profiles
                HStack(spacing: 50) {
                    ForEach(Array(users.enumerated()), id: \.element.id) { index, user in
                        ProfileCard(
                            user: user,
                            isHovered: hoveredUserId == user.id,
                            hasSavedPassword: hasSavedSession(for: user),
                            onSelect: { selectUser(user) },
                            onChangeImage: { changeProfileImage(for: user) }
                        )
                        .onHover { hovering in
                            withAnimation(.easeInOut(duration: 0.2)) {
                                hoveredUserId = hovering ? user.id : nil
                            }
                        }
                        .transition(
                            .asymmetric(
                                insertion: .opacity.combined(with: .scale(scale: 0.8)).animation(
                                    .easeOut(duration: 0.3).delay(Double(index) * 0.05)),
                                removal: .opacity
                            ))
                    }
                }

                Button(action: {
                    withAnimation(.easeOut(duration: 0.3)) {
                        showManualLogin = true
                    }
                }) {
                    HStack(spacing: 6) {
                        Image(systemName: "keyboard")
                            .font(.system(size: 12))
                        Text("Autre compte")
                    }
                    .font(.clashDisplay(.regular, size: 13))
                    .foregroundColor(.textSecondary.opacity(0.7))
                }
                .buttonStyle(.plain)
            }
        }
    }

    // MARK: - Footer Section

    private var footerSection: some View {
        HStack(spacing: 20) {
            Button(action: { loadUsers() }) {
                HStack(spacing: 8) {
                    Image(systemName: "arrow.clockwise")
                    Text("Actualiser")
                }
                .font(.clashDisplay(.regular, size: 14))
                .foregroundColor(.textSecondary)
                .padding(.horizontal, 16)
                .padding(.vertical, 10)
                .background(Color.white.opacity(0.05))
                .cornerRadius(8)
                .overlay(
                    RoundedRectangle(cornerRadius: 8)
                        .stroke(Color.white.opacity(0.1), lineWidth: 1)
                )
            }
            .buttonStyle(.plain)

            if let serverURL = UserDefaults.standard.string(
                forKey: StorageKeys.UserDefaults.serverURL)
            {
                Text(URL(string: serverURL)?.host ?? serverURL)
                    .font(.clashDisplay(.regular, size: 12))
                    .foregroundColor(.textSecondary.opacity(0.5))
            }

            Spacer()

            Button(action: { coordinator.disconnectFromServer() }) {
                HStack(spacing: 8) {
                    Image(systemName: "server.rack")
                    Text("Changer de serveur")
                }
                .font(.clashDisplay(.regular, size: 14))
                .foregroundColor(.textSecondary)
                .padding(.horizontal, 16)
                .padding(.vertical, 10)
                .background(Color.white.opacity(0.05))
                .cornerRadius(8)
                .overlay(
                    RoundedRectangle(cornerRadius: 8)
                        .stroke(Color.white.opacity(0.1), lineWidth: 1)
                )
            }
            .buttonStyle(.plain)
        }
        .padding(.horizontal, 20)
        .padding(.bottom, 40)
    }

    // MARK: - Password Prompt

    @ViewBuilder
    private func passwordPromptOverlay(for user: UserProfile) -> some View {
        ZStack {
            Color.black.opacity(0.85)
                .ignoresSafeArea()
                .onTapGesture {
                    withAnimation(.easeOut(duration: 0.2)) {
                        showPasswordPrompt = false
                        password = ""
                        errorMessage = nil
                    }
                }

            VStack(spacing: 28) {
                // Avatar with edit button
                ZStack(alignment: .bottomTrailing) {
                    ProfileAvatarView(user: user, size: 100)
                        .clipShape(RoundedRectangle(cornerRadius: 16))

                    // Edit image button
                    Button(action: { changeProfileImage(for: user) }) {
                        Image(systemName: "camera.fill")
                            .font(.system(size: 12))
                            .foregroundColor(.white)
                            .padding(8)
                            .background(Color.appAccent)
                            .clipShape(Circle())
                    }
                    .buttonStyle(.plain)
                    .offset(x: 4, y: 4)
                }

                Text(user.name)
                    .font(.clashDisplay(.semibold, size: 24))
                    .foregroundColor(ThemeManager.shared.currentSkin == .obsidian ? .textPrimary : .white)

                VStack(spacing: 12) {
                    SecureField("Mot de passe", text: $password)
                        .textFieldStyle(.plain)
                        .font(.clashDisplay(.regular, size: 16))
                        .padding()
                        .frame(width: 320)
                        .background(Color.white.opacity(0.08))
                        .cornerRadius(10)
                        .overlay(
                            RoundedRectangle(cornerRadius: 10)
                                .stroke(Color.white.opacity(0.1), lineWidth: 1)
                        )
                        .onSubmit {
                            Task { await authenticateUser(user) }
                        }

                    // Remember session toggle
                    Toggle(isOn: $rememberSession) {
                        Text("Rester connecté sur ce Mac")
                            .font(.clashDisplay(.regular, size: 13))
                            .foregroundColor(.textSecondary)
                    }
                    .toggleStyle(.checkbox)
                    .frame(width: 320, alignment: .leading)

                    if let error = errorMessage {
                        Text(error)
                            .font(.clashDisplay(.regular, size: 13))
                            .foregroundColor(.red.opacity(0.9))
                            .transition(.opacity)
                    }
                }

                HStack(spacing: 16) {
                    Button("Annuler") {
                        withAnimation(.easeOut(duration: 0.2)) {
                            showPasswordPrompt = false
                            password = ""
                            errorMessage = nil
                        }
                    }
                    .buttonStyle(.plain)
                    .font(.clashDisplay(.medium, size: 15))
                    .foregroundColor(.textSecondary)
                    .padding(.horizontal, 24)
                    .padding(.vertical, 12)
                    .background(Color.white.opacity(0.05))
                    .cornerRadius(8)

                    Button(action: {
                        Task { await authenticateUser(user) }
                    }) {
                        HStack(spacing: 8) {
                            if isAuthenticating {
                                ProgressView()
                                    .scaleEffect(0.8)
                                    .tint(.cinemaBlack)
                            }
                            Text(isAuthenticating ? "Connexion..." : "Se connecter")
                        }
                        .font(.clashDisplay(.semibold, size: 15))
                        // Blanc sur l'accent rose poudré : 1,71:1 (UI-02)
                        .foregroundColor(.cinemaBlack)
                        .padding(.horizontal, 28)
                        .padding(.vertical, 12)
                        .background(
                            LinearGradient(
                                colors: [.appAccent, .appAccent.opacity(0.8)],
                                startPoint: .leading,
                                endPoint: .trailing
                            )
                        )
                        .cornerRadius(8)
                    }
                    .buttonStyle(.plain)
                    .disabled(isAuthenticating || password.isEmpty)
                    .opacity(password.isEmpty ? 0.5 : 1)
                }
            }
            .padding(48)
            .background {
                let shape = RoundedRectangle(cornerRadius: 20)
                if ThemeManager.shared.currentSkin == .obsidian {
                    ObsidianGlassBackground().clipShape(shape)
                        .overlay(shape.strokeBorder(Color.skinDivider, lineWidth: 1))
                } else {
                    shape.fill(Color(white: 0.1))
                        .overlay(shape.stroke(Color.white.opacity(0.1), lineWidth: 1))
                }
            }
            .shadow(color: .black.opacity(0.5), radius: 30, x: 0, y: 10)
        }
    }

    // MARK: - Actions

    private func loadUsers() {
        isLoading = true
        errorMessage = nil

        Task {
            do {
                let fetchedUsers = try await JellyfinAPI.shared.getPublicUsers()
                await MainActor.run {
                    users = fetchedUsers
                    isLoading = false

                    if users.isEmpty {
                        withAnimation(.easeOut(duration: 0.3).delay(0.2)) {
                            showManualLogin = true
                        }
                    }
                }
            } catch {
                await MainActor.run {
                    users = []
                    isLoading = false
                    withAnimation(.easeOut(duration: 0.3).delay(0.2)) {
                        showManualLogin = true
                    }
                }
            }
        }
    }

    private func selectUser(_ user: UserProfile) {
        selectedUser = user

        // Session mémorisée : on rejoue le jeton, jamais un mot de passe
        if let savedToken = savedSessionToken(for: user) {
            Task { await restoreSession(token: savedToken, for: user) }
        } else if user.hasPassword {
            withAnimation(.easeOut(duration: 0.25)) {
                showPasswordPrompt = true
                password = ""
                errorMessage = nil
            }
        } else {
            Task { await authenticateUser(user) }
        }
    }

    /// Rejoue un jeton mémorisé. En cas d'échec réseau on garde le jeton ;
    /// on ne l'efface que si le serveur l'a réellement révoqué (UX-03).
    private func restoreSession(token: String, for user: UserProfile) async {
        guard !isAuthenticating else { return }

        await MainActor.run {
            isAuthenticating = true
            errorMessage = nil
        }

        do {
            guard let serverURL = currentServerURL() else {
                throw JellyfinAPIError.invalidServerURL
            }

            _ = try await JellyfinAPI.shared.restoreSession(token: token, serverURL: serverURL)

            await MainActor.run {
                withAnimation(.easeOut(duration: 0.3)) {
                    showPasswordPrompt = false
                    isAuthenticating = false
                    coordinator.showProfileSelection = false
                    coordinator.isAuthenticated = true
                }
            }
        } catch JellyfinAPIError.invalidCredentials {
            // Jeton révoqué côté serveur : on l'oublie et on redemande le mot de passe
            clearSavedSession(for: user)
            await MainActor.run {
                isAuthenticating = false
                password = ""
                if user.hasPassword {
                    withAnimation(.easeOut(duration: 0.25)) { showPasswordPrompt = true }
                } else {
                    Task { await authenticateUser(user) }
                }
            }
        } catch {
            await MainActor.run {
                errorMessage = message(for: error)
                isAuthenticating = false
            }
        }
    }

    private func authenticateUser(_ user: UserProfile) async {
        guard !isAuthenticating else { return }

        await MainActor.run {
            isAuthenticating = true
            errorMessage = nil
        }

        do {
            guard let serverURL = currentServerURL() else {
                throw JellyfinAPIError.invalidServerURL
            }

            let response = try await JellyfinAPI.shared.authenticate(
                serverURL: serverURL,
                username: user.name,
                password: password
            )

            // On mémorise le jeton renvoyé par le serveur, pas le mot de passe (SEC-02)
            if rememberSession {
                saveSessionToken(response.accessToken, forUserId: response.user.id)
            }

            await MainActor.run {
                password = ""
                withAnimation(.easeOut(duration: 0.3)) {
                    showPasswordPrompt = false
                    isAuthenticating = false
                    coordinator.showProfileSelection = false
                    coordinator.isAuthenticated = true
                }
            }
        } catch JellyfinAPIError.invalidCredentials {
            await MainActor.run {
                errorMessage = "Mot de passe incorrect"
                isAuthenticating = false
                clearSavedSession(for: user)
            }
        } catch {
            // Serveur injoignable : ce n'est pas la faute de l'utilisateur,
            // et il n'y a aucune raison d'effacer sa session mémorisée (UX-03)
            await MainActor.run {
                errorMessage = message(for: error)
                isAuthenticating = false
            }
        }
    }

    private func authenticateManually() async {
        guard !isAuthenticating, !username.isEmpty else { return }

        await MainActor.run {
            isAuthenticating = true
            errorMessage = nil
        }

        do {
            guard
                let serverURL = UserDefaults.standard.string(
                    forKey: StorageKeys.UserDefaults.serverURL)
            else {
                throw JellyfinAPIError.invalidServerURL
            }

            let response = try await JellyfinAPI.shared.authenticate(
                serverURL: serverURL,
                username: username,
                password: password
            )

            // Clé unique : l'identifiant renvoyé par le serveur, celui-là même que
            // relira `selectUser` — les deux chemins ne divergent plus (SEC-02)
            if rememberSession {
                saveSessionToken(response.accessToken, forUserId: response.user.id)
            }

            await MainActor.run {
                password = ""
                withAnimation(.easeOut(duration: 0.3)) {
                    isAuthenticating = false
                    coordinator.showProfileSelection = false
                    coordinator.isAuthenticated = true
                }
            }
        } catch JellyfinAPIError.invalidCredentials {
            await MainActor.run {
                errorMessage = "Identifiants incorrects"
                isAuthenticating = false
            }
        } catch {
            await MainActor.run {
                errorMessage = message(for: error)
                isAuthenticating = false
            }
        }
    }

    // MARK: - Profile Image

    private func changeProfileImage(for user: UserProfile) {
        let panel = NSOpenPanel()
        panel.allowedContentTypes = [.png, .jpeg]
        panel.allowsMultipleSelection = false
        panel.canChooseDirectories = false
        panel.message = "Choisir une image de profil"
        panel.prompt = "Sélectionner"

        if panel.runModal() == .OK, let url = panel.url {
            Task {
                await uploadProfileImage(url: url, for: user)
            }
        }
    }

    private func uploadProfileImage(url: URL, for user: UserProfile) async {
        await MainActor.run {
            isUploadingImage = true
        }

        do {
            // Load and resize image
            guard let image = NSImage(contentsOf: url) else {
                throw JellyfinAPIError.unknown("Could not load image")
            }

            // Resize to 400x400 for profile
            let resized = resizeImage(image, to: NSSize(width: 400, height: 400))

            guard let tiffData = resized.tiffRepresentation,
                let bitmap = NSBitmapImageRep(data: tiffData),
                let pngData = bitmap.representation(using: .png, properties: [:])
            else {
                throw JellyfinAPIError.unknown("Could not convert image")
            }

            // Upload to Jellyfin
            try await JellyfinAPI.shared.uploadProfileImage(userId: user.id, imageData: pngData)

            // Reload users to show new image
            await MainActor.run {
                isUploadingImage = false
                loadUsers()
            }
        } catch {
            await MainActor.run {
                isUploadingImage = false
                errorMessage = "Erreur lors de l'upload de l'image"
            }
        }
    }

    private func resizeImage(_ image: NSImage, to size: NSSize) -> NSImage {
        let newImage = NSImage(size: size)
        newImage.lockFocus()

        NSGraphicsContext.current?.imageInterpolation = .high
        image.draw(
            in: NSRect(origin: .zero, size: size),
            from: NSRect(origin: .zero, size: image.size),
            operation: .copy,
            fraction: 1.0)

        newImage.unlockFocus()
        return newImage
    }

    // MARK: - Session Storage

    /// Le seul secret persisté : le jeton Jellyfin, dans le vrai Keychain,
    /// indexé par l'identifiant serveur de l'utilisateur (SEC-01, SEC-02).
    private func saveSessionToken(_ token: String, forUserId userId: String) {
        KeychainManager.shared.save(
            key: StorageKeys.Keychain.profileToken(userId: userId), value: token)
    }

    private func savedSessionToken(for user: UserProfile) -> String? {
        KeychainManager.shared.get(key: StorageKeys.Keychain.profileToken(userId: user.id))
    }

    private func hasSavedSession(for user: UserProfile) -> Bool {
        savedSessionToken(for: user) != nil
    }

    private func clearSavedSession(for user: UserProfile) {
        KeychainManager.shared.delete(key: StorageKeys.Keychain.profileToken(userId: user.id))
    }

    // MARK: - Helpers

    private func currentServerURL() -> String? {
        ConfigManager.shared.serverURL
            ?? UserDefaults.standard.string(forKey: StorageKeys.UserDefaults.serverURL)
    }

    /// Message d'erreur fidèle à la cause réelle, au lieu d'accuser l'utilisateur (UX-03).
    private func message(for error: Error) -> String {
        switch error {
        case JellyfinAPIError.invalidCredentials:
            return "Identifiants incorrects"
        case JellyfinAPIError.serverUnreachable, JellyfinAPIError.networkError:
            return "Serveur injoignable — vérifie ta connexion, puis réessaie"
        case JellyfinAPIError.invalidServerURL:
            return "Adresse de serveur invalide"
        case JellyfinAPIError.serverError(let code):
            return "Le serveur a répondu une erreur (\(code))"
        case JellyfinAPIError.decodingError:
            return "Réponse du serveur illisible"
        default:
            return "Connexion impossible — réessaie dans un instant"
        }
    }
}

// MARK: - Profile Card

struct ProfileCard: View {
    let user: UserProfile
    let isHovered: Bool
    let hasSavedPassword: Bool
    let onSelect: () -> Void
    let onChangeImage: () -> Void

    var body: some View {
        VStack(spacing: 14) {
            ZStack(alignment: .bottomTrailing) {
                ProfileAvatarView(user: user, size: 140)
                    .clipShape(RoundedRectangle(cornerRadius: 16))
                    .overlay(
                        RoundedRectangle(cornerRadius: 16)
                            .stroke(
                                isHovered ? Color.white : Color.white.opacity(0.1),
                                lineWidth: isHovered ? 3 : 1
                            )
                    )
                    .scaleEffect(isHovered ? 1.08 : 1.0)
                    .shadow(
                        color: isHovered ? Color.appAccent.opacity(0.3) : Color.black.opacity(0.4),
                        radius: isHovered ? 20 : 10,
                        x: 0,
                        y: isHovered ? 8 : 4
                    )

                // Edit button visible on hover
                if isHovered {
                    Button(action: onChangeImage) {
                        Image(systemName: "camera.fill")
                            .font(.system(size: 10))
                            .foregroundColor(.white)
                            .padding(6)
                            .background(Color.appAccent.opacity(0.9))
                            .clipShape(Circle())
                    }
                    .buttonStyle(.plain)
                    .offset(x: 4, y: 4)
                    .transition(.scale.combined(with: .opacity))
                }
            }

            VStack(spacing: 4) {
                Text(user.name)
                    .font(.clashDisplay(.medium, size: 16))
                    .foregroundColor(isHovered ? .white : .textSecondary)
                    .lineLimit(1)

                // Status indicators
                HStack(spacing: 8) {
                    if user.hasPassword {
                        HStack(spacing: 4) {
                            Image(systemName: "lock.fill")
                                .font(.system(size: 10))
                            Text("Protégé")
                                .font(.clashDisplay(.regular, size: 11))
                        }
                        .foregroundColor(.textSecondary.opacity(0.6))
                    }

                    if hasSavedPassword {
                        HStack(spacing: 4) {
                            Image(systemName: "checkmark.circle.fill")
                                .font(.system(size: 10))
                            Text("Auto")
                                .font(.clashDisplay(.regular, size: 11))
                        }
                        .foregroundColor(.green.opacity(0.7))
                    }
                }
            }
        }
        .frame(width: 160)
        .contentShape(Rectangle())
        .onTapGesture { onSelect() }
        .animation(.easeOut(duration: 0.2), value: isHovered)
    }
}

// MARK: - Profile Avatar View

struct ProfileAvatarView: View {
    let user: UserProfile
    let size: CGFloat

    private var imageURL: URL? {
        guard
            let serverURL = UserDefaults.standard.string(
                forKey: StorageKeys.UserDefaults.serverURL),
            !serverURL.isEmpty
        else { return nil }
        return URL(
            string:
                "\(serverURL)/Users/\(user.id)/Images/Primary?maxWidth=\(Int(size * 2))&quality=90")
    }

    var body: some View {
        KFImage(imageURL)
            .placeholder {
                LinearGradient(
                    colors: gradientColors(for: user.name),
                    startPoint: .topLeading,
                    endPoint: .bottomTrailing
                )
                .frame(width: size, height: size)
                .overlay(
                    Text(user.initials)
                        .font(.clashDisplay(.bold, size: size * 0.35))
                        .foregroundColor(.white)
                )
            }
            .fade(duration: 0.25)
            .cacheOriginalImage()
            .resizable()
            .aspectRatio(contentMode: .fill)
            .frame(width: size, height: size)
            .clipped()
    }

    private func gradientColors(for name: String) -> [Color] {
        let gradients: [[Color]] = [
            [Color(hex: "667eea"), Color(hex: "764ba2")],
            [Color(hex: "f093fb"), Color(hex: "f5576c")],
            [Color(hex: "4facfe"), Color(hex: "00f2fe")],
            [Color(hex: "43e97b"), Color(hex: "38f9d7")],
            [Color(hex: "fa709a"), Color(hex: "fee140")],
            [Color(hex: "ee0979"), Color(hex: "ff6a00")],
            [Color(hex: "7f7fd5"), Color(hex: "86a8e7")],
            [Color(hex: "11998e"), Color(hex: "38ef7d")],
        ]

        // `hashValue` est salé aléatoirement à chaque démarrage de processus
        // depuis Swift 4.2 : le dégradé d'un profil changeait à chaque lancement,
        // et l'utilisateur perdait son repère visuel (BUG-09).
        return gradients[name.stableHash % gradients.count]
    }
}

// MARK: - Preview

#Preview {
    ProfileSelectionView()
        .environment(AppCoordinator())
}
