//
//  Session.swift
//  Crunchyflix
//
//  Point d'accès unique à l'identité de la session (ARC-01).
//
//  Avant, `userId` existait en six implémentations : certaines lisaient
//  ConfigManager avec repli UserDefaults, d'autres UserDefaults seul, et quatre
//  sites lisaient une clé « jellyfin_userId » qui n'était écrite nulle part.
//  Toute lecture passe désormais par ici.
//

import Foundation

/// Identité de la session courante. Lecture seule : l'écriture appartient à
/// `JellyfinAPI.authenticate` / `restoreSession` / `clearLocalSession`.
enum Session {

    /// Identifiant Jellyfin de l'utilisateur connecté, chaîne vide si déconnecté.
    static var userId: String {
        ConfigManager.shared.userId
            ?? UserDefaults.standard.string(forKey: StorageKeys.UserDefaults.userId)
            ?? ""
    }

    /// URL normalisée du serveur, chaîne vide si aucun serveur n'est configuré.
    static var serverURL: String {
        ConfigManager.shared.serverURL
            ?? UserDefaults.standard.string(forKey: StorageKeys.UserDefaults.serverURL)
            ?? ""
    }

    /// Nom d'affichage de l'utilisateur connecté.
    static var username: String {
        ConfigManager.shared.username
            ?? UserDefaults.standard.string(forKey: StorageKeys.UserDefaults.username)
            ?? ""
    }

    /// `true` si un jeton est présent dans le Keychain et qu'un utilisateur est identifié.
    static var hasStoredSession: Bool {
        guard let token = KeychainManager.shared.get(key: StorageKeys.Keychain.accessToken)
        else { return false }
        return !token.isEmpty && !userId.isEmpty
    }
}
