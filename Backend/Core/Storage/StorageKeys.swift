//
//  StorageKeys.swift
//  Crunchyflix
//
//  Clés centralisées pour UserDefaults et Keychain
//  Évite les duplications et incohérences de clés
//

import Foundation

/// Clés centralisées pour le stockage persistant
public enum StorageKeys: Sendable {
    public enum UserDefaults {
        static public let serverURL = "crunchyflix.serverURL"
        static public let username = "crunchyflix.username"
        static public let userId = "crunchyflix.userId"
        static public let deviceUUID = "crunchyflix.device.uuid"
        static public let preferredAudioLanguage = "crunchyflix.preferredAudioLanguage"
        static public let preferredSubtitleLanguage = "crunchyflix.preferredSubtitleLanguage"
    }

    public enum Keychain {
        static public let accessToken = "crunchyflix.accessToken"

        /// Préfixe des jetons de session mémorisés par profil.
        /// On ne stocke jamais de mot de passe : seul le jeton Jellyfin est conservé.
        static public let profileTokenPrefix = "crunchyflix.profile."

        static public func profileToken(userId: String) -> String {
            "\(profileTokenPrefix)\(userId).token"
        }
    }
}
