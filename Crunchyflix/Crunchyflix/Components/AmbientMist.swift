//
//  AmbientMist.swift
//  Crunchyflix
//
//  Fond ambiant du skin « Obsidian Remote ».
//
//  Port de `designsystem/components/AmbientMist.kt` (Crunchyflix Mobile) : un
//  large dégradé radial posé derrière tout le contenu, teinté par la couleur
//  dominante de l'affiche visible. C'est la signature du design mobile — le
//  fond n'y est jamais un noir mort, il prend la couleur de ce qu'on regarde.
//
//  Côté Android la couleur sort de `androidx.palette` sur le bitmap Coil. Sur
//  macOS on passe par CoreImage : `CIAreaAverage` donne la moyenne de l'image,
//  qu'on resature pour éviter les gris ternes.
//

import AppKit
import CoreImage
import SwiftUI

// MARK: - Extraction de la couleur dominante

/// Cache mémoire des couleurs déjà calculées, par identifiant d'item.
///
/// Sans lui, chaque réapparition d'une vue relançait un téléchargement et un
/// passage CoreImage pour une couleur qui ne change jamais.
@MainActor
final class DominantColorCache {
    static let shared = DominantColorCache()

    private var colors: [String: Color] = [:]
    private var inFlight: Set<String> = []

    private init() {}

    func color(for itemId: String) -> Color? { colors[itemId] }

    /// Calcule la couleur dominante d'une image distante, une seule fois par item.
    func resolve(itemId: String, url: URL?) async -> Color? {
        if let existing = colors[itemId] { return existing }
        guard let url, !inFlight.contains(itemId) else { return colors[itemId] }

        inFlight.insert(itemId)
        defer { inFlight.remove(itemId) }

        guard let color = await Self.averageColor(of: url) else { return nil }
        colors[itemId] = color
        return color
    }

    /// Moyenne colorimétrique de l'image, remontée en saturation.
    private nonisolated static func averageColor(of url: URL) async -> Color? {
        guard let (data, _) = try? await URLSession.shared.data(from: url),
            let image = CIImage(data: data)
        else { return nil }

        let extent = image.extent
        guard extent.width > 0, extent.height > 0 else { return nil }

        guard
            let filter = CIFilter(
                name: "CIAreaAverage",
                parameters: [
                    kCIInputImageKey: image,
                    kCIInputExtentKey: CIVector(cgRect: extent),
                ]),
            let output = filter.outputImage
        else { return nil }

        var pixel = [UInt8](repeating: 0, count: 4)
        let context = CIContext(options: [.workingColorSpace: NSNull()])
        context.render(
            output,
            toBitmap: &pixel,
            rowBytes: 4,
            bounds: CGRect(x: 0, y: 0, width: 1, height: 1),
            format: .RGBA8,
            colorSpace: CGColorSpaceCreateDeviceRGB()
        )

        let red = Double(pixel[0]) / 255
        let green = Double(pixel[1]) / 255
        let blue = Double(pixel[2]) / 255

        // La moyenne d'une affiche tire vers le gris. On la resature pour que
        // la brume garde le caractère de l'image plutôt qu'un beige uniforme.
        return NSColor(red: red, green: green, blue: blue, alpha: 1)
            .saturated(minimum: 0.45, brightness: 0.55)
    }
}

extension NSColor {
    /// Remonte saturation et luminosité au minimum demandé.
    fileprivate func saturated(minimum saturationFloor: CGFloat, brightness floor: CGFloat) -> Color
    {
        guard let converted = usingColorSpace(.deviceRGB) else { return Color(nsColor: self) }

        var hue: CGFloat = 0
        var saturation: CGFloat = 0
        var brightness: CGFloat = 0
        var alpha: CGFloat = 0
        converted.getHue(&hue, saturation: &saturation, brightness: &brightness, alpha: &alpha)

        return Color(
            nsColor: NSColor(
                hue: hue,
                saturation: max(saturation, saturationFloor),
                brightness: max(brightness, floor),
                alpha: 1
            ))
    }
}

// MARK: - Sujet de la brume

/// L'item qui donne actuellement sa couleur au fond de l'application.
///
/// L'accueil publie ici l'affiche mise en avant par le carrousel ; le fond,
/// qui vit plus haut dans la hiérarchie, la lit. Sans ce relais il faudrait
/// faire remonter l'état du carrousel à travers toutes les vues intermédiaires.
@MainActor
@Observable
final class AmbientFocus {
    static let shared = AmbientFocus()

    var item: JellyfinItem?

    private init() {}
}

// MARK: - Vue

/// Brume ambiante : dégradé radial teinté, posé derrière le contenu.
struct AmbientMist: View {

    /// Item dont l'affiche donne la couleur. `nil` → brume neutre.
    let item: JellyfinItem?

    /// Opacité de la brume au centre.
    var intensity: Double = 0.28

    /// Position verticale du centre, en fraction de la hauteur.
    var verticalBias: Double = 0.16

    @State private var dominantColor: Color?

    var body: some View {
        GeometryReader { proxy in
            ZStack {
                ThemeManager.shared.palette.background

                RadialGradient(
                    colors: [
                        (dominantColor ?? ThemeManager.shared.accentColor).opacity(intensity),
                        .clear,
                    ],
                    center: UnitPoint(x: 0.5, y: verticalBias),
                    startRadius: 0,
                    endRadius: max(proxy.size.width, proxy.size.height) * 0.95
                )
                .motionAwareAnimation(.easeInOut(duration: 0.45), value: dominantColor)
            }
        }
        .ignoresSafeArea()
        .accessibilityHidden(true)
        .task(id: item?.id) { await loadDominantColor() }
    }

    private func loadDominantColor() async {
        guard let item else {
            dominantColor = nil
            return
        }

        if let cached = DominantColorCache.shared.color(for: item.id) {
            dominantColor = cached
            return
        }

        let url = JellyfinAPI.shared.getImageURL(
            itemId: item.bestPrimaryItemId,
            type: .primary,
            maxWidth: 200,
            quality: 70
        )
        dominantColor = await DominantColorCache.shared.resolve(itemId: item.id, url: url)
    }
}
