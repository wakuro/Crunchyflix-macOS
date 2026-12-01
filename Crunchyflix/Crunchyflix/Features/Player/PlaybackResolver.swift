//
//  PlaybackResolver.swift
//  Crunchyflix
//
//  Résolution « quel média lancer quand on clique sur Lire » (BUG-02).
//
//  Cette logique existait en cinq copies quasi identiques d'une quarantaine de
//  lignes (HomeView ×2, LibraryView, MediaDetailView ×2), dont quatre lisaient
//  une clé UserDefaults inexistante et interrogeaient donc l'API avec un
//  userId vide.
//

import Foundation

/// Ce qu'il faut faire d'un item sur lequel l'utilisateur a cliqué « Lire ».
enum PlaybackTarget {
    /// Média directement lisible.
    case play(JellyfinItem)
    /// Rien de lisible n'a pu être déterminé : ouvrir la fiche.
    case openDetail(JellyfinItem)
}

enum PlaybackResolver {

    /// Détermine le média à lancer.
    ///
    /// - Films et épisodes : lecture directe.
    /// - Séries : « À suivre » (prochain épisode non vu), sinon le premier
    ///   épisode de la première saison, sinon la fiche.
    /// - Autres types : la fiche.
    static func resolve(_ item: JellyfinItem) async -> PlaybackTarget {
        switch item.type {
        case "Movie", "Episode":
            return .play(item)

        case "Series":
            return await resolveSeries(item)

        default:
            Logger.warning(
                "[PlaybackResolver] Type inconnu '\(item.type)' pour \(item.name), ouverture de la fiche"
            )
            return .openDetail(item)
        }
    }

    private static func resolveSeries(_ item: JellyfinItem) async -> PlaybackTarget {
        let userId = Session.userId
        let seriesId = item.seriesId ?? item.id

        guard !userId.isEmpty else {
            Logger.warning("[PlaybackResolver] Aucun utilisateur connecté")
            return .openDetail(item)
        }

        if let nextUp = try? await JellyfinAPI.shared.getNextUpForSeries(
            seriesId: seriesId, userId: userId)
        {
            Logger.debug("[PlaybackResolver] À suivre : \(nextUp.name)")
            return .play(nextUp)
        }

        // Pas de « À suivre » : série jamais commencée, ou entièrement vue.
        if let seasons = try? await JellyfinAPI.shared.getSeasons(
            seriesId: seriesId, userId: userId),
            let firstSeason = seasons.first,
            let episodes = try? await JellyfinAPI.shared.getEpisodes(
                seriesId: seriesId, seasonId: firstSeason.id, userId: userId),
            let firstEpisode = episodes.first
        {
            Logger.debug("[PlaybackResolver] Premier épisode : \(firstEpisode.name)")
            return .play(firstEpisode)
        }

        Logger.warning("[PlaybackResolver] Aucun épisode trouvé pour \(item.name)")
        return .openDetail(item)
    }
}
