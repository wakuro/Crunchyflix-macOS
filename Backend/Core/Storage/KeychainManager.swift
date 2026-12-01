//
//  KeychainManager.swift
//  Crunchyflix
//
//  Gestionnaire de stockage sécurisé via le Keychain macOS (data protection keychain)
//

import Foundation
import Security

// MARK: - Keychain Manager

/// Stockage des secrets (jeton d'accès, jetons de profil) dans le Keychain système.
///
/// Utilise le trousseau classique de macOS, et non le *data protection keychain* :
/// ce dernier exige l'entitlement `keychain-access-groups`, donc un profil de
/// provisionnement, et échoue sinon en `errSecMissingEntitlement` (-34018) —
/// c'est-à-dire qu'aucun secret ne peut être conservé du tout. Pour une app
/// sandboxée, le trousseau classique suffit : les items sont automatiquement
/// rattachés au conteneur de l'app, sans entitlement supplémentaire.
public final class KeychainManager: @unchecked Sendable {

    static let shared = KeychainManager()
    private let serviceName = Constants.App.bundleId

    private init() {}

    // MARK: - Requête de base

    private func baseQuery(for key: String) -> [String: Any] {
        [
            kSecClass as String: kSecClassGenericPassword,
            kSecAttrService as String: serviceName,
            kSecAttrAccount as String: key,
        ]
    }

    // MARK: - Save

    /// Écrit (ou remplace) un secret. Renvoie `false` si le Keychain a refusé l'opération.
    @discardableResult
    func save(key: String, value: String) -> Bool {
        guard let data = value.data(using: .utf8) else { return false }

        let query = baseQuery(for: key)
        let attributes: [String: Any] = [
            kSecValueData as String: data
        ]

        let updateStatus = SecItemUpdate(query as CFDictionary, attributes as CFDictionary)
        if updateStatus == errSecSuccess {
            Logger.debug("Keychain: mis à jour \(key)")
            return true
        }

        guard updateStatus == errSecItemNotFound else {
            Logger.error("Keychain: échec de mise à jour de \(key) (OSStatus \(updateStatus))")
            return false
        }

        var addQuery = query
        addQuery.merge(attributes) { _, new in new }
        let addStatus = SecItemAdd(addQuery as CFDictionary, nil)

        if addStatus == errSecSuccess {
            Logger.debug("Keychain: enregistré \(key)")
            return true
        }
        Logger.error("Keychain: échec d'écriture de \(key) (OSStatus \(addStatus))")
        return false
    }

    // MARK: - Get

    func get(key: String) -> String? {
        var query = baseQuery(for: key)
        query[kSecReturnData as String] = true
        query[kSecMatchLimit as String] = kSecMatchLimitOne

        var item: CFTypeRef?
        let status = SecItemCopyMatching(query as CFDictionary, &item)

        guard status == errSecSuccess else {
            if status != errSecItemNotFound {
                Logger.error("Keychain: échec de lecture de \(key) (OSStatus \(status))")
            }
            return nil
        }

        guard let data = item as? Data, let value = String(data: data, encoding: .utf8) else {
            return nil
        }
        return value
    }

    // MARK: - Delete

    func delete(key: String) {
        let status = SecItemDelete(baseQuery(for: key) as CFDictionary)
        if status != errSecSuccess && status != errSecItemNotFound {
            Logger.error("Keychain: échec de suppression de \(key) (OSStatus \(status))")
        }
    }

    /// Supprime tous les items de l'app portant un préfixe donné.
    /// Utilisé à la déconnexion pour purger les jetons de profil.
    func deleteAll(withPrefix prefix: String) {
        var query: [String: Any] = [
            kSecClass as String: kSecClassGenericPassword,
            kSecAttrService as String: serviceName,
            kSecMatchLimit as String: kSecMatchLimitAll,
        ]
        query[kSecReturnAttributes as String] = true

        var result: CFTypeRef?
        guard SecItemCopyMatching(query as CFDictionary, &result) == errSecSuccess,
            let items = result as? [[String: Any]]
        else {
            return
        }

        for item in items {
            guard let account = item[kSecAttrAccount as String] as? String,
                account.hasPrefix(prefix)
            else { continue }
            delete(key: account)
        }
    }

    // MARK: - Diagnostic

    /// Vérifie que le Keychain accepte réellement écriture, relecture et
    /// suppression. En DEBUG uniquement : un échec ici signifie que la session
    /// ne pourra jamais être conservée d'un lancement à l'autre.
    func selfTest() {
        let key = "crunchyflix.selftest"
        let value = UUID().uuidString

        let written = save(key: key, value: value)
        let readBack = get(key: key)
        delete(key: key)

        if written && readBack == value {
            Logger.info("Keychain: opérationnel (écriture + relecture OK)")
        } else {
            Logger.error(
                "Keychain: INDISPONIBLE — écriture \(written ? "OK" : "refusée"), "
                    + "relecture \(readBack == nil ? "vide" : "incohérente")")
        }
    }

    // MARK: - Migration

    /// Reprend les secrets laissés en clair par les versions précédentes
    /// (miroir base64 dans `UserDefaults`, jeton dans `config.json`).
    ///
    /// - Returns: `true` si le jeton hérité peut être retiré de `config.json`,
    ///   c'est-à-dire s'il est bien lisible depuis le Keychain **après**
    ///   écriture. Sans cette vérification, un refus du Keychain détruisait
    ///   silencieusement la seule copie du jeton et déconnectait l'utilisateur.
    @discardableResult
    func migrateLegacySecrets(legacyToken: String?) -> Bool {
        var legacyTokenIsSafeToDrop = false

        // 1. Jeton présent dans l'ancien config.json en clair
        if let legacyToken, !legacyToken.isEmpty {
            if get(key: StorageKeys.Keychain.accessToken) != nil {
                // Déjà migré lors d'un lancement précédent
                legacyTokenIsSafeToDrop = true
            } else {
                save(key: StorageKeys.Keychain.accessToken, value: legacyToken)
                // Relecture : le seul critère fiable, `save` pouvant échouer
                legacyTokenIsSafeToDrop =
                    get(key: StorageKeys.Keychain.accessToken) == legacyToken
                if legacyTokenIsSafeToDrop {
                    Logger.info("Migration: jeton d'accès déplacé vers le Keychain")
                } else {
                    Logger.error(
                        "Migration: le Keychain a refusé le jeton — il reste dans config.json")
                }
            }
        }

        // 2. Miroir base64 dans UserDefaults (toutes clés confondues)
        let defaults = Foundation.UserDefaults.standard
        let legacyPrefix = serviceName + "_"
        for (defaultsKey, value) in defaults.dictionaryRepresentation()
        where defaultsKey.hasPrefix(legacyPrefix) {
            let key = String(defaultsKey.dropFirst(legacyPrefix.count))

            // Les anciens mots de passe de profil ne sont pas migrés : ils ne
            // doivent plus exister nulle part (voir SEC-02). On les efface.
            guard !key.hasSuffix(".password") else {
                defaults.removeObject(forKey: defaultsKey)
                continue
            }

            guard let encoded = value as? String,
                let data = Data(base64Encoded: encoded),
                let secret = String(data: data, encoding: .utf8)
            else {
                defaults.removeObject(forKey: defaultsKey)
                continue
            }

            if get(key: key) == nil {
                save(key: key, value: secret)
            }

            // Même règle : on n'efface la copie en clair qu'une fois la copie
            // protégée relue avec succès.
            if get(key: key) == secret {
                defaults.removeObject(forKey: defaultsKey)
                Logger.info("Migration: \(key) déplacé vers le Keychain")
                if key == StorageKeys.Keychain.accessToken {
                    legacyTokenIsSafeToDrop = true
                }
            } else {
                Logger.error("Migration: le Keychain a refusé \(key) — copie héritée conservée")
            }
        }

        return legacyTokenIsSafeToDrop
    }
}

// MARK: - App Config & Stable Storage

public struct AppConfig: Codable, Sendable {
    public var serverURL: String?
    /// Hérité : les anciennes versions écrivaient le jeton ici, en clair.
    /// Conservé uniquement pour le décodage et la migration — jamais réécrit.
    public var accessToken: String?
    public var userId: String?
    public var username: String?
    public var deviceId: String?

    public init() {}
}

/// Configuration non secrète persistée en JSON dans Application Support.
///
/// Toutes les mutations passent par `update(_:)`, qui applique les changements
/// sous verrou puis déclenche **une seule** écriture disque, en tâche de fond.
public final class ConfigManager: @unchecked Sendable {
    public static let shared = ConfigManager()

    private let fileManager = FileManager.default
    private let configFolder: URL
    private let configFile: URL

    private var cachedConfig = AppConfig()
    private let lock = NSLock()
    private let ioQueue = DispatchQueue(label: "kuro-corp.Crunchyflix.ConfigIO")

    private init() {
        let appSupport = fileManager.urls(for: .applicationSupportDirectory, in: .userDomainMask)
            .first!
        configFolder = appSupport.appendingPathComponent("crunchyflix", isDirectory: true)
        configFile = configFolder.appendingPathComponent("config.json")

        setupFolder()
        loadConfig()
    }

    private func setupFolder() {
        if !fileManager.fileExists(atPath: configFolder.path) {
            try? fileManager.createDirectory(at: configFolder, withIntermediateDirectories: true)
        }
    }

    private func loadConfig() {
        guard fileManager.fileExists(atPath: configFile.path),
            let data = try? Data(contentsOf: configFile)
        else {
            return
        }

        do {
            cachedConfig = try JSONDecoder().decode(AppConfig.self, from: data)
            Logger.debug("ConfigManager: configuration chargée")
        } catch {
            Logger.error("ConfigManager: échec de chargement — \(error)")
        }

        // Le jeton n'a jamais rien à faire dans ce fichier. On ne le retire
        // qu'une fois qu'il est réellement relisible depuis le Keychain :
        // sinon on détruirait la seule copie existante.
        let legacyToken = cachedConfig.accessToken
        let canDropLegacyToken = KeychainManager.shared.migrateLegacySecrets(
            legacyToken: legacyToken)
        if legacyToken != nil && canDropLegacyToken {
            cachedConfig.accessToken = nil
            persist(cachedConfig)
        }
    }

    // MARK: - Mutation groupée

    /// Applique un lot de modifications et n'écrit le fichier qu'une fois.
    public func update(_ mutate: (inout AppConfig) -> Void) {
        lock.lock()
        mutate(&cachedConfig)
        let snapshot = cachedConfig
        lock.unlock()
        persist(snapshot)
    }

    private func read<T>(_ keyPath: KeyPath<AppConfig, T>) -> T {
        lock.lock()
        defer { lock.unlock() }
        return cachedConfig[keyPath: keyPath]
    }

    private func persist(_ config: AppConfig) {
        ioQueue.async { [configFile] in
            do {
                let encoder = JSONEncoder()
                encoder.outputFormatting = .prettyPrinted
                let data = try encoder.encode(config)
                try data.write(to: configFile, options: .atomic)
            } catch {
                Logger.error("ConfigManager: échec de sauvegarde — \(error)")
            }
        }
    }

    // MARK: - Accesseurs

    public var serverURL: String? {
        get { read(\.serverURL) }
        set { update { $0.serverURL = newValue } }
    }

    public var userId: String? {
        get { read(\.userId) }
        set { update { $0.userId = newValue } }
    }

    public var username: String? {
        get { read(\.username) }
        set { update { $0.username = newValue } }
    }

    public var deviceId: String? {
        get { read(\.deviceId) }
        set { update { $0.deviceId = newValue } }
    }
}
