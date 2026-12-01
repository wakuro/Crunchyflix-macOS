//
//  AppNotifications.swift
//  Crunchyflix
//
//  Noms de notifications centralisés (RFR-03).
//
//  Trois chaînes magiques étaient dispersées dans le projet : « RefreshLibrary »
//  était postée sans aucun récepteur, « AppDidEnterBackground » et
//  « AppDidBecomeActive » également. Les déclarer ici rend l'absence de
//  récepteur visible et empêche une faute de frappe silencieuse.
//

import Foundation

extension Notification.Name {

    /// Le contenu affiché doit être rechargé silencieusement : un titre vient
    /// d'être marqué vu/non vu, ou une lecture vient de se terminer.
    static let refreshContent = Notification.Name("crunchyflix.refreshContent")

    /// Rechargement complet demandé par l'utilisateur (menu contextuel, ⌘R).
    static let refreshLibrary = Notification.Name("crunchyflix.refreshLibrary")

    /// La liste des favoris a changé.
    static let favoritesChanged = Notification.Name("crunchyflix.favoritesChanged")

    /// L'utilisateur a demandé les réglages (⌘,).
    static let openSettings = Notification.Name("crunchyflix.openSettings")

    /// L'utilisateur a demandé la recherche (⌘F).
    static let openSearch = Notification.Name("crunchyflix.openSearch")

    /// Cycle de vie de l'app.
    static let appDidEnterBackground = Notification.Name("crunchyflix.appDidEnterBackground")
    static let appDidBecomeActive = Notification.Name("crunchyflix.appDidBecomeActive")
}
