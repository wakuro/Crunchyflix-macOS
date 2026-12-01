//
//  LibraryMapping.swift
//  Crunchyflix
//
//  Association onglet ↔ bibliothèque Jellyfin (BUG-10).
//
//  La détection reposait uniquement sur la présence du mot « anime » dans le
//  nom de la bibliothèque : « Animation », « Japanime » ou « Séries animées »
//  atterrissaient dans le mauvais onglet, ou dans aucun. L'utilisateur peut
//  désormais fixer explicitement la bibliothèque de chaque onglet dans les
//  Réglages ; l'heuristique par nom ne sert plus que de valeur par défaut.
//

import Foundation

enum LibraryMapping {

    /// Mots-clés reconnus comme « anime » dans un nom de bibliothèque.
    static let animeKeywords = ["anime", "animé", "animés", "animation", "japanime"]

    private static func defaultsKey(for type: LibraryType) -> String {
        "crunchyflix.libraryMapping.\(type.rawValue)"
    }

    /// Identifiant de bibliothèque épinglé pour un onglet, s'il y en a un.
    static func libraryId(for type: LibraryType) -> String? {
        let value = UserDefaults.standard.string(forKey: defaultsKey(for: type))
        return (value?.isEmpty == false) ? value : nil
    }

    /// Épingle une bibliothèque à un onglet. `nil` rétablit la détection automatique.
    static func setLibraryId(_ id: String?, for type: LibraryType) {
        let key = defaultsKey(for: type)
        if let id, !id.isEmpty {
            UserDefaults.standard.set(id, forKey: key)
        } else {
            UserDefaults.standard.removeObject(forKey: key)
        }
    }
}
