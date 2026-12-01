//
//  AppCoordinator.swift
//  Crunchyflix
//
//  Main App Coordinator - Manages authentication state and root navigation
//

import Observation
import SwiftUI

// MARK: - App Coordinator

@MainActor
@Observable
final class AppCoordinator {

    // MARK: - State Properties

    /// Whether the user is authenticated
    var isAuthenticated: Bool = false

    /// Currently selected tab in main flow
    var selectedTab: AppTab = .home

    /// Loading state during auth check
    var isLoading: Bool = true

    /// Current error message
    var errorMessage: String?

    /// Current user info
    var currentUser: UserSessionDto?

    /// Whether search view is shown
    var showSearch: Bool = false

    /// Whether to show profile selection (Netflix-style)
    var showProfileSelection: Bool = false

    /// Whether server is connected but user not selected yet
    var needsProfileSelection: Bool = false

    // MARK: - Stored Properties

    /// Server URL (from ConfigManager with fallback)
    var serverURL: String {
        ConfigManager.shared.serverURL ?? Session.serverURL
    }

    /// User ID (from ConfigManager with fallback)
    var userId: String {
        ConfigManager.shared.userId ?? Session.userId
    }

    // MARK: - Init

    init() {
        checkAuthenticationStatus()
    }

    // MARK: - Authentication Methods

    /// Check if user has valid stored credentials
    func checkAuthenticationStatus() {
        Task {
            isLoading = true

            #if DEBUG
                KeychainManager.shared.selfTest()
            #endif

            Logger.info(
                "Démarrage — serveur: \(serverURL.isEmpty ? "aucun" : serverURL), "
                    + "jeton en Keychain: \(Session.hasStoredSession ? "oui" : "non"), "
                    + "userId: \(Session.userId.isEmpty ? "aucun" : "présent")")

            // Check if we have stored token
            if let token = KeychainManager.shared.get(key: StorageKeys.Keychain.accessToken),
                !token.isEmpty,
                !serverURL.isEmpty
            {
                // Token exists, try to validate by fetching user views
                do {
                    let _ = try await JellyfinAPI.shared.getUserViews(userId: userId)
                    isAuthenticated = true
                    showProfileSelection = false
                    Logger.success("Session restored")
                } catch JellyfinAPIError.invalidCredentials {
                    // Jeton réellement révoqué : on efface et on repart de la sélection
                    Logger.error("Session révoquée par le serveur")
                    clearUserCredentials()
                    showProfileSelection = true
                } catch {
                    // Coupure réseau, serveur éteint, DNS injoignable : la session reste
                    // valide, on entre en mode hors ligne plutôt que de tout effacer (SEC-14)
                    Logger.error("Serveur injoignable au démarrage: \(error)")
                    isAuthenticated = true
                    showProfileSelection = false
                }
            } else if !serverURL.isEmpty {
                // Serveur connu mais pas de jeton : la sélection de profil charge les
                // utilisateurs publics du serveur, elle est toujours utile (BUG-04)
                showProfileSelection = true
            }

            isLoading = false
        }
    }

    /// Login with Jellyfin credentials
    func login(serverURL: String, username: String, password: String) async throws {
        errorMessage = nil

        do {
            let response = try await JellyfinAPI.shared.authenticate(
                serverURL: serverURL,
                username: username,
                password: password
            )

            // `authenticate` a déjà persisté jeton, userId et username ;
            // on ne conserve ici que le miroir UserDefaults du nom d'utilisateur.
            UserDefaults.standard.set(username, forKey: StorageKeys.UserDefaults.username)

            currentUser = response.user
            needsProfileSelection = false

            withAnimation(.easeInOut(duration: 0.4)) {
                isAuthenticated = true
            }

            Logger.success("Logged in as: \(response.user.name)")

        } catch let error as JellyfinAPIError {
            errorMessage = error.localizedDescription
            throw error
        } catch {
            errorMessage = error.localizedDescription
            throw error
        }
    }

    /// Validate server URL and check for profile selection
    func validateServer(url: String) async throws -> ServerInfo {
        let info = try await JellyfinAPI.shared.getPublicInfo(serverURL: url)
        return info
    }

    /// Valide un serveur et l'enregistre. Unique chemin d'écriture de l'URL —
    /// `AuthFlowView` réimplémentait le sien et n'écrivait que dans UserDefaults (BUG-11).
    @discardableResult
    func connectToServer(url: String) async throws -> ServerInfo {
        let normalizedURL = normalizeServerURL(url)
        let info = try await JellyfinAPI.shared.getPublicInfo(serverURL: normalizedURL)

        if JellyfinAPI.shared.currentServerURL != normalizedURL {
            JellyfinAPI.shared.clearLocalSession()
        }
        ConfigManager.shared.serverURL = normalizedURL
        UserDefaults.standard.set(normalizedURL, forKey: StorageKeys.UserDefaults.serverURL)

        needsProfileSelection = true
        return info
    }

    /// Normalize server URL — délègue à l'unique implémentation du projet (SEC-06)
    nonisolated func normalizeServerURL(_ url: String) -> String {
        JellyfinAPI.normalizeServerURL(url)
    }

    /// Handle logout - keeps server connection, just logs out user
    /// Révoque d'abord la session côté serveur (SEC-04), puis efface tout localement.
    func logout() {
        withAnimation(.easeInOut(duration: 0.4)) {
            isAuthenticated = false
            selectedTab = .home
            currentUser = nil
            // Show profile selection if server has multiple users
            showProfileSelection = true
        }

        Task { await JellyfinAPI.shared.logout() }
    }

    /// Disconnect from server completely - used when changing servers
    func disconnectFromServer() {
        withAnimation(.easeInOut(duration: 0.4)) {
            isAuthenticated = false
            showProfileSelection = false
            needsProfileSelection = false
            selectedTab = .home
            currentUser = nil
        }

        Task {
            await JellyfinAPI.shared.logout()
            clearServerConnection()
        }
    }

    // MARK: - Private

    /// Clear user credentials only (token, userId, jetons de profil)
    private func clearUserCredentials() {
        JellyfinAPI.shared.clearLocalSession()
    }

    /// Clear server connection (URL)
    private func clearServerConnection() {
        ConfigManager.shared.serverURL = nil
        UserDefaults.standard.removeObject(forKey: StorageKeys.UserDefaults.serverURL)
    }
}

// MARK: - App Tab Enum

enum AppTab: String, CaseIterable, Identifiable {
    case home = "Accueil"
    case movies = "Films"
    case series = "Séries"
    case anime = "Anime"
    case favorites = "Favoris"
    case settings = "Réglages"

    var id: String { rawValue }

    var icon: String {
        switch self {
        case .home: return "house.fill"
        case .movies: return "film.fill"
        case .series: return "tv.fill"
        case .anime: return "sparkles.tv.fill"
        case .favorites: return "heart.fill"
        case .settings: return "gearshape.fill"
        }
    }

    var iconOutline: String {
        switch self {
        case .home: return "house"
        case .movies: return "film"
        case .series: return "tv"
        case .anime: return "sparkles.tv"
        case .favorites: return "heart"
        case .settings: return "gearshape"
        }
    }

    /// Bibliothèque correspondante, pour les onglets qui en affichent une.
    var libraryType: LibraryType? {
        switch self {
        case .movies: return .movies
        case .series: return .series
        case .anime: return .anime
        default: return nil
        }
    }
}
