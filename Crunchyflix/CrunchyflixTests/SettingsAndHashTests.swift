//
//  SettingsAndHashTests.swift
//  CrunchyflixTests
//
//  Deux régressions de l'audit, verrouillées par des tests :
//  les réglages qui ne pilotaient rien (UX-01) et le hachage instable (BUG-09).
//

import Foundation
import Testing

@testable import Crunchyflix

@Suite("Hachage stable", .serialized)
struct StableHashTests {

    @Test("Le même texte donne toujours la même valeur")
    func deterministic() {
        #expect("Kurapika".stableHash == "Kurapika".stableHash)
    }

    @Test("La valeur est fixée, donc stable d'un lancement à l'autre")
    func matchesKnownFNV1aValues() {
        // FNV-1a 32 bits, valeurs de référence : si elles changent, les couleurs
        // d'avatar changent aussi, et c'est exactement le bug qu'on corrige.
        #expect("".stableHash == 2_166_136_261)
        #expect("a".stableHash == 3_826_002_220)
    }

    @Test("Des textes différents donnent des valeurs différentes")
    func distinguishesInputs() {
        #expect("Kurapika".stableHash != "Kurapiko".stableHash)
    }

    @Test("La valeur reste positive, donc utilisable en index de tableau")
    func alwaysPositive() {
        for name in ["a", "Kurapika", "Séries animées", "🍥", String(repeating: "z", count: 500)] {
            #expect(name.stableHash >= 0)
        }
    }
}

@Suite("Préférences de lecture", .serialized)
struct AppSettingsTests {

    /// Restaure l'état des UserDefaults touchés par le test.
    private func withSetting<T>(
        _ key: String, _ value: Any?, _ body: () throws -> T
    ) rethrows -> T {
        let defaults = UserDefaults.standard
        let previous = defaults.object(forKey: key)
        defer {
            if let previous {
                defaults.set(previous, forKey: key)
            } else {
                defaults.removeObject(forKey: key)
            }
        }
        if let value {
            defaults.set(value, forKey: key)
        } else {
            defaults.removeObject(forKey: key)
        }
        return try body()
    }

    @Test("La langue audio se traduit en liste de priorité mpv")
    func audioLanguagePriority() {
        withSetting(SettingsKeys.defaultAudioLanguage, "jpn") {
            #expect(AppSettings.audioLanguagePriority == "ja,jpn,en,eng")
        }
        withSetting(SettingsKeys.defaultAudioLanguage, "fra") {
            #expect(AppSettings.audioLanguagePriority == "fr,fre,fra,en,eng")
        }
    }

    @Test("L'anglais ne se double pas lui-même en repli")
    func englishHasNoDuplicateFallback() {
        withSetting(SettingsKeys.defaultAudioLanguage, "eng") {
            #expect(AppSettings.audioLanguagePriority == "en,eng")
        }
    }

    @Test("« Aucune préférence » ne force aucune piste")
    func undefinedLanguageMeansNoPreference() {
        withSetting(SettingsKeys.defaultSubtitleLanguage, "und") {
            #expect(AppSettings.subtitleLanguagePriority == nil)
        }
    }

    @Test("Un interrupteur absent garde la valeur par défaut de l'interface")
    func missingKeyUsesUIDefault() {
        // UserDefaults.bool renvoie false pour une clé absente : c'est ce piège
        // qui rendait « Lecture automatique » silencieusement inactif (UX-01).
        withSetting(SettingsKeys.autoPlayNextEpisode, nil) {
            #expect(AppSettings.autoPlayNextEpisode == true)
        }
        withSetting(SettingsKeys.hidePlayedInLatest, nil) {
            #expect(AppSettings.hideWatchedInLatest == false)
        }
    }

    @Test("Un interrupteur explicitement désactivé est respecté")
    func explicitFalseIsHonoured() {
        withSetting(SettingsKeys.autoPlayNextEpisode, false) {
            #expect(AppSettings.autoPlayNextEpisode == false)
        }
    }

    @Test("La vitesse de lecture est bornée")
    func playbackSpeedIsClamped() {
        withSetting(SettingsKeys.defaultPlaybackSpeed, 99.0) {
            #expect(AppSettings.defaultPlaybackSpeed == 4.0)
        }
        withSetting(SettingsKeys.defaultPlaybackSpeed, 1.5) {
            #expect(AppSettings.defaultPlaybackSpeed == 1.5)
        }
    }
}
