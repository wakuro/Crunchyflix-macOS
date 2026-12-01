//
//  AppSettings.swift
//  Crunchyflix
//
//  Lecture des préférences utilisateur depuis le code non-SwiftUI (UX-01).
//
//  Les quinze clés de `SettingsKeys` n'étaient lues nulle part en dehors de
//  `SettingsView` lui-même, où elles ne servaient qu'à déclarer les `@AppStorage`
//  des interrupteurs affichés : le lecteur, l'API et les vues les ignoraient
//  toutes. Ce type est le point de lecture qui manquait.
//

import Foundation

enum AppSettings {

    private static var defaults: UserDefaults { .standard }

    /// Lit un booléen en respectant la valeur par défaut de l'interface
    /// (`UserDefaults.bool` renvoie `false` pour une clé absente).
    private static func bool(_ key: String, default fallback: Bool) -> Bool {
        defaults.object(forKey: key) as? Bool ?? fallback
    }

    // MARK: - Lecture

    /// Codes ISO 639-2 de la langue audio préférée, dans l'ordre de priorité mpv.
    /// `nil` quand l'utilisateur a choisi « Aucune préférence ».
    static var audioLanguagePriority: String? {
        languagePriority(for: SettingsKeys.defaultAudioLanguage)
    }

    static var subtitleLanguagePriority: String? {
        languagePriority(for: SettingsKeys.defaultSubtitleLanguage)
    }

    /// Développe un code ISO en liste de synonymes acceptés par mpv,
    /// suivie de l'anglais en repli.
    private static func languagePriority(for key: String) -> String? {
        let code = defaults.string(forKey: key) ?? "fra"
        guard code != "und" else { return nil }

        let synonyms: [String: [String]] = [
            "fra": ["fr", "fre", "fra"],
            "eng": ["en", "eng"],
            "jpn": ["ja", "jpn"],
            "deu": ["de", "ger", "deu"],
            "spa": ["es", "spa"],
            "ita": ["it", "ita"],
            "por": ["pt", "por"],
            "kor": ["ko", "kor"],
            "zho": ["zh", "chi", "zho"],
        ]

        var priority = synonyms[code] ?? [code]
        // Repli anglais, sauf si c'est déjà la langue demandée
        if code != "eng" { priority += ["en", "eng"] }
        return priority.joined(separator: ",")
    }

    /// Vitesse de lecture appliquée au démarrage.
    static var defaultPlaybackSpeed: Float {
        let stored = defaults.object(forKey: SettingsKeys.defaultPlaybackSpeed) as? Double ?? 1.0
        return Float(max(0.25, min(4.0, stored)))
    }

    /// Reprendre à la position enregistrée plutôt que de repartir du début.
    static var resumePlayback: Bool {
        bool(SettingsKeys.rememberPlaybackPosition, default: true)
    }

    /// Enchaîner l'épisode suivant à la fin du décompte.
    static var autoPlayNextEpisode: Bool {
        bool(SettingsKeys.autoPlayNextEpisode, default: true)
    }

    /// Afficher l'aperçu de l'épisode suivant en fin de lecture.
    static var showNextEpisodeOverlay: Bool {
        bool(SettingsKeys.showNextEpisodeOverlay, default: true)
    }

    /// Passer automatiquement les génériques d'ouverture détectés.
    static var skipIntroAutomatically: Bool {
        bool(SettingsKeys.skipIntroAutomatically, default: false)
    }

    // MARK: - Affichage

    /// Masquer les titres déjà vus dans « Derniers ajouts ».
    ///
    /// Le filtre était codé en dur et toujours appliqué sur l'accueil, alors que
    /// l'interrupteur affichait « off » — donc « ne rien masquer » (UX-02).
    static var hideWatchedInLatest: Bool {
        bool(SettingsKeys.hidePlayedInLatest, default: false)
    }

    /// Masquer les séries entièrement vues dans « À suivre ».
    static var hideFinishedInNextUp: Bool {
        bool(SettingsKeys.hideFinishedInNextUp, default: true)
    }

    // MARK: - Lecteur

    /// Amplitude d'un saut avant/arrière, en secondes.
    ///
    /// La valeur était figée à 10 s dans `Constants.Player` : les flèches, les
    /// boutons du lecteur et les touches média sautaient tous de 10 s sans que
    /// l'utilisateur puisse y changer quoi que ce soit.
    static var seekStepSeconds: Double {
        let stored = defaults.object(forKey: SettingsKeys.seekStepSeconds) as? Double
        return clamp(stored ?? 10, min: 5, max: 60)
    }

    /// Délai d'inactivité avant que les contrôles du lecteur s'effacent.
    static var controlsHideDelay: Double {
        let stored = defaults.object(forKey: SettingsKeys.controlsHideDelay) as? Double
        return clamp(stored ?? 3, min: 1, max: 15)
    }

    /// Décodage matériel VideoToolbox.
    static var hardwareAcceleration: Bool {
        bool(SettingsKeys.hardwareAcceleration, default: true)
    }

    /// Taille de police des sous-titres passée à mpv (`sub-font-size`).
    static var subtitleFontSize: Int {
        let stored = defaults.object(forKey: SettingsKeys.subtitleFontSize) as? Int
        return Int(clamp(Double(stored ?? 40), min: 20, max: 80))
    }

    private static func clamp(_ value: Double, min lower: Double, max upper: Double) -> Double {
        Swift.max(lower, Swift.min(upper, value))
    }

    // MARK: - Remise à zéro

    /// Efface tous les réglages et rétablit les valeurs par défaut.
    ///
    /// Il n'existait aucun moyen de repartir d'une base saine : un réglage mal
    /// choisi — un moteur vidéo qui ne démarre pas, une langue absente de tous
    /// les fichiers — se corrigeait à la main, réglage par réglage.
    static func resetAll() {
        for key in SettingsKeys.all {
            defaults.removeObject(forKey: key)
        }
        Logger.info("[Réglages] Tous les réglages ont été réinitialisés")
    }
}
