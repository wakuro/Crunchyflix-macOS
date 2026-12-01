//
//  ImageCacheConfiguration.swift
//  Crunchyflix
//
//  Application effective des réglages de cache image (UX-01).
//
//  « Cache des images » et « Taille du cache » étaient affichés mais jamais
//  lus : URLCache était configuré une fois au lancement avec 200 Mo en dur.
//

import Foundation
import Kingfisher

enum ImageCacheConfiguration {

    private static let memoryCapacity = 50 * 1024 * 1024  // 50 Mo

    /// Taille disque demandée par l'utilisateur, en octets. 0 si le cache est désactivé.
    private static var diskCapacity: Int {
        let enabled = UserDefaults.standard.object(forKey: SettingsKeys.imageCacheEnabled) as? Bool
        guard enabled ?? true else { return 0 }

        let megabytes = UserDefaults.standard.object(forKey: SettingsKeys.imageCacheSizeMB) as? Int
        return max(0, megabytes ?? 200) * 1024 * 1024
    }

    /// (Re)configure le cache image. Appelé au lancement et à chaque
    /// changement de réglage.
    ///
    /// Deux couches : `URLCache` pour les requêtes non-image, et le cache de
    /// Kingfisher, qui sert désormais toutes les affiches (PRF-01).
    static func apply() {
        let capacity = diskCapacity

        URLCache.shared = URLCache(
            memoryCapacity: capacity == 0 ? 0 : memoryCapacity,
            diskCapacity: capacity,
            diskPath: AppCacheNames.imageDiskPath
        )

        ImageCache.default.diskStorage.config.sizeLimit = UInt(capacity)
        ImageCache.default.diskStorage.config.expiration = .days(7)
        ImageCache.default.memoryStorage.config.totalCostLimit =
            capacity == 0 ? 0 : memoryCapacity

        if capacity == 0 {
            URLCache.shared.removeAllCachedResponses()
            ImageCache.default.clearMemoryCache()
            ImageCache.default.clearDiskCache()
            Logger.debug("[Cache] Cache image désactivé")
        } else {
            Logger.debug("[Cache] Cache image : \(capacity / 1024 / 1024) Mo sur disque")
        }
    }

    /// Vide les deux caches, sans toucher au reste du dossier Caches (SEC-10).
    static func clearAll() {
        URLCache.shared.removeAllCachedResponses()
        ImageCache.default.clearMemoryCache()
        ImageCache.default.clearDiskCache()
    }
}
