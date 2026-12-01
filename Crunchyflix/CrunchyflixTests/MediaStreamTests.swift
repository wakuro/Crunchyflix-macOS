//
//  MediaStreamTests.swift
//  CrunchyflixTests
//
//  `resolutionLabel` ne regardait que la hauteur de l'image. Comme la hauteur
//  dépend du format (un 1080p en 2.40:1 ne fait que 804 px de haut), les fiches
//  affichaient « 720p » sur presque tout. Ces cas verrouillent le classement.
//

import Foundation
import Testing

@testable import Crunchyflix

@Suite("Définition d'un flux vidéo")
struct MediaStreamTests {

    private func videoStream(width: Int?, height: Int?) -> MediaStream {
        let json = """
            {
                "Index": 0,
                "Type": "Video",
                "Width": \(width.map(String.init) ?? "null"),
                "Height": \(height.map(String.init) ?? "null")
            }
            """
        return try! JSONDecoder().decode(MediaStream.self, from: Data(json.utf8))
    }

    @Test("Le 16:9 plein cadre est classé sur sa définition nominale")
    func fullFrame() {
        #expect(videoStream(width: 1920, height: 1080).resolutionLabel == "1080p")
        #expect(videoStream(width: 1280, height: 720).resolutionLabel == "720p")
        #expect(videoStream(width: 3840, height: 2160).resolutionLabel == "4K")
    }

    @Test("Un film en scope reste dans sa définition malgré sa faible hauteur")
    func wideAspectRatio() {
        // 2.40:1 — la hauteur seule renvoyait « 720p »
        #expect(videoStream(width: 1920, height: 804).resolutionLabel == "1080p")
        // 2.35:1 — la hauteur seule renvoyait « 720p »
        #expect(videoStream(width: 1920, height: 816).resolutionLabel == "1080p")
        // 4K en scope — la hauteur seule renvoyait « 1080p »
        #expect(videoStream(width: 3840, height: 1600).resolutionLabel == "4K")
    }

    @Test("La hauteur sert de repli quand la largeur manque")
    func heightFallback() {
        #expect(videoStream(width: nil, height: 1080).resolutionLabel == "1080p")
        #expect(videoStream(width: nil, height: 720).resolutionLabel == "720p")
    }

    @Test("Un flux sans dimensions n'invente pas de définition")
    func missingDimensions() {
        #expect(videoStream(width: nil, height: nil).resolutionLabel == nil)
        #expect(videoStream(width: 0, height: 0).resolutionLabel == nil)
    }

    @Test("La définition standard reste distinguée de la haute définition")
    func standardDefinition() {
        #expect(videoStream(width: 720, height: 576).resolutionLabel == "576p")
        #expect(videoStream(width: 640, height: 480).resolutionLabel == "480p")
    }
}
