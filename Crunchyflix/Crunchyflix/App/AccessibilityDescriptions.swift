//
//  AccessibilityDescriptions.swift
//  Crunchyflix
//
//  Descriptions VoiceOver des éléments de bibliothèque (UI-03).
//
//  Les cartes n'annonçaient ni titre, ni type, ni état : une recherche
//  exhaustive dans Crunchyflix/Crunchyflix ne trouvait aucun
//  accessibilityLabel, accessibilityValue ni accessibilityElement.
//

import SwiftUI

extension JellyfinItem {

    /// « Cowboy Bebop, série, 1998, vu » — une phrase, dans l'ordre où on la lit.
    var accessibilityDescription: String {
        var parts: [String] = []

        if isEpisode, let series = seriesName {
            parts.append("\(series), \(name)")
        } else {
            parts.append(name)
        }

        switch type {
        case "Movie": parts.append("film")
        case "Series": parts.append("série")
        case "Episode": parts.append("épisode")
        default: break
        }

        if let year = productionYear {
            parts.append(String(year))
        }

        if userData?.played == true {
            parts.append("vu")
        } else if progressValue > 0 {
            parts.append("commencé, \(Int(progressValue * 100)) pour cent")
        }

        if userData?.isFavorite == true {
            parts.append("favori")
        }

        return parts.joined(separator: ", ")
    }
}

extension View {
    /// Regroupe une carte en un seul élément VoiceOver, correctement décrit.
    ///
    /// L'indice décrit ce que fait *réellement* le clic : les cartes de
    /// « Reprendre la lecture » et « À suivre » lancent l'épisode, elles
    /// n'ouvrent pas la fiche.
    func mediaCardAccessibility(
        _ item: JellyfinItem,
        hint: String = "Ouvre la fiche"
    ) -> some View {
        self
            .accessibilityElement(children: .combine)
            .accessibilityLabel(item.accessibilityDescription)
            .accessibilityAddTraits(.isButton)
            .accessibilityHint(hint)
    }
}
