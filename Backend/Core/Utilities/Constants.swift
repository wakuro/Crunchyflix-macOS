//
//  Constants.swift
//  Crunchyflix
//
//  Constantes globales de l'application
//

import Foundation

public enum Constants {
    public enum App {
        public static let name = "Crunchyflix"
        public static let version = "1.0.0"
        public static let bundleId = "kuro-corp.Crunchyflix"
    }

    public enum API {
        public static let clientName = "Crunchyflix"

        /// Nom de la machine, résolu une seule fois au premier accès.
        public static let deviceName: String = Host.current().localizedName ?? "Mac"

        public static let clientVersion = Constants.App.version
    }

    // MARK: - Player
    /// Valeurs de lecture non configurables.
    ///
    /// L'amplitude des sauts et le délai de masquage des contrôles vivaient ici
    /// en dur ; ils sont devenus des réglages et se lisent maintenant dans
    /// `AppSettings`. Les garder ici en parallèle aurait laissé deux valeurs par
    /// défaut concurrentes pour un même comportement.
    public enum Player {
        public static let volumeStep: Float = 0.1
    }
}

// MARK: - Noms de cache

/// Noms partagés entre la configuration du cache (au lancement) et son nettoyage
/// (Réglages), pour que « Vider le cache » vise exactement le dossier créé par l'app.
public enum AppCacheNames {
    public static let imageDiskPath = "crunchyflix_images"
}
