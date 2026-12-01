//
//  JellyfinAPI.swift
//  Crunchyflix
//
//  Client API pour la communication avec le serveur Jellyfin
//

import Foundation

// MARK: - API Errors
enum JellyfinAPIError: Error, LocalizedError {
    case invalidCredentials
    case serverUnreachable
    case invalidServerURL
    case networkError(String)
    case serverError(Int)
    case decodingError
    case unknown(String)

    // Ces messages remontent jusqu'à l'écran : ils passent par le catalogue de
    // localisation, comme les littéraux `Text` des vues (UI-10).
    var errorDescription: String? {
        switch self {
        case .invalidCredentials:
            return String(localized: "Identifiants invalides")
        case .serverUnreachable:
            return String(localized: "Serveur inaccessible")
        case .invalidServerURL:
            return String(localized: "URL du serveur invalide")
        case .networkError(let msg):
            return String(localized: "Erreur réseau : \(msg)")
        case .serverError(let code):
            return String(localized: "Erreur serveur : \(code)")
        case .decodingError:
            return String(localized: "Erreur de décodage")
        case .unknown(let msg):
            return msg
        }
    }
}

private final class JellyfinRedirectPolicy: NSObject, URLSessionTaskDelegate {
    func urlSession(
        _ session: URLSession, task: URLSessionTask,
        willPerformHTTPRedirection response: HTTPURLResponse,
        newRequest request: URLRequest,
        completionHandler: @escaping (URLRequest?) -> Void
    ) {
        guard let source = response.url, let destination = request.url,
            source.scheme == destination.scheme, source.host == destination.host,
            Self.effectivePort(source) == Self.effectivePort(destination),
            destination.user == nil, destination.password == nil
        else {
            completionHandler(nil)
            return
        }
        completionHandler(request)
    }

    private static func effectivePort(_ url: URL) -> Int {
        url.port ?? (url.scheme == "https" ? 443 : 80)
    }
}

// MARK: - Jellyfin API Client
/// API Client - Actor isolé pour networking thread-safe
actor JellyfinAPI {

    static let shared = JellyfinAPI()

    /// Server URL - computed from stable config
    private var serverURL: String {
        currentServerURL
    }

    /// Synchronous accessor for image URLs that need it (reads from stable ConfigManager)
    nonisolated var currentServerURL: String {
        guard let storedURL = ConfigManager.shared.serverURL
            ?? Foundation.UserDefaults.standard.string(forKey: StorageKeys.UserDefaults.serverURL)
        else { return "" }
        return (try? Self.validatedServerURL(storedURL)) ?? ""
    }

    /// Jeton d'accès — Keychain uniquement. Il n'est plus miroité en clair.
    nonisolated private var accessToken: String? {
        KeychainManager.shared.get(key: StorageKeys.Keychain.accessToken)
    }

    nonisolated private var userId: String? {
        ConfigManager.shared.userId ?? Foundation.UserDefaults.standard.string(forKey: StorageKeys.UserDefaults.userId)
    }

    /// Nonisolated accessor for shared URLSession
    nonisolated var shared: JellyfinAPI {
        JellyfinAPI.shared
    }

    // MARK: - Constantes API pour les champs d'images
    /// Champs à demander pour avoir toutes les infos d'images (y compris parentes)
    /// RecursiveItemCount permet d'obtenir UnplayedItemCount pour les séries
    private static let imageFields =
        "PrimaryImageAspectRatio,ProductionYear,PremiereDate,Overview,SeriesName,BackdropImageTags,ParentBackdropImageTags,SeriesPrimaryImageTag,ParentThumbImageTag,ParentThumbItemId,ParentLogoImageTag,ParentLogoItemId,SeriesId,RecursiveItemCount"

    /// Types d'images à activer
    private static let imageTypes = "Primary,Backdrop,Logo,Thumb,Art,Banner"

    // UUID Persistant stocké dans ConfigManager (fallbox sur UserDefaults)
    nonisolated private var deviceId: String {
        if let id = ConfigManager.shared.deviceId {
            return id
        }
        let key = StorageKeys.UserDefaults.deviceUUID
        if let uuid = Foundation.UserDefaults.standard.string(forKey: key) {
            ConfigManager.shared.deviceId = uuid
            return uuid
        }
        let newUUID = UUID().uuidString
        ConfigManager.shared.deviceId = newUUID
        Foundation.UserDefaults.standard.set(newUUID, forKey: key)
        return newUUID
    }

    // Constantes
    // Valeurs issues de Constants, au lieu d'être réécrites ici (BUG-12)
    nonisolated private let clientName = Constants.API.clientName
    nonisolated private let deviceName = Constants.API.deviceName
    nonisolated private let clientVersion = Constants.API.clientVersion

    nonisolated private let session: URLSession

    init(session: URLSession? = nil) {
        let config = URLSessionConfiguration.ephemeral
        self.session = session ?? URLSession(
            configuration: config, delegate: JellyfinRedirectPolicy(), delegateQueue: nil)
        // Note: Actor-isolated properties will be initialized on first access
    }

    /// Initialize actor-isolated state from storage (Redundant now but kept for safety)
    private func initializeState() {
        // Properties are now computed directly from ConfigManager
    }

    // MARK: - Public Information

    /// Vérifie si le serveur est accessible et renvoie les infos publiques
    func getPublicInfo(serverURL: String) async throws -> ServerInfo {
        initializeState() // Ensure state is initialized
        let normalizedURL = try Self.validatedServerURL(serverURL)
        let endpoint = "\(normalizedURL)/System/Info/Public"

        Logger.network("Checking server: \(endpoint)")

        guard let url = URL(string: endpoint) else {
            Logger.error("Invalid URL: \(endpoint)")
            throw JellyfinAPIError.invalidServerURL
        }

        var request = URLRequest(url: url)
        request.httpMethod = "GET"
        request.timeoutInterval = 10

        do {
            let (data, response) = try await self.session.data(for: request)

            guard let httpResponse = response as? HTTPURLResponse else {
                throw JellyfinAPIError.unknown("Invalid response")
            }

            Logger.success("Server responded: \(httpResponse.statusCode)")

            guard httpResponse.statusCode == 200 else {
                throw JellyfinAPIError.serverUnreachable
            }

            return try JSONDecoder().decode(ServerInfo.self, from: data)

        } catch let error as URLError {
            Logger.error("Network error: \(error.code.rawValue) - \(error.localizedDescription)")
            throw JellyfinAPIError.networkError(
                "Code \(error.code.rawValue): \(error.localizedDescription)")
        } catch is DecodingError {
            throw JellyfinAPIError.decodingError
        }
    }

    // MARK: - Public Users (for Profile Selection)

    /// Récupère la liste des utilisateurs publics pour l'écran de sélection de profil
    func getPublicUsers() async throws -> [UserProfile] {
        let endpoint = "\(currentServerURL)/Users/Public"

        Logger.network("Fetching public users: \(endpoint)")

        guard let url = URL(string: endpoint) else {
            throw JellyfinAPIError.invalidServerURL
        }

        var request = URLRequest(url: url)
        request.httpMethod = "GET"
        request.timeoutInterval = 10

        do {
            let (data, response) = try await self.session.data(for: request)

            guard let httpResponse = response as? HTTPURLResponse,
                httpResponse.statusCode == 200
            else {
                throw JellyfinAPIError.serverUnreachable
            }

            let users = try JSONDecoder().decode([UserProfile].self, from: data)
            Logger.success("Found \(users.count) public users")
            return users

        } catch let error as URLError {
            Logger.error("Network error fetching users: \(error.localizedDescription)")
            throw JellyfinAPIError.networkError(error.localizedDescription)
        } catch is DecodingError {
            throw JellyfinAPIError.decodingError
        }
    }
    /// Upload a profile image to the Jellyfin server
    /// - Parameters:
    ///   - userId: The user ID to update
    ///   - imageData: The image data (JPEG or PNG)
    func uploadProfileImage(userId: String, imageData: Data) async throws {
        let endpoint = "\(currentServerURL)/Users/\(userId)/Images/Primary"

        Logger.network("Uploading profile image: \(endpoint), size: \(imageData.count) bytes")

        guard let url = URL(string: endpoint) else {
            throw JellyfinAPIError.invalidServerURL
        }

        guard accessToken != nil else {
            Logger.error("Upload failed: No access token")
            throw JellyfinAPIError.invalidCredentials
        }

        // Jellyfin expects base64 encoded image data
        let base64Data = imageData.base64EncodedData()

        var request = URLRequest(url: url)
        request.httpMethod = "POST"
        request.setValue("image/png", forHTTPHeaderField: "Content-Type")

        // En-tête standard, avec le DeviceId persistant (SEC-15)
        request.setValue(authorizationHeader(), forHTTPHeaderField: "X-Emby-Authorization")
        request.httpBody = base64Data
        request.timeoutInterval = 60

        do {
            let (data, response) = try await self.session.data(for: request)

            guard let httpResponse = response as? HTTPURLResponse else {
                throw JellyfinAPIError.unknown("Invalid response")
            }

            Logger.debug("Upload response status: \(httpResponse.statusCode)")
            if let responseString = String(data: data, encoding: .utf8), !responseString.isEmpty {
                Logger.debug("Upload response: \(responseString.prefix(200))")
            }

            switch httpResponse.statusCode {
            case 200, 204:
                Logger.success("Profile image uploaded successfully")
            case 401:
                Logger.error("Upload failed: Unauthorized (401)")
                throw JellyfinAPIError.invalidCredentials
            case 403:
                Logger.error("Upload failed: Forbidden (403)")
                throw JellyfinAPIError.unknown(
                    "Permission denied - you may not have permission to change this user's profile")
            case 400:
                Logger.error("Upload failed: Bad request (400)")
                throw JellyfinAPIError.unknown("Bad request - image format may be invalid")
            default:
                Logger.error("Upload failed with status: \(httpResponse.statusCode)")
                throw JellyfinAPIError.serverError(httpResponse.statusCode)
            }
        } catch let error as URLError {
            Logger.error("Network error uploading image: \(error.localizedDescription)")
            throw JellyfinAPIError.networkError(error.localizedDescription)
        } catch let error as JellyfinAPIError {
            throw error
        } catch {
            Logger.error("Unexpected error uploading image: \(error.localizedDescription)")
            throw JellyfinAPIError.unknown(error.localizedDescription)
        }
    }

    /// Delete a user's profile image
    func deleteProfileImage(userId: String) async throws {
        let endpoint = "\(currentServerURL)/Users/\(userId)/Images/Primary"

        Logger.network("Deleting profile image: \(endpoint)")

        guard let url = URL(string: endpoint) else {
            throw JellyfinAPIError.invalidServerURL
        }

        guard accessToken != nil else {
            throw JellyfinAPIError.invalidCredentials
        }

        var request = URLRequest(url: url)
        request.httpMethod = "DELETE"
        request.setValue(authorizationHeader(), forHTTPHeaderField: "X-Emby-Authorization")

        do {
            let (_, response) = try await self.session.data(for: request)

            guard let httpResponse = response as? HTTPURLResponse else {
                throw JellyfinAPIError.unknown("Invalid response")
            }

            switch httpResponse.statusCode {
            case 200, 204:
                Logger.success("Profile image deleted successfully")
            case 401:
                throw JellyfinAPIError.invalidCredentials
            default:
                throw JellyfinAPIError.serverError(httpResponse.statusCode)
            }
        } catch let error as URLError {
            Logger.error("Network error deleting image: \(error.localizedDescription)")
            throw JellyfinAPIError.networkError(error.localizedDescription)
        }
    }

    // MARK: - Authentication

    func authenticate(serverURL: String, username: String, password: String) async throws
        -> AuthenticationResponse
    {
        // 1. On authentifie contre l'URL demandée, pas contre celle déjà stockée (SEC-13)
        let normalizedURL = try Self.validatedServerURL(serverURL)

        Logger.network("Authenticating to the configured Jellyfin server")

        // 2. Vérification préalable du serveur
        let _ = try await getPublicInfo(serverURL: normalizedURL)

        // 3. Préparation de la requête
        let endpoint = "\(normalizedURL)/Users/AuthenticateByName"
        Logger.debug("Auth endpoint: \(endpoint)")

        guard let url = URL(string: endpoint) else {
            throw JellyfinAPIError.invalidServerURL
        }

        var request = URLRequest(url: url)
        request.httpMethod = "POST"
        request.setValue("application/json", forHTTPHeaderField: "Content-Type")
        request.setValue(authorizationHeaderBase(), forHTTPHeaderField: "X-Emby-Authorization")

        let body = AuthenticationRequest(username: username, pw: password)
        request.httpBody = try JSONEncoder().encode(body)

        do {
            let (data, response) = try await self.session.data(for: request)

            guard let httpResponse = response as? HTTPURLResponse else {
                throw JellyfinAPIError.unknown("Invalid response")
            }

            Logger.debug("Auth response: \(httpResponse.statusCode)")

            switch httpResponse.statusCode {
            case 200:
                let authResponse = try JSONDecoder().decode(AuthenticationResponse.self, from: data)

                // Le jeton va dans le Keychain, le reste (non secret) dans ConfigManager,
                // en une seule écriture disque (ARC-02).
                KeychainManager.shared.save(
                    key: StorageKeys.Keychain.accessToken, value: authResponse.accessToken)
                ConfigManager.shared.update { config in
                    config.serverURL = normalizedURL
                    config.userId = authResponse.user.id
                    config.username = authResponse.user.name
                }
                Foundation.UserDefaults.standard.set(
                    normalizedURL, forKey: StorageKeys.UserDefaults.serverURL)
                Foundation.UserDefaults.standard.set(
                    authResponse.user.id, forKey: StorageKeys.UserDefaults.userId)
                Logger.success("Authenticated as: \(authResponse.user.name)")
                return authResponse
            case 401:
                throw JellyfinAPIError.invalidCredentials
            default:
                throw JellyfinAPIError.serverError(httpResponse.statusCode)
            }
        } catch let error as URLError {
            Logger.error("Auth network error: \(error.localizedDescription)")
            throw JellyfinAPIError.networkError(error.localizedDescription)
        } catch is DecodingError {
            throw JellyfinAPIError.decodingError
        }
    }

    // MARK: - Library

    /// Récupère la liste des vues utilisateurs (Ma Liste, Films, Séries, etc.)
    func getUserViews(userId: String) async throws -> [JellyfinItem] {
        guard let url = URL(string: "\(currentServerURL)/Users/\(userId)/Views") else {
            throw JellyfinAPIError.invalidServerURL
        }

        Logger.network("Fetching user views: \(url)")
        return try await fetchItems(url: url)
    }

    /// Récupère le contenu d'un dossier ou d'une bibliothèque
    func getItems(userId: String, parentId: String) async throws -> [JellyfinItem] {
        let queryItems = [
            URLQueryItem(name: "ParentId", value: parentId),
            URLQueryItem(name: "Fields", value: Self.imageFields),
            URLQueryItem(name: "SortBy", value: "SortName"),
            URLQueryItem(name: "SortOrder", value: "Ascending"),
            URLQueryItem(name: "EnableUserData", value: "true"),
            URLQueryItem(name: "EnableImageTypes", value: Self.imageTypes),
        ]

        guard var urlComponents = URLComponents(string: "\(currentServerURL)/Users/\(userId)/Items")
        else {
            throw JellyfinAPIError.invalidServerURL
        }
        urlComponents.queryItems = queryItems

        guard let url = urlComponents.url else {
            throw JellyfinAPIError.invalidServerURL
        }

        Logger.network("Fetching items: \(url)")
        return try await fetchItems(url: url)
    }

    // MARK: - Resume (Reprendre la lecture)

    /// Récupère les items en cours de lecture (avec progression)
    func getResumeItems(userId: String, limit: Int = 12) async throws -> [JellyfinItem] {
        let queryItems = [
            URLQueryItem(name: "Limit", value: String(limit)),
            URLQueryItem(name: "Recursive", value: "true"),
            URLQueryItem(name: "Fields", value: Self.imageFields),
            URLQueryItem(name: "EnableImageTypes", value: Self.imageTypes),
            URLQueryItem(name: "EnableUserData", value: "true"),
            URLQueryItem(name: "MediaTypes", value: "Video"),
        ]

        guard
            var urlComponents = URLComponents(
                string: "\(currentServerURL)/Users/\(userId)/Items/Resume")
        else {
            throw JellyfinAPIError.invalidServerURL
        }
        urlComponents.queryItems = queryItems

        guard let url = urlComponents.url else {
            throw JellyfinAPIError.invalidServerURL
        }

        Logger.network("Fetching resume items: \(url)")
        return try await fetchItems(url: url)
    }

    // MARK: - Next Up (Prochain épisode)

    /// Récupère les prochains épisodes à regarder dans les séries commencées
    func getNextUp(userId: String, limit: Int = 12) async throws -> [JellyfinItem] {
        let queryItems = [
            URLQueryItem(name: "UserId", value: userId),
            URLQueryItem(name: "Limit", value: String(limit)),
            URLQueryItem(name: "Fields", value: Self.imageFields),
            URLQueryItem(name: "EnableImageTypes", value: Self.imageTypes),
            URLQueryItem(name: "EnableUserData", value: "true"),
        ]

        guard var urlComponents = URLComponents(string: "\(currentServerURL)/Shows/NextUp") else {
            throw JellyfinAPIError.invalidServerURL
        }
        urlComponents.queryItems = queryItems

        guard let url = urlComponents.url else {
            throw JellyfinAPIError.invalidServerURL
        }

        Logger.network("Fetching next up: \(url)")
        return try await fetchItems(url: url)
    }

    /// Récupère le prochain épisode à regarder pour une série spécifique
    func getNextUpForSeries(seriesId: String, userId: String) async throws -> JellyfinItem? {
        let queryItems = [
            URLQueryItem(name: "UserId", value: userId),
            URLQueryItem(name: "SeriesId", value: seriesId),
            URLQueryItem(name: "Limit", value: "1"),
            URLQueryItem(name: "Fields", value: Self.imageFields),
            URLQueryItem(name: "EnableImageTypes", value: Self.imageTypes),
            URLQueryItem(name: "EnableUserData", value: "true"),
        ]

        guard var urlComponents = URLComponents(string: "\(currentServerURL)/Shows/NextUp") else {
            throw JellyfinAPIError.invalidServerURL
        }
        urlComponents.queryItems = queryItems

        guard let url = urlComponents.url else {
            throw JellyfinAPIError.invalidServerURL
        }

        Logger.network("Fetching next up for series \(seriesId): \(url)")
        let items = try await fetchItems(url: url)
        return items.first
    }

    // MARK: - Continue Watching (Reprendre la lecture)

    /// Récupère les items en cours de visionnage
    func getContinueWatching(userId: String, limit: Int = 20) async throws -> [JellyfinItem] {
        let queryItems = [
            URLQueryItem(name: "Limit", value: String(limit)),
            URLQueryItem(name: "Recursive", value: "true"),
            URLQueryItem(name: "Fields", value: Self.imageFields),
            URLQueryItem(name: "EnableImageTypes", value: Self.imageTypes),
            URLQueryItem(name: "EnableUserData", value: "true"),
            URLQueryItem(name: "SortBy", value: "DatePlayed"),
            URLQueryItem(name: "SortOrder", value: "Descending"),
            URLQueryItem(name: "Filters", value: "IsResumable"),
            URLQueryItem(name: "IncludeItemTypes", value: "Movie,Episode"),
        ]

        guard var urlComponents = URLComponents(string: "\(currentServerURL)/Users/\(userId)/Items")
        else {
            throw JellyfinAPIError.invalidServerURL
        }
        urlComponents.queryItems = queryItems

        guard let url = urlComponents.url else {
            throw JellyfinAPIError.invalidServerURL
        }

        Logger.network("Fetching continue watching: \(url)")
        return try await fetchItems(url: url)
    }

    // MARK: - Recently Added (Nouveautés)

    /// Récupère les items récemment ajoutés à la bibliothèque
    func getRecentlyAdded(userId: String, parentId: String? = nil, limit: Int = 20) async throws
        -> [JellyfinItem]
    {
        var queryItems = [
            URLQueryItem(name: "Limit", value: String(limit)),
            URLQueryItem(name: "Recursive", value: "true"),
            URLQueryItem(name: "Fields", value: Self.imageFields + ",DateCreated"),
            URLQueryItem(name: "EnableImageTypes", value: Self.imageTypes),
            URLQueryItem(name: "EnableUserData", value: "true"),
            URLQueryItem(name: "SortBy", value: "DateCreated"),
            URLQueryItem(name: "SortOrder", value: "Descending"),
            URLQueryItem(name: "IncludeItemTypes", value: "Movie,Series"),
        ]

        if let parentId = parentId {
            queryItems.append(URLQueryItem(name: "ParentId", value: parentId))
        }

        guard var urlComponents = URLComponents(string: "\(currentServerURL)/Users/\(userId)/Items")
        else {
            throw JellyfinAPIError.invalidServerURL
        }
        urlComponents.queryItems = queryItems

        guard let url = urlComponents.url else {
            throw JellyfinAPIError.invalidServerURL
        }

        Logger.network("Fetching recently added: \(url)")
        return try await fetchItems(url: url)
    }

    // MARK: - Latest by Library (Derniers ajouts par bibliothèque)

    /// Récupère les derniers items d'une bibliothèque spécifique
    func getLatestItems(userId: String, parentId: String, limit: Int = 16) async throws
        -> [JellyfinItem]
    {
        let queryItems = [
            URLQueryItem(name: "Limit", value: String(limit)),
            URLQueryItem(name: "Fields", value: Self.imageFields),
            URLQueryItem(name: "EnableImageTypes", value: Self.imageTypes),
            URLQueryItem(name: "EnableUserData", value: "true"),
            URLQueryItem(name: "ParentId", value: parentId),
        ]

        guard
            var urlComponents = URLComponents(
                string: "\(currentServerURL)/Users/\(userId)/Items/Latest")
        else {
            throw JellyfinAPIError.invalidServerURL
        }
        urlComponents.queryItems = queryItems

        guard let url = urlComponents.url else {
            throw JellyfinAPIError.invalidServerURL
        }

        Logger.network("Fetching latest items: \(url)")
        // Note: /Items/Latest retourne un array direct, pas {Items: [...]}
        return try await fetchItemsArray(url: url)
    }

    // MARK: - Favorites

    /// Récupère les items favoris de l'utilisateur
    func getFavorites(userId: String, limit: Int = 20) async throws -> [JellyfinItem] {
        let queryItems = [
            URLQueryItem(name: "Limit", value: String(limit)),
            URLQueryItem(name: "Recursive", value: "true"),
            URLQueryItem(name: "Fields", value: Self.imageFields),
            URLQueryItem(name: "EnableImageTypes", value: Self.imageTypes),
            URLQueryItem(name: "EnableUserData", value: "true"),
            URLQueryItem(name: "Filters", value: "IsFavorite"),
            URLQueryItem(name: "IncludeItemTypes", value: "Movie,Series,Episode"),
        ]

        guard var urlComponents = URLComponents(string: "\(currentServerURL)/Users/\(userId)/Items")
        else {
            throw JellyfinAPIError.invalidServerURL
        }
        urlComponents.queryItems = queryItems

        guard let url = urlComponents.url else {
            throw JellyfinAPIError.invalidServerURL
        }

        Logger.network("Fetching favorites: \(url)")
        return try await fetchItems(url: url)
    }

    // MARK: - Items by Person (Cross-Linking Acteurs)

    /// Récupère tous les films/séries avec un acteur spécifique
    func getItemsByPerson(personId: String, userId: String, limit: Int = 50) async throws
        -> [JellyfinItem]
    {
        let queryItems = [
            URLQueryItem(name: "PersonIds", value: personId),
            URLQueryItem(name: "Limit", value: String(limit)),
            URLQueryItem(name: "Recursive", value: "true"),
            URLQueryItem(name: "Fields", value: Self.imageFields),
            URLQueryItem(name: "EnableImageTypes", value: Self.imageTypes),
            URLQueryItem(name: "EnableUserData", value: "true"),
            URLQueryItem(name: "SortBy", value: "ProductionYear,SortName"),
            URLQueryItem(name: "SortOrder", value: "Descending"),
            URLQueryItem(name: "IncludeItemTypes", value: "Movie,Series"),
        ]

        guard var urlComponents = URLComponents(string: "\(currentServerURL)/Users/\(userId)/Items")
        else {
            throw JellyfinAPIError.invalidServerURL
        }
        urlComponents.queryItems = queryItems

        guard let url = urlComponents.url else {
            throw JellyfinAPIError.invalidServerURL
        }

        Logger.network("Fetching items by person \(personId): \(url)")
        return try await fetchItems(url: url)
    }

    /// Récupère tous les items d'une bibliothèque spécifique
    /// - Parameter startIndex: décalage de pagination. Sans lui, une
    ///   bibliothèque de 800 titres n'en montrait que 200, le reste étant
    ///   simplement invisible (PRF-06).
    func getLibraryItems(
        libraryId: String, userId: String, limit: Int = 100, startIndex: Int = 0
    ) async throws -> [JellyfinItem] {
        let queryItems = [
            URLQueryItem(name: "ParentId", value: libraryId),
            URLQueryItem(name: "Limit", value: String(limit)),
            URLQueryItem(name: "StartIndex", value: String(startIndex)),
            URLQueryItem(name: "Recursive", value: "true"),
            URLQueryItem(name: "Fields", value: Self.imageFields),
            URLQueryItem(name: "EnableImageTypes", value: Self.imageTypes),
            URLQueryItem(name: "EnableUserData", value: "true"),
            URLQueryItem(name: "SortBy", value: "SortName"),
            URLQueryItem(name: "SortOrder", value: "Ascending"),
            URLQueryItem(name: "IncludeItemTypes", value: "Movie,Series"),
        ]

        guard var urlComponents = URLComponents(string: "\(currentServerURL)/Users/\(userId)/Items")
        else {
            throw JellyfinAPIError.invalidServerURL
        }
        urlComponents.queryItems = queryItems

        guard let url = urlComponents.url else {
            throw JellyfinAPIError.invalidServerURL
        }

        Logger.network("Fetching library items: \(url)")
        return try await fetchItems(url: url)
    }

    /// Recherche d'items par texte (films et séries)
    func searchItems(query: String, limit: Int = 30) async throws -> [JellyfinItem] {
        guard let userId = self.userId else {
            throw JellyfinAPIError.invalidCredentials
        }

        let queryItems = [
            URLQueryItem(name: "SearchTerm", value: query),
            URLQueryItem(name: "Limit", value: String(limit)),
            URLQueryItem(name: "Recursive", value: "true"),
            URLQueryItem(name: "Fields", value: Self.imageFields),
            URLQueryItem(name: "EnableImageTypes", value: Self.imageTypes),
            URLQueryItem(name: "EnableUserData", value: "true"),
            // Chercher un titre d'épisode ne donnait rien (UX-10)
            URLQueryItem(name: "IncludeItemTypes", value: "Movie,Series,Episode"),
        ]

        guard var urlComponents = URLComponents(string: "\(currentServerURL)/Users/\(userId)/Items")
        else {
            throw JellyfinAPIError.invalidServerURL
        }
        urlComponents.queryItems = queryItems

        guard let url = urlComponents.url else {
            throw JellyfinAPIError.invalidServerURL
        }

        Logger.network("Searching items: \(url)")
        return try await fetchItems(url: url)
    }

    // MARK: - Images

    enum ImageType: String {
        case primary = "Primary"
        case backdrop = "Backdrop"
        case logo = "Logo"
        case thumb = "Thumb"
        case art = "Art"  // Fanart - often highest quality widescreen images
    }

    /// Construit l'URL d'une image pour Kingfisher
    /// - Parameters:
    ///   - itemId: ID de l'item
    ///   - type: Type d'image (backdrop, primary, logo, thumb)
    ///   - tag: Tag optionnel de l'image
    ///   - imageIndex: Index de l'image (pour backdrop avec plusieurs images)
    ///   - maxWidth: Largeur max demandée (nil = taille originale) - sera multipliée par le scale factor
    ///   - quality: Qualité JPEG (0-100)
    nonisolated func imageURL(
        type: ImageType,
        id: String,
        tag: String? = nil,
        maxWidth: Int? = nil,
        quality: Int = 90
    ) -> URL? {
        let url = currentServerURL
        guard !url.isEmpty else { return nil }

        var components = URLComponents(string: url)
        components?.path += "/Items/\(id)/Images/\(type.rawValue)"

        var queryItems: [URLQueryItem] = []
        if let maxWidth = maxWidth {
            queryItems.append(URLQueryItem(name: "maxWidth", value: String(maxWidth)))
        }
        if let tag = tag {
            queryItems.append(URLQueryItem(name: "tag", value: tag))
        }
        queryItems.append(URLQueryItem(name: "quality", value: String(quality)))

        components?.queryItems = queryItems
        return components?.url
    }
    ///   - quality: Qualité JPEG 0-100 (défaut 90 comme Swiftfin pour optimiser taille)
    nonisolated func getImageURL(
        itemId: String, type: ImageType = .primary, tag: String? = nil, imageIndex: Int? = nil,
        maxWidth: Int? = nil, quality: Int = 90
    ) -> URL? {
        let url = currentServerURL
        guard !url.isEmpty else { return nil }

        // Build URL path - add imageIndex if provided (like Media Bar: /Images/Backdrop/0)
        var urlString: String
        if let index = imageIndex {
            urlString = "\(url)/Items/\(itemId)/Images/\(type.rawValue)/\(index)"
        } else {
            urlString = "\(url)/Items/\(itemId)/Images/\(type.rawValue)"
        }

        var queryParams: [String] = []
        if let tag = tag {
            queryParams.append("tag=\(tag)")
        }
        if let width = maxWidth {
            // Apply scale factor for Retina displays (2x standard)
            // This ensures crisp images on high-DPI screens like Swiftfin does
            // Using 2.0 as default since most modern Macs use Retina
            let scaleFactor: Double = 2.0
            let scaledWidth = Int(Double(width) * scaleFactor)
            queryParams.append("maxWidth=\(scaledWidth)")
        }
        // Quality 90 provides good balance between quality and file size (Swiftfin approach)
        queryParams.append("quality=\(quality)")

        if !queryParams.isEmpty {
            urlString += "?" + queryParams.joined(separator: "&")
        }

        return URL(string: urlString)
    }

    /// Génère l'URL pour l'image de profil d'un utilisateur Jellyfin
    /// - Parameters:
    ///   - userId: ID de l'utilisateur
    ///   - maxWidth: Largeur max demandée
    /// - Returns: URL de l'image de profil ou nil
    nonisolated func getUserProfileImageURL(userId: String, maxWidth: Int = 64) -> URL? {
        let url = currentServerURL
        guard !url.isEmpty else { return nil }

        // User profile images use different endpoint: /Users/{userId}/Images/Primary
        var urlString = "\(url)/Users/\(userId)/Images/Primary"

        // Apply scale factor for Retina
        let scaleFactor: Double = 2.0
        let scaledWidth = Int(Double(maxWidth) * scaleFactor)
        urlString += "?maxWidth=\(scaledWidth)&quality=90"

        return URL(string: urlString)
    }

    // MARK: - Image Info (dimensions, aspect ratio)

    /// Image info returned by Jellyfin API
    struct ImageInfo: Codable {
        let imageType: String
        let imageTag: String?
        let imageIndex: Int?  // Index for multiple images of same type (Backdrop 0, 1, 2...)
        let width: Int?
        let height: Int?

        enum CodingKeys: String, CodingKey {
            case imageType = "ImageType"
            case imageTag = "ImageTag"
            case imageIndex = "ImageIndex"
            case width = "Width"
            case height = "Height"
        }

        /// Calculate aspect ratio (width/height)
        var aspectRatio: Double? {
            guard let w = width, let h = height, h > 0 else { return nil }
            return Double(w) / Double(h)
        }

        /// Check if aspect ratio is close to 16:9 (between 1.5 and 2.0)
        var isWidescreen: Bool {
            guard let ratio = aspectRatio else { return false }
            return ratio >= 1.5 && ratio <= 2.0
        }

        /// Check if resolution is at least 1080p (width >= 1920)
        var isHD: Bool {
            guard let w = width else { return false }
            return w >= 1920
        }
    }

    /// Fetch image infos for an item to determine best image to use
    func getImageInfos(itemId: String) async throws -> [ImageInfo] {
        guard !serverURL.isEmpty else { return [] }

        guard let url = URL(string: "\(serverURL)/Items/\(itemId)/Images") else {
            return []
        }

        var request = URLRequest(url: url)
        request.httpMethod = "GET"
        if let token = accessToken {
            request.setValue("MediaBrowser Token=\"\(token)\"", forHTTPHeaderField: "Authorization")
        }

        let (data, response) = try await URLSession.shared.data(for: request)

        guard let httpResponse = response as? HTTPURLResponse, httpResponse.statusCode == 200 else {
            return []
        }

        return (try? JSONDecoder().decode([ImageInfo].self, from: data)) ?? []
    }

    /// Find the best widescreen HD image for carousel display
    /// Sélectionne le meilleur visuel 16:9 pour le carrousel.
    ///
    /// - Parameter allowRemoteDownload: autorise le déclenchement d'un
    ///   téléchargement distant côté serveur. `false` par défaut : appelée
    ///   depuis le rendu, cette méthode faisait un `GET /Items/{id}/Images`, puis
    ///   un `GET /RemoteImages` et un `POST /RemoteImages/Download` par élément —
    ///   soit jusqu'à 24 requêtes, et une écriture de métadonnées sur le serveur,
    ///   à chaque ouverture d'une page bibliothèque (PRF-04).
    ///
    /// Le résultat est mémorisé par identifiant d'item pour la durée de la
    /// session.
    func getBestCarouselImage(
        itemId: String, allowRemoteDownload: Bool = false
    ) async -> (type: ImageType, tag: String?)? {
        if let cached = carouselImageCache[itemId] {
            return cached
        }

        let resolved = await resolveBestCarouselImage(
            itemId: itemId, allowRemoteDownload: allowRemoteDownload)
        carouselImageCache[itemId] = resolved
        return resolved
    }

    /// Mémoire de session : évite de réinterroger le serveur au moindre
    /// changement d'onglet.
    private var carouselImageCache: [String: (type: ImageType, tag: String?)?] = [:]

    private func resolveBestCarouselImage(
        itemId: String, allowRemoteDownload: Bool
    ) async -> (type: ImageType, tag: String?)? {
        guard let imageInfos = try? await getImageInfos(itemId: itemId), !imageInfos.isEmpty else {
            Logger.warning("No image infos for item: \(itemId)")
            return nil
        }

        // Debug: log all images found with their index
        Logger.image("Found \(imageInfos.count) images for item \(itemId)")
        for info in imageInfos {
            let ratio = info.aspectRatio.map { String(format: "%.2f", $0) } ?? "nil"
            let idx = info.imageIndex.map { "[\($0)]" } ?? ""
            Logger.debug(
                "  - \(info.imageType)\(idx): \(info.width ?? 0)x\(info.height ?? 0), ratio=\(ratio), widescreen=\(info.isWidescreen), HD=\(info.isHD)"
            )
        }

        // ONLY use Backdrop or Art - NO Thumb (Thumb images often have logos/text baked in)
        // Search ALL backdrops at different indices to find a widescreen one
        let priorityOrder: [String] = ["Backdrop", "Art"]

        // First: try HD widescreen Backdrop/Art (any index)
        for typeName in priorityOrder {
            // Get ALL images of this type and find the first widescreen HD one
            if let info = imageInfos.first(where: {
                $0.imageType == typeName && $0.isWidescreen && $0.isHD
            }) {
                let idx = info.imageIndex ?? 0
                Logger.success(
                    "Selected HD widescreen \(typeName)[\(idx)]: \(info.width ?? 0)x\(info.height ?? 0)"
                )
                return (ImageType(rawValue: typeName) ?? .backdrop, info.imageTag)
            }
        }

        // Fallback: any widescreen Backdrop/Art (even non-HD)
        for typeName in priorityOrder {
            if let info = imageInfos.first(where: { $0.imageType == typeName && $0.isWidescreen }) {
                let idx = info.imageIndex ?? 0
                Logger.info(
                    "Selected widescreen (non-HD) \(typeName)[\(idx)]: \(info.width ?? 0)x\(info.height ?? 0)"
                )
                return (ImageType(rawValue: typeName) ?? .backdrop, info.imageTag)
            }
        }
        // Aucun visuel large en local. On ne demande au serveur de télécharger
        // depuis Internet que si l'appelant l'a explicitement autorisé — jamais
        // depuis le rendu d'une vue (PRF-04).
        guard allowRemoteDownload else {
            Logger.debug(
                "Pas de Backdrop/Art large en local pour \(itemId) — repli sur l'affiche floutée"
            )
            return nil
        }

        Logger.info("No widescreen Backdrop/Art found locally - attempting auto-download...")

        if let downloadResult = await ensureWidescreenBackdrop(itemId: itemId),
            downloadResult.downloaded
        {
            // Successfully downloaded a new backdrop - re-check local images
            if let newInfos = try? await getImageInfos(itemId: itemId) {
                for typeName in priorityOrder {
                    if let info = newInfos.first(where: {
                        $0.imageType == typeName && $0.isWidescreen
                    }) {
                        Logger.success(
                            "Using newly downloaded \(typeName): \(info.width ?? 0)x\(info.height ?? 0)"
                        )
                        return (ImageType(rawValue: typeName) ?? .backdrop, info.imageTag)
                    }
                }
            }
        }

        Logger.warning(
            "No widescreen Backdrop/Art found and auto-download failed - item will be filtered from carousel"
        )
        return nil
    }

    // MARK: - Remote Images (Auto-download from metadata providers)

    /// Remote image info from metadata providers (TheTVDB, Fanart.tv, etc.)
    struct RemoteImageInfo: Codable {
        let providerName: String?
        let url: String?
        let thumbnailUrl: String?
        let height: Int?
        let width: Int?
        let type: String?
        let language: String?
        let rating: String?

        enum CodingKeys: String, CodingKey {
            case providerName = "ProviderName"
            case url = "Url"
            case thumbnailUrl = "ThumbnailUrl"
            case height = "Height"
            case width = "Width"
            case type = "Type"
            case language = "Language"
            case rating = "RatingType"
        }

        /// Check if this is a widescreen image (16:9 aspect ratio)
        var isWidescreen: Bool {
            guard let w = width, let h = height, h > 0 else { return false }
            let ratio = Double(w) / Double(h)
            return ratio >= 1.5 && ratio <= 2.0
        }

        /// Check if HD resolution (width >= 1920)
        var isHD: Bool {
            guard let w = width else { return false }
            return w >= 1920
        }
    }

    struct RemoteImagesResponse: Codable {
        let images: [RemoteImageInfo]?
        let totalRecordCount: Int?
        let providers: [String]?

        enum CodingKeys: String, CodingKey {
            case images = "Images"
            case totalRecordCount = "TotalRecordCount"
            case providers = "Providers"
        }
    }

    /// Fetch available remote images from metadata providers
    func getRemoteImages(itemId: String, type: ImageType = .backdrop) async throws
        -> [RemoteImageInfo]
    {
        guard !serverURL.isEmpty else { return [] }

        var components = URLComponents(string: "\(serverURL)/Items/\(itemId)/RemoteImages")
        components?.queryItems = [
            URLQueryItem(name: "Type", value: type.rawValue),
            URLQueryItem(name: "IncludeAllLanguages", value: "true"),
        ]

        guard let url = components?.url else { return [] }

        var request = URLRequest(url: url)
        request.httpMethod = "GET"
        if let token = accessToken {
            request.setValue("MediaBrowser Token=\"\(token)\"", forHTTPHeaderField: "Authorization")
        }

        let (data, response) = try await URLSession.shared.data(for: request)

        guard let httpResponse = response as? HTTPURLResponse, httpResponse.statusCode == 200 else {
            return []
        }

        let decoded = try? JSONDecoder().decode(RemoteImagesResponse.self, from: data)
        return decoded?.images ?? []
    }

    /// Download a remote image to the Jellyfin server
    func downloadRemoteImage(itemId: String, type: ImageType, imageUrl: String) async throws -> Bool
    {
        guard !serverURL.isEmpty, let token = accessToken else { return false }

        var components = URLComponents(string: "\(serverURL)/Items/\(itemId)/RemoteImages/Download")
        components?.queryItems = [
            URLQueryItem(name: "Type", value: type.rawValue),
            URLQueryItem(name: "ImageUrl", value: imageUrl),
        ]

        guard let url = components?.url else { return false }

        var request = URLRequest(url: url)
        request.httpMethod = "POST"
        request.setValue("MediaBrowser Token=\"\(token)\"", forHTTPHeaderField: "Authorization")

        let (_, response) = try await URLSession.shared.data(for: request)

        guard let httpResponse = response as? HTTPURLResponse else { return false }
        return httpResponse.statusCode == 200 || httpResponse.statusCode == 204
    }

    /// Ensure an item has a widescreen HD backdrop, downloading one if necessary
    /// Returns the updated image info if a download was triggered, or nil if no action needed/possible
    func ensureWidescreenBackdrop(itemId: String) async -> (downloaded: Bool, newTag: String?)? {
        // First check current images
        guard let imageInfos = try? await getImageInfos(itemId: itemId) else {
            return nil
        }

        // Check if we already have a widescreen Backdrop or Art
        let hasWidescreenBackdrop = imageInfos.contains {
            ($0.imageType == "Backdrop" || $0.imageType == "Art") && $0.isWidescreen
        }

        if hasWidescreenBackdrop {
            Logger.success("Item \(itemId) already has widescreen backdrop")
            return (false, nil)
        }

        // No widescreen backdrop - check remote images
        Logger.info("Item \(itemId) has no widescreen backdrop, checking remote images...")

        guard let remoteImages = try? await getRemoteImages(itemId: itemId, type: .backdrop) else {
            Logger.error("Failed to fetch remote images")
            return nil
        }

        Logger.info("Found \(remoteImages.count) remote backdrops")

        // Find first HD widescreen remote image
        if let bestRemote = remoteImages.first(where: { $0.isWidescreen && $0.isHD }),
            let imageUrl = bestRemote.url
        {
            Logger.info(
                "Downloading HD widescreen backdrop: \(bestRemote.width ?? 0)x\(bestRemote.height ?? 0) from \(bestRemote.providerName ?? "Unknown")"
            )

            do {
                let success = try await downloadRemoteImage(
                    itemId: itemId, type: .backdrop, imageUrl: imageUrl)
                if success {
                    Logger.success("Download successful!")
                    // Re-fetch image infos to get new tag
                    if let newInfos = try? await getImageInfos(itemId: itemId),
                        let newBackdrop = newInfos.first(where: {
                            $0.imageType == "Backdrop" && $0.isWidescreen
                        })
                    {
                        return (true, newBackdrop.imageTag)
                    }
                    return (true, nil)
                } else {
                    Logger.error("Download failed")
                }
            } catch {
                Logger.error("Download error: \(error)")
            }
        }

        // Try non-HD widescreen as fallback
        if let fallbackRemote = remoteImages.first(where: { $0.isWidescreen }),
            let imageUrl = fallbackRemote.url
        {
            Logger.info(
                "Downloading widescreen (non-HD) backdrop: \(fallbackRemote.width ?? 0)x\(fallbackRemote.height ?? 0)"
            )

            do {
                let success = try await downloadRemoteImage(
                    itemId: itemId, type: .backdrop, imageUrl: imageUrl)
                if success {
                    Logger.success("Download successful!")
                    if let newInfos = try? await getImageInfos(itemId: itemId),
                        let newBackdrop = newInfos.first(where: {
                            $0.imageType == "Backdrop" && $0.isWidescreen
                        })
                    {
                        return (true, newBackdrop.imageTag)
                    }
                    return (true, nil)
                }
            } catch {
                Logger.error("Download error: \(error)")
            }
        }

        Logger.warning("No suitable remote backdrop found")
        return nil
    }

    // MARK: - Details & Playback

    /// Récupère les détails complets d'un item
    func getItemDetails(itemId: String, userId: String) async throws -> JellyfinItem {
        // Obtenir People, Genres, etc.
        let fields =
            "People,Genres,OfficialRating,CommunityRating,CriticRating,Tagline,Overview,RemoteTrailers,"
            + Self.imageFields

        let queryItems = [
            URLQueryItem(name: "Fields", value: fields),
            URLQueryItem(name: "EnableImageTypes", value: Self.imageTypes),
            URLQueryItem(name: "EnableUserData", value: "true"),
        ]

        guard
            var urlComponents = URLComponents(
                string: "\(serverURL)/Users/\(userId)/Items/\(itemId)")
        else {
            throw JellyfinAPIError.invalidServerURL
        }
        urlComponents.queryItems = queryItems

        guard let url = urlComponents.url else { throw JellyfinAPIError.invalidServerURL }

        Logger.network("Fetching details: \(url)")

        var request = URLRequest(url: url)
        request.httpMethod = "GET"
        request.setValue(authorizationHeader(), forHTTPHeaderField: "X-Emby-Authorization")

        let (data, response) = try await URLSession.shared.data(for: request)
        guard let httpResponse = response as? HTTPURLResponse, httpResponse.statusCode == 200 else {
            throw JellyfinAPIError.serverUnreachable
        }

        return try await decodeOffMainThread(JellyfinItem.self, from: data)
    }

    // MARK: - Similar Items (Recommendations)

    /// Fetches similar items for recommendations
    func getSimilarItems(itemId: String, userId: String, limit: Int = 12) async throws
        -> [JellyfinItem]
    {
        let queryItems = [
            URLQueryItem(name: "UserId", value: userId),
            URLQueryItem(name: "Limit", value: String(limit)),
            URLQueryItem(name: "Fields", value: Self.imageFields),
            URLQueryItem(name: "EnableImageTypes", value: Self.imageTypes),
        ]

        guard var urlComponents = URLComponents(string: "\(serverURL)/Items/\(itemId)/Similar")
        else {
            throw JellyfinAPIError.invalidServerURL
        }
        urlComponents.queryItems = queryItems

        guard let url = urlComponents.url else { throw JellyfinAPIError.invalidServerURL }

        Logger.network("Fetching similar items: \(url)")
        return try await fetchItems(url: url)
    }

    // MARK: - Search

    /// Recherche globale
    func search(query: String, userId: String, limit: Int = 20) async throws -> [JellyfinItem] {
        let queryItems = [
            URLQueryItem(name: "SearchTerm", value: query),
            URLQueryItem(name: "Limit", value: String(limit)),
            URLQueryItem(name: "Recursive", value: "true"),
            URLQueryItem(
                name: "Fields", value: "PrimaryImageAspectRatio,ProductionYear,Status,EndDate"),
            URLQueryItem(name: "EnableImageTypes", value: Self.imageTypes),
            URLQueryItem(name: "IncludeItemTypes", value: "Movie,Series,Episode"),
            URLQueryItem(name: "EnableUserData", value: "true"),
        ]

        guard var urlComponents = URLComponents(string: "\(serverURL)/Users/\(userId)/Items") else {
            throw JellyfinAPIError.invalidServerURL
        }
        urlComponents.queryItems = queryItems
        guard let url = urlComponents.url else { throw JellyfinAPIError.invalidServerURL }

        Logger.network("Searching for '\(query)': \(url)")
        return try await fetchItems(url: url)
    }

    // MARK: - Trailers

    /// Fetches local trailers for an item
    func getLocalTrailers(itemId: String, userId: String) async throws -> [JellyfinItem] {
        guard
            var urlComponents = URLComponents(
                string: "\(serverURL)/Users/\(userId)/Items/\(itemId)/LocalTrailers")
        else {
            throw JellyfinAPIError.invalidServerURL
        }

        let queryItems = [
            URLQueryItem(name: "Fields", value: Self.imageFields),
            URLQueryItem(name: "EnableImageTypes", value: Self.imageTypes),
        ]
        urlComponents.queryItems = queryItems

        guard let url = urlComponents.url else { throw JellyfinAPIError.invalidServerURL }

        Logger.network("Fetching trailers: \(url)")

        // This endpoint returns an array directly, not wrapped in Items
        var request = URLRequest(url: url)
        request.httpMethod = "GET"
        request.setValue(authorizationHeader(), forHTTPHeaderField: "X-Emby-Authorization")

        let (data, response) = try await self.session.data(for: request)
        guard let httpResponse = response as? HTTPURLResponse, httpResponse.statusCode == 200 else {
            throw JellyfinAPIError.serverUnreachable
        }

        return try JSONDecoder().decode([JellyfinItem].self, from: data)
    }

    /// Récupère les saisons d'une série
    func getSeasons(seriesId: String, userId: String) async throws -> [Season] {
        let queryItems = [
            URLQueryItem(name: "userId", value: userId),
            URLQueryItem(name: "Fields", value: "PrimaryImageAspectRatio"),
            URLQueryItem(name: "EnableImages", value: "true"),
            URLQueryItem(name: "EnableImageTypes", value: "Primary"),
        ]

        guard var urlComponents = URLComponents(string: "\(serverURL)/Shows/\(seriesId)/Seasons")
        else {
            throw JellyfinAPIError.invalidServerURL
        }
        urlComponents.queryItems = queryItems
        guard let url = urlComponents.url else { throw JellyfinAPIError.invalidServerURL }

        Logger.network("Fetching seasons: \(url)")

        struct SeasonsResponse: Codable {
            let items: [Season]
            enum CodingKeys: String, CodingKey { case items = "Items" }
        }

        var request = URLRequest(url: url)
        request.httpMethod = "GET"
        request.setValue(authorizationHeader(), forHTTPHeaderField: "X-Emby-Authorization")

        let (data, response) = try await URLSession.shared.data(for: request)
        guard let httpResponse = response as? HTTPURLResponse, httpResponse.statusCode == 200 else {
            throw JellyfinAPIError.serverUnreachable
        }

        let res = try await decodeOffMainThread(SeasonsResponse.self, from: data)
        return res.items
    }

    /// Récupère les épisodes d'une saison
    func getEpisodes(seriesId: String, seasonId: String, userId: String) async throws
        -> [JellyfinItem]
    {
        // La fiche d'un épisode affiche synopsis, durée, date de diffusion et
        // note : ces champs doivent être demandés explicitement, sans quoi ils
        // reviennent nuls et la fiche paraît vide.
        let fields =
            "Overview,PremiereDate,CommunityRating,OfficialRating,PrimaryImageAspectRatio,ParentLogoImageTag,ParentBackdropImageTags,SeriesId,SeriesName"
        let queryItems = [
            URLQueryItem(name: "userId", value: userId),
            URLQueryItem(name: "SeasonId", value: seasonId),
            URLQueryItem(name: "Fields", value: fields),
            URLQueryItem(name: "EnableUserData", value: "true"),
            URLQueryItem(name: "EnableImageTypes", value: Self.imageTypes),
        ]

        guard var urlComponents = URLComponents(string: "\(serverURL)/Shows/\(seriesId)/Episodes")
        else {
            throw JellyfinAPIError.invalidServerURL
        }
        urlComponents.queryItems = queryItems
        guard let url = urlComponents.url else { throw JellyfinAPIError.invalidServerURL }

        Logger.network("Fetching episodes: \(url)")

        var request = URLRequest(url: url)
        request.httpMethod = "GET"
        request.setValue(authorizationHeader(), forHTTPHeaderField: "X-Emby-Authorization")

        let (data, response) = try await URLSession.shared.data(for: request)
        guard let httpResponse = response as? HTTPURLResponse, httpResponse.statusCode == 200 else {
            throw JellyfinAPIError.serverUnreachable
        }
        let res = try await decodeOffMainThread(ItemsResponse.self, from: data)
        return res.items
    }

    // MARK: - Playback Info (Media Streams)

    /// Récupère les informations complètes de lecture (pistes vidéo, audio, sous-titres)
    func getPlaybackInfo(itemId: String) async throws -> PlaybackInfoResponse {
        guard !serverURL.isEmpty, accessToken != nil, let uid = userId else {
            throw JellyfinAPIError.invalidCredentials
        }

        let endpoint = "\(serverURL)/Items/\(itemId)/PlaybackInfo"
        guard let url = URL(string: endpoint) else {
            throw JellyfinAPIError.invalidServerURL
        }

        var request = URLRequest(url: url)
        request.httpMethod = "POST"
        request.setValue(authorizationHeader(), forHTTPHeaderField: "X-Emby-Authorization")
        request.setValue("application/json", forHTTPHeaderField: "Content-Type")

        let body: [String: Any] = ["UserId": uid]
        request.httpBody = try JSONSerialization.data(withJSONObject: body)

        Logger.network("Fetching playback info: \(endpoint)")

        let (data, response) = try await self.session.data(for: request)

        guard let httpResponse = response as? HTTPURLResponse, httpResponse.statusCode == 200 else {
            throw JellyfinAPIError.serverUnreachable
        }

        let playbackInfo = try JSONDecoder().decode(PlaybackInfoResponse.self, from: data)
        Logger.success("Got \(playbackInfo.mediaSources.count) media source(s)")
        return playbackInfo
    }

    /// Récupère l'URL de streaming (Direct Stream without static for seekable playback)
    func getPlaybackURL(itemId: String) async throws -> URL {
        guard !serverURL.isEmpty, let token = accessToken, let uid = userId else {
            throw JellyfinAPIError.invalidCredentials
        }

        // 1. Get Playback Info (POST)
        guard let infoUrl = URL(string: "\(serverURL)/Items/\(itemId)/PlaybackInfo") else {
            throw JellyfinAPIError.invalidServerURL
        }
        var request = URLRequest(url: infoUrl)
        request.httpMethod = "POST"
        request.setValue(authorizationHeader(), forHTTPHeaderField: "X-Emby-Authorization")
        request.setValue("application/json", forHTTPHeaderField: "Content-Type")

        // Body
        let body: [String: Any] = ["UserId": uid]
        request.httpBody = try JSONSerialization.data(withJSONObject: body)

        let (data, _) = try await self.session.data(for: request)
        let playbackInfo = try JSONDecoder().decode(PlaybackInfoResponse.self, from: data)

        // 2. Construct Stream URL
        guard let source = playbackInfo.mediaSources.first else {
            throw JellyfinAPIError.unknown("No media source found")
        }

        // Direct Stream with static=true for VLC compatibility
        // Seek is handled client-side via VLCTime
        guard var streamComponents = URLComponents(string: "\(serverURL)/Videos/\(itemId)/stream")
        else {
            throw JellyfinAPIError.invalidServerURL
        }
        streamComponents.queryItems = [
            URLQueryItem(name: "static", value: "true"),
            URLQueryItem(name: "MediaSourceId", value: source.id),
            URLQueryItem(name: "api_key", value: token),
        ]

        if let finalUrl = streamComponents.url {
            return finalUrl
        }

        throw JellyfinAPIError.unknown("Failed to build stream URL")
    }

    // MARK: - Skip Segments (Intro/Outro)

    /// Segment type for skip functionality
    enum MediaSegmentType: String, Codable, CaseIterable {
        case intro = "Introduction"
        case outro = "Outro"
        case recap = "Recap"
        case preview = "Preview"

        // Alternative keys used by different plugins
        init(from decoder: Decoder) throws {
            let container = try decoder.singleValueContainer()
            let value = try container.decode(String.self)

            switch value.lowercased() {
            case "introduction", "intro":
                self = .intro
            case "outro", "credits", "endcredits":
                self = .outro
            case "recap":
                self = .recap
            case "preview":
                self = .preview
            default:
                self = .intro
            }
        }
    }

    /// Media segment with start/end times in seconds
    struct MediaSegment: Codable, Hashable {
        var type: MediaSegmentType
        var start: Double  // Start time in seconds
        var end: Double  // End time in seconds

        enum CodingKeys: String, CodingKey {
            case type = "Type"
            case start = "IntroStart"
            case end = "IntroEnd"
            // Alternative keys
            case startAlt = "Start"
            case endAlt = "End"
            case showSkipPromptAt = "ShowSkipPromptAt"
            case hideSkipPromptAt = "HideSkipPromptAt"
        }

        init(type: MediaSegmentType = .intro, start: Double = 0, end: Double = 0) {
            self.type = type
            self.start = start
            self.end = end
        }

        init(from decoder: Decoder) throws {
            let container = try decoder.container(keyedBy: CodingKeys.self)

            // Try different key formats (IntroSkipper uses different versions)
            if let typeValue = try? container.decode(MediaSegmentType.self, forKey: .type) {
                self.type = typeValue
            } else {
                self.type = .intro
            }

            // Start time
            if let s = try? container.decode(Double.self, forKey: .start) {
                self.start = s
            } else if let s = try? container.decode(Double.self, forKey: .startAlt) {
                self.start = s
            } else if let s = try? container.decode(Double.self, forKey: .showSkipPromptAt) {
                self.start = s
            } else {
                self.start = 0
            }

            // End time
            if let e = try? container.decode(Double.self, forKey: .end) {
                self.end = e
            } else if let e = try? container.decode(Double.self, forKey: .endAlt) {
                self.end = e
            } else if let e = try? container.decode(Double.self, forKey: .hideSkipPromptAt) {
                self.end = e
            } else {
                self.end = 0
            }
        }

        func encode(to encoder: Encoder) throws {
            var container = encoder.container(keyedBy: CodingKeys.self)
            try container.encode(type, forKey: .type)
            try container.encode(start, forKey: .start)
            try container.encode(end, forKey: .end)
        }
    }

    /// Fetches intro/outro skip segments for an episode (requires IntroSkipper plugin)
    func getMediaSegments(itemId: String) async -> [MediaSegment] {
        guard !serverURL.isEmpty, accessToken != nil else {
            return []
        }

        // Try multiple endpoints that different Jellyfin plugins use
        let endpoints = [
            "\(serverURL)/Episode/\(itemId)/IntroTimestamps",  // IntroSkipper v1
            "\(serverURL)/Episode/\(itemId)/IntroSkipperSegments",  // IntroSkipper newer
            "\(serverURL)/MediaSegments/\(itemId)",  // Jellyfin 10.9+ native
        ]

        for endpoint in endpoints {
            guard let url = URL(string: endpoint) else { continue }

            var request = URLRequest(url: url)
            request.setValue(authorizationHeader(), forHTTPHeaderField: "X-Emby-Authorization")
            request.setValue("application/json", forHTTPHeaderField: "Accept")

            do {
                let (data, response) = try await session.data(for: request)

                guard let httpResponse = response as? HTTPURLResponse,
                    httpResponse.statusCode == 200
                else { continue }

                // Try decoding as array first
                if let segments = try? JSONDecoder().decode([MediaSegment].self, from: data) {
                    Logger.debug("[API] Got \(segments.count) media segments from \(endpoint)")
                    return segments
                }

                // Try decoding as dictionary (IntroSkipper format)
                // Keys are "Introduction", "Credits" etc - use them as segment types
                if let dict = try? JSONDecoder().decode([String: MediaSegment].self, from: data) {
                    Logger.debug("[API] Got \(dict.count) media segments (dict) from \(endpoint)")
                    var segments: [MediaSegment] = []
                    for (key, var segment) in dict {
                        // Set type based on dict key
                        switch key.lowercased() {
                        case "introduction", "intro":
                            segment.type = .intro
                        case "credits", "outro", "endcredits":
                            segment.type = .outro
                        case "recap":
                            segment.type = .recap
                        case "preview":
                            segment.type = .preview
                        default:
                            segment.type = .intro
                        }
                        segments.append(segment)
                        Logger.debug(
                            "[API] Segment '\(key)' -> type=\(segment.type.rawValue), \(Int(segment.start))s-\(Int(segment.end))s"
                        )
                    }
                    return segments
                }

                // Single segment object
                if let segment = try? JSONDecoder().decode(MediaSegment.self, from: data) {
                    Logger.debug("[API] Got single media segment from \(endpoint)")
                    return [segment]
                }

            } catch {
                // Continue to next endpoint
                continue
            }
        }

        Logger.debug("[API] No media segments found for item \(itemId)")
        return []
    }

    // MARK: - Playback Reporting (Session)

    /// Signale le début de la lecture
    func reportPlaybackStart(itemId: String, userId: String) async {
        await reportSessionWithBody(
            endpoint: "Start",
            body: [
                "ItemId": itemId,
                "PlayMethod": "DirectStream",
            ]
        )
    }

    /// Signale la progression (à appeler régulièrement)
    func reportPlaybackProgress(
        itemId: String, userId: String, ticks: Int64, isPaused: Bool = false
    ) async {
        await reportSessionWithBody(
            endpoint: "Progress",
            body: [
                "ItemId": itemId,
                "PositionTicks": ticks,
                "IsPaused": isPaused,
                "PlayMethod": "DirectStream",
            ]
        )
    }

    /// Signale l'arrêt de la lecture
    func reportPlaybackStopped(itemId: String, userId: String, ticks: Int64) async {
        await reportSessionWithBody(
            endpoint: "Stopped",
            body: [
                "ItemId": itemId,
                "PositionTicks": ticks,
            ]
        )
    }

    /// Report session avec body JSON (requis par l'API Jellyfin)
    private func reportSessionWithBody(
        endpoint: String, body: [String: Any]
    ) async {
        guard !serverURL.isEmpty else {
            Logger.error("PlaybackReport: serverURL is empty!")
            return
        }

        // /Sessions/Playing OR /Sessions/Playing/Progress OR /Sessions/Playing/Stopped
        let basePath = endpoint == "Start" ? "/Sessions/Playing" : "/Sessions/Playing/\(endpoint)"

        guard let url = URL(string: "\(serverURL)\(basePath)") else {
            Logger.error("PlaybackReport: Invalid URL: \(serverURL)\(basePath)")
            return
        }

        var request = URLRequest(url: url)
        request.httpMethod = "POST"
        request.setValue(authorizationHeader(), forHTTPHeaderField: "X-Emby-Authorization")
        request.setValue("application/json", forHTTPHeaderField: "Content-Type")

        do {
            let jsonData = try JSONSerialization.data(withJSONObject: body)
            request.httpBody = jsonData

            Logger.network("PlaybackReport: \(endpoint) -> \(url)")
            Logger.debug("PlaybackReport Body: \(body)")

            let (data, response) = try await self.session.data(for: request)
            if let httpResponse = response as? HTTPURLResponse {
                Logger.debug("PlaybackReport Response: \(httpResponse.statusCode)")

                if httpResponse.statusCode == 204 || httpResponse.statusCode == 200 {
                    Logger.success("PlaybackReport \(endpoint) SUCCESS")
                } else {
                    // Log response body for debugging
                    if let responseBody = String(data: data, encoding: .utf8) {
                        Logger.error("PlaybackReport Error response: \(responseBody)")
                    }
                    Logger.error("Playback report failed with status: \(httpResponse.statusCode)")
                }
            }
        } catch {
            Logger.error("PlaybackReport Exception: \(error)")
            Logger.error("Failed to report playback \(endpoint): \(error)")
        }
    }

    // MARK: - Item State (Played/Favorite)

    /// Marque un item comme vu
    func markPlayed(itemId: String, userId: String) async throws {
        guard let url = URL(string: "\(serverURL)/Users/\(userId)/PlayedItems/\(itemId)") else {
            throw JellyfinAPIError.invalidServerURL
        }
        var request = URLRequest(url: url)
        request.httpMethod = "POST"
        request.setValue(authorizationHeader(), forHTTPHeaderField: "X-Emby-Authorization")

        let (_, response) = try await self.session.data(for: request)
        guard let httpResponse = response as? HTTPURLResponse, httpResponse.statusCode == 200 else {
            throw JellyfinAPIError.serverError(0)
        }
        Logger.success("Marked as played: \(itemId)")
    }

    /// Marque un item comme non vu
    func markUnplayed(itemId: String, userId: String) async throws {
        guard let url = URL(string: "\(serverURL)/Users/\(userId)/PlayedItems/\(itemId)") else {
            throw JellyfinAPIError.invalidServerURL
        }
        var request = URLRequest(url: url)
        request.httpMethod = "DELETE"
        request.setValue(authorizationHeader(), forHTTPHeaderField: "X-Emby-Authorization")

        let (_, response) = try await self.session.data(for: request)
        guard let httpResponse = response as? HTTPURLResponse, httpResponse.statusCode == 200 else {
            throw JellyfinAPIError.serverError(0)
        }
        Logger.success("Marked as unplayed: \(itemId)")
    }

    /// Ajoute un item aux favoris
    func addFavorite(itemId: String, userId: String) async throws {
        guard let url = URL(string: "\(serverURL)/Users/\(userId)/FavoriteItems/\(itemId)") else {
            throw JellyfinAPIError.invalidServerURL
        }
        var request = URLRequest(url: url)
        request.httpMethod = "POST"
        request.setValue(authorizationHeader(), forHTTPHeaderField: "X-Emby-Authorization")

        let (_, response) = try await self.session.data(for: request)
        guard let httpResponse = response as? HTTPURLResponse, httpResponse.statusCode == 200 else {
            throw JellyfinAPIError.serverError(0)
        }
        Logger.success("Added to favorites: \(itemId)")
    }

    /// Retire un item des favoris
    func removeFavorite(itemId: String, userId: String) async throws {
        guard let url = URL(string: "\(serverURL)/Users/\(userId)/FavoriteItems/\(itemId)") else {
            throw JellyfinAPIError.invalidServerURL
        }
        var request = URLRequest(url: url)
        request.httpMethod = "DELETE"
        request.setValue(authorizationHeader(), forHTTPHeaderField: "X-Emby-Authorization")

        let (_, response) = try await self.session.data(for: request)
        guard let httpResponse = response as? HTTPURLResponse, httpResponse.statusCode == 200 else {
            throw JellyfinAPIError.serverError(0)
        }
        Logger.success("Removed from favorites: \(itemId)")
    }

    // MARK: - Private Helpers

    /// Decode JSON truly off the actor using Task.detached
    /// This prevents blocking the actor during large payload parsing
    private func decodeOffMainThread<T: Decodable & Sendable>(_ type: T.Type, from data: Data)
        async throws -> T
    {
        // PERFORMANCE: Task.detached runs completely outside the actor's executor
        // This is important for large payloads (500+ items) to not block other actor operations
        try await Task.detached(priority: .userInitiated) {
            try JSONDecoder().decode(T.self, from: data)
        }.value
    }

    private func fetchItems(url: URL) async throws -> [JellyfinItem] {
        var request = URLRequest(url: url)
        request.httpMethod = "GET"
        request.setValue(authorizationHeader(), forHTTPHeaderField: "X-Emby-Authorization")

        do {
            let (data, response) = try await self.session.data(for: request)

            try Self.validate(response)

            // Decode off the main thread
            do {
                let response = try await decodeOffMainThread(ItemsResponse.self, from: data)
                Logger.debug("Fetched \(response.items.count) items")
                return response.items
            } catch {
                throw JellyfinAPIError.decodingError
            }

        } catch {
            throw error
        }
    }

    /// Fetch items pour les endpoints qui retournent un array direct (comme /Items/Latest)
    private func fetchItemsArray(url: URL) async throws -> [JellyfinItem] {
        var request = URLRequest(url: url)
        request.httpMethod = "GET"
        request.setValue(authorizationHeader(), forHTTPHeaderField: "X-Emby-Authorization")

        do {
            let (data, response) = try await self.session.data(for: request)

            try Self.validate(response)

            // Decode off the main thread - this endpoint returns a direct array
            do {
                let items = try await decodeOffMainThread([JellyfinItem].self, from: data)
                Logger.debug("Fetched \(items.count) items (array)")
                return items
            } catch {
                throw JellyfinAPIError.decodingError
            }

        } catch {
            throw error
        }
    }

    // MARK: - Helpers

    /// Traduit un code HTTP en erreur typée.
    ///
    /// Tout code non-200 devenait `.serverUnreachable`, 401 compris : une
    /// session expirée s'affichait donc « Serveur inaccessible », et l'app
    /// restait bloquée dans un faux mode hors ligne au lieu de proposer de se
    /// reconnecter.
    nonisolated static func validate(_ response: URLResponse) throws {
        guard let http = response as? HTTPURLResponse else {
            throw JellyfinAPIError.unknown("Réponse invalide")
        }

        switch http.statusCode {
        case 200...299:
            return
        case 401, 403:
            Logger.error("Session refusée par le serveur (HTTP \(http.statusCode))")
            throw JellyfinAPIError.invalidCredentials
        case 502, 503, 504:
            throw JellyfinAPIError.serverUnreachable
        default:
            throw JellyfinAPIError.serverError(http.statusCode)
        }
    }

    nonisolated private func authorizationHeaderBase() -> String {
        "MediaBrowser Client=\"\(clientName)\", Device=\"\(deviceName)\", DeviceId=\"\(deviceId)\", Version=\"\(clientVersion)\""
    }

    private func authorizationHeader() -> String {
        var header = authorizationHeaderBase()
        if let token = accessToken {
            header += ", Token=\"\(token)\""
        }
        return header
    }

    /// Normalise une URL de serveur Jellyfin — implémentation unique du projet (SEC-06).
    /// - Supprime les espaces et le slash final
    /// - Ajoute `https://` si aucun protocole n'est fourni, sauf pour `localhost`,
    ///   `*.local` et les adresses IPv4 privées, qui restent en `http://`
    static func normalizeServerURL(_ url: String) -> String {
        var normalized = url.trimmingCharacters(in: .whitespacesAndNewlines)

        // Supprimer les espaces internes (erreur de frappe courante)
        normalized = normalized.replacingOccurrences(of: " ", with: "")

        // Ajouter le schéma si absent
        if let schemeRange = normalized.range(of: "://") {
            let scheme = normalized[..<schemeRange.lowerBound].lowercased()
            normalized.replaceSubrange(..<schemeRange.lowerBound, with: scheme)
        } else {
            normalized = (isLocalHostname(normalized) ? "http://" : "https://") + normalized
        }

        // Supprimer les slashs finaux
        while normalized.hasSuffix("/") {
            normalized = String(normalized.dropLast())
        }

        return normalized
    }

    /// Reconnaît les destinations locales où Jellyfin peut utiliser HTTP.
    static func isLocalHostname(_ candidate: String) -> Bool {
        guard let parsed = URLComponents(string: "http://" + candidate),
            parsed.user == nil, parsed.password == nil,
            let host = parsed.host?.lowercased()
        else { return false }

        if host == "localhost" || host == "[::1]" || host == "::1" || host.hasSuffix(".local") {
            return true
        }
        let parts = host.split(separator: ".", omittingEmptySubsequences: false).compactMap {
            UInt8($0)
        }
        guard parts.count == 4 else { return false }
        let first = parts[0]
        let second = parts[1]
        return first == 10 || first == 127
            || (first == 192 && second == 168)
            || (first == 172 && (16...31).contains(second))
            || (first == 169 && second == 254)
    }

    static func isInsecureRemoteURL(_ url: String) -> Bool {
        guard url.lowercased().hasPrefix("http://") else { return false }
        return !isLocalHostname(String(url.dropFirst("http://".count)))
    }

    static func validatedServerURL(_ input: String) throws -> String {
        let normalized = normalizeServerURL(input)
        guard let components = URLComponents(string: normalized),
            let host = components.host, !host.isEmpty,
            components.scheme == "http" || components.scheme == "https",
            components.user == nil, components.password == nil,
            components.query == nil, components.fragment == nil,
            components.url != nil
        else { throw JellyfinAPIError.invalidServerURL }
        guard !isInsecureRemoteURL(normalized) else {
            throw JellyfinAPIError.networkError(
                String(localized: "Une adresse publique doit utiliser HTTPS."))
        }
        return normalized
    }

    // MARK: - Session

    /// Rejoue un jeton mémorisé (jamais un mot de passe) et vérifie qu'il est toujours valide.
    /// - Returns: l'utilisateur associé au jeton.
    /// - Throws: `.invalidCredentials` si le serveur a révoqué le jeton.
    func restoreSession(token: String, serverURL: String) async throws -> UserSessionDto {
        let normalizedURL = try Self.validatedServerURL(serverURL)

        guard let url = URL(string: "\(normalizedURL)/Users/Me") else {
            throw JellyfinAPIError.invalidServerURL
        }

        var request = URLRequest(url: url)
        request.httpMethod = "GET"
        request.timeoutInterval = 15
        request.setValue(
            authorizationHeaderBase() + ", Token=\"\(token)\"",
            forHTTPHeaderField: "X-Emby-Authorization")

        do {
            let (data, response) = try await self.session.data(for: request)
            guard let httpResponse = response as? HTTPURLResponse else {
                throw JellyfinAPIError.unknown("Invalid response")
            }

            switch httpResponse.statusCode {
            case 200:
                let user = try JSONDecoder().decode(UserSessionDto.self, from: data)
                KeychainManager.shared.save(
                    key: StorageKeys.Keychain.accessToken, value: token)
                ConfigManager.shared.update { config in
                    config.serverURL = normalizedURL
                    config.userId = user.id
                    config.username = user.name
                }
                Foundation.UserDefaults.standard.set(
                    user.id, forKey: StorageKeys.UserDefaults.userId)
                Logger.success("Session restaurée pour \(user.name)")
                return user
            case 401:
                throw JellyfinAPIError.invalidCredentials
            default:
                throw JellyfinAPIError.serverError(httpResponse.statusCode)
            }
        } catch let error as URLError {
            throw JellyfinAPIError.networkError(error.localizedDescription)
        } catch is DecodingError {
            throw JellyfinAPIError.decodingError
        }
    }

    // MARK: - Logout

    /// Révoque la session côté serveur puis efface le jeton local (SEC-04).
    func logout() async {
        let currentServer = self.serverURL
        let token = accessToken

        if let token, !token.isEmpty, !currentServer.isEmpty,
            let url = URL(string: "\(currentServer)/Sessions/Logout")
        {
            var request = URLRequest(url: url)
            request.httpMethod = "POST"
            request.timeoutInterval = 10
            request.setValue(
                authorizationHeaderBase() + ", Token=\"\(token)\"",
                forHTTPHeaderField: "X-Emby-Authorization")

            do {
                let (_, response) = try await self.session.data(for: request)
                let code = (response as? HTTPURLResponse)?.statusCode ?? 0
                Logger.info("Sessions/Logout → \(code)")
            } catch {
                // Le serveur peut être injoignable : on efface quand même localement.
                Logger.error("Sessions/Logout a échoué: \(error.localizedDescription)")
            }
        }

        clearLocalSession()
    }

    /// Efface le jeton courant et tous les jetons de profil mémorisés.
    nonisolated func clearLocalSession() {
        KeychainManager.shared.delete(key: StorageKeys.Keychain.accessToken)
        KeychainManager.shared.deleteAll(withPrefix: StorageKeys.Keychain.profileTokenPrefix)
        ConfigManager.shared.update { config in
            config.userId = nil
            config.username = nil
        }
        Foundation.UserDefaults.standard.removeObject(forKey: StorageKeys.UserDefaults.userId)
        Foundation.UserDefaults.standard.removeObject(forKey: StorageKeys.UserDefaults.username)
        Logger.info("Session locale effacée")
    }
}
