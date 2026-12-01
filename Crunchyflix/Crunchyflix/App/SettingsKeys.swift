//
//  SettingsKeys.swift
//  Crunchyflix
//
//  Clés de préférences de l'application.
//
//  Elles étaient déclarées au milieu de `SettingsView.swift`, mélangées aux
//  vues : le catalogue des réglages n'était lisible qu'en ouvrant l'écran qui
//  les affiche. Trois d'entre elles — `transcodingQuality`, `preferDirectPlay`
//  et `maxStreamingBitrate` — n'étaient d'ailleurs ni écrites ni lues nulle
//  part ; elles ont été retirées avec l'énumération `TranscodingQuality` qui
//  les accompagnait, puisque la lecture est toujours en Direct Stream.
//

import Foundation

enum SettingsKeys {

    // MARK: - Affichage

    static let hidePlayedInLatest = "settings_hidePlayedInLatest"
    static let hideFinishedInNextUp = "settings_hideFinishedInNextUp"

    // MARK: - Lecture

    static let defaultPlayer = "settings_defaultPlayer"
    static let defaultAudioLanguage = "settings_defaultAudioLanguage"
    static let defaultSubtitleLanguage = "settings_defaultSubtitleLanguage"
    static let rememberPlaybackPosition = "settings_rememberPlaybackPosition"
    static let skipIntroAutomatically = "settings_skipIntroAutomatically"
    static let defaultPlaybackSpeed = "settings_defaultPlaybackSpeed"
    static let autoPlayNextEpisode = "settings_autoPlayNextEpisode"
    static let showNextEpisodeOverlay = "settings_showNextEpisodeOverlay"

    /// Amplitude des sauts avant/arrière, en secondes.
    /// Était figée à 10 s dans `Constants.Player`.
    static let seekStepSeconds = "settings_seekStepSeconds"

    /// Délai avant que les contrôles du lecteur s'effacent, en secondes.
    static let controlsHideDelay = "settings_controlsHideDelay"

    /// Décodage matériel (VideoToolbox). Désactivable pour diagnostiquer
    /// un souci d'affichage sur certains fichiers.
    static let hardwareAcceleration = "settings_hardwareAcceleration"

    // MARK: - Sous-titres

    /// Taille de la police des sous-titres. Était figée à 40 dans mpv.
    static let subtitleFontSize = "settings_subtitleFontSize"

    // MARK: - Cache

    static let imageCacheEnabled = "settings_imageCacheEnabled"
    static let imageCacheSizeMB = "settings_imageCacheSizeMB"

    /// Toutes les clés de réglages, pour la remise à zéro.
    static let all: [String] = [
        hidePlayedInLatest, hideFinishedInNextUp,
        defaultPlayer, defaultAudioLanguage, defaultSubtitleLanguage,
        rememberPlaybackPosition, skipIntroAutomatically, defaultPlaybackSpeed,
        autoPlayNextEpisode, showNextEpisodeOverlay,
        seekStepSeconds, controlsHideDelay, hardwareAcceleration,
        subtitleFontSize,
        imageCacheEnabled, imageCacheSizeMB,
    ]
}
