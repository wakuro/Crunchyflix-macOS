//
//  JellyfinItemTests.swift
//  CrunchyflixTests
//
//  Décodage de JellyfinItem et calcul de progressValue — deux zones où des
//  bugs de l'audit auraient été attrapés automatiquement (ARC-07).
//

import Foundation
import Testing

@testable import Crunchyflix

@Suite("Décodage JellyfinItem")
struct JellyfinItemTests {

    private func decode(_ json: String) throws -> JellyfinItem {
        try JSONDecoder().decode(JellyfinItem.self, from: Data(json.utf8))
    }

    @Test("Les champs essentiels d'un film sont décodés")
    func decodesMovie() throws {
        let item = try decode(
            """
            {
                "Id": "abc123",
                "Name": "Perfect Blue",
                "Type": "Movie",
                "ProductionYear": 1997,
                "CommunityRating": 8.1
            }
            """)

        #expect(item.id == "abc123")
        #expect(item.name == "Perfect Blue")
        #expect(item.type == "Movie")
        #expect(item.productionYear == 1997)
        #expect(!item.isEpisode)
    }

    @Test("Un épisode expose sa série et son numéro")
    func decodesEpisode() throws {
        let item = try decode(
            """
            {
                "Id": "ep1",
                "Name": "Asteroid Blues",
                "Type": "Episode",
                "SeriesId": "serie1",
                "SeriesName": "Cowboy Bebop",
                "ParentIndexNumber": 1,
                "IndexNumber": 1
            }
            """)

        #expect(item.isEpisode)
        #expect(item.seriesId == "serie1")
        #expect(item.formattedEpisode == "S1:E1")
    }

    @Test("Les champs absents ne font pas échouer le décodage")
    func toleratesMissingFields() throws {
        let item = try decode(#"{"Id": "x", "Name": "Sans métadonnées", "Type": "Movie"}"#)

        #expect(item.productionYear == nil)
        #expect(item.userData == nil)
        #expect(item.progressValue == 0)
    }
}

@Suite("Progression de lecture")
struct ProgressValueTests {

    private func item(percentage: Double?, played: Bool = false) throws -> JellyfinItem {
        let userData: String
        if let percentage {
            userData = #""UserData": {"PlayedPercentage": \#(percentage), "Played": \#(played)}"#
        } else {
            userData = #""UserData": {"Played": \#(played)}"#
        }
        return try JSONDecoder().decode(
            JellyfinItem.self,
            from: Data(#"{"Id":"x","Name":"n","Type":"Movie",\#(userData)}"#.utf8))
    }

    @Test("Sans progression enregistrée, progressValue vaut 0")
    func zeroWithoutUserData() throws {
        #expect(try item(percentage: nil).progressValue == 0)
    }

    @Test("Le pourcentage serveur est ramené entre 0 et 1")
    func convertsPercentage() throws {
        #expect(try item(percentage: 45).progressValue == 0.45)
        #expect(try item(percentage: 100).progressValue == 1.0)
    }

    @Test("isInProgress exclut le tout début et la toute fin")
    func inProgressBounds() throws {
        #expect(try !item(percentage: 2).isInProgress)
        #expect(try item(percentage: 50).isInProgress)
        // Un titre à 95 % n'est plus « en cours » : c'est exactement la zone où
        // le lecteur doit marquer comme vu plutôt que garder une reprise (RFR-06)
        #expect(try !item(percentage: 95).isInProgress)
    }

    @Test("Un titre marqué vu par le serveur retombe à 0 de progression")
    func playedItemHasNoProgress() throws {
        // Jellyfin remet PlaybackPositionTicks à zéro quand il marque un titre
        // comme vu : c'est pourquoi une carte sans badge « vu » redevenait
        // identique à celle d'un film jamais lancé (RFR-04).
        let watched = try item(percentage: 0, played: true)
        #expect(watched.progressValue == 0)
        #expect(watched.userData?.played == true)
    }
}
