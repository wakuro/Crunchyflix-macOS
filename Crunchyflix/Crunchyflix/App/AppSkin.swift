//
//  AppSkin.swift
//  Crunchyflix
//
//  Les deux habillages de l'application, et la palette de chacun.
//
//  Jusqu'ici « Apparence » ne proposait qu'une couleur d'accent posée sur un
//  fond, des surfaces et des bordures figés dans `DesignSystem.swift`. Le skin
//  est le niveau au-dessus : il décide du fond, des surfaces, des bordures, des
//  rayons et des ombres — et chaque skin vient avec son propre jeu de couleurs
//  d'accent, celles qui ont été pensées pour lui.
//
//  « Obsidian Remote » est repris du *Spatial-Tactile Design System v1.0* de
//  Crunchyflix Mobile (`designsystem/theme/Color.kt` et
//  `designsystem/modifiers/SpatialModifiers.kt`) : palette sombre à sous-ton
//  rouge chaud, bordure en dégradé qui simule une lumière zénithale, et une
//  échelle d'élévation à double ombre.
//

import SwiftUI

// MARK: - Palette d'un skin

/// Les jetons visuels qu'un skin redéfinit.
struct SkinPalette: Sendable {

    /// Fond général de la fenêtre.
    let background: Color

    /// Base des cartes et panneaux, avant le flou.
    let surface: Color

    /// Surface plus haute dans l'axe Z : barres de navigation, feuilles.
    let elevatedSurface: Color

    /// Surface d'un élément interactif au repos.
    let interactiveSurface: Color

    /// Séparateurs et éléments désactivés.
    let divider: Color

    /// Opacité appliquée à `surface` par-dessus le flou natif.
    let surfaceOpacity: Double

    /// Bordure haute et basse des conteneurs.
    ///
    /// Sur « Cinéma » les deux valeurs sont égales : la bordure est uniforme.
    /// Sur « Obsidian Remote » le haut capte la lumière (15 %) et le bas reste
    /// dans l'ombre (3 %), ce qui donne du relief aux panneaux.
    let borderTopAlpha: Double
    let borderBottomAlpha: Double

    /// Rayons d'arrondi, par nature de conteneur.
    let cardCornerRadius: CGFloat
    let panelCornerRadius: CGFloat
    let mediaCornerRadius: CGFloat

    /// Opacité de l'ombre portée des conteneurs.
    let shadowOpacity: Double
    let shadowRadius: CGFloat
}

// MARK: - Skins

enum AppSkin: String, CaseIterable, Identifiable {
    case cinema = "cinema"
    case obsidian = "obsidian"

    var id: String { rawValue }

    var label: String {
        switch self {
        case .cinema: return "Cinéma"
        case .obsidian: return "Obsidian Remote"
        }
    }

    var summary: String {
        switch self {
        case .cinema:
            return "Noir neutre, verre dépoli, bordures uniformes. L'habillage d'origine."
        case .obsidian:
            return "Noir chaud à sous-ton rosé, bordures éclairées par le haut, relief marqué. Repris de l'app mobile."
        }
    }

    var icon: String {
        switch self {
        case .cinema: return "film"
        case .obsidian: return "square.stack.3d.up"
        }
    }

    var palette: SkinPalette {
        switch self {
        case .cinema:
            return SkinPalette(
                background: Color(hex: 0x121212),
                surface: Color(hex: 0x1E1E1E),
                elevatedSurface: Color(hex: 0x1E1E1E),
                interactiveSurface: Color.white.opacity(0.06),
                divider: Color.white.opacity(0.08),
                surfaceOpacity: 0.4,
                borderTopAlpha: 0.10,
                borderBottomAlpha: 0.10,
                cardCornerRadius: 16,
                panelCornerRadius: 12,
                mediaCornerRadius: 12,
                shadowOpacity: 0.30,
                shadowRadius: 10
            )

        case .obsidian:
            // Valeurs reprises telles quelles de `SpatialColors` (mobile).
            return SkinPalette(
                background: Color(hex: 0x0F0A0A),  // Obsidian
                surface: Color(hex: 0x1A1214),  // Graphite
                elevatedSurface: Color(hex: 0x281E20),  // Gunmetal
                interactiveSurface: Color(hex: 0x362A2E),  // Slate
                divider: Color(hex: 0x483A3D),  // Ash
                surfaceOpacity: 0.65,
                borderTopAlpha: 0.15,
                borderBottomAlpha: 0.03,
                cardCornerRadius: 20,
                panelCornerRadius: 16,
                mediaCornerRadius: 14,
                shadowOpacity: 0.23,
                shadowRadius: 16
            )
        }
    }

    /// Les accents proposés pour ce skin.
    var themes: [AppTheme] {
        switch self {
        case .cinema: return AppTheme.cinemaThemes
        case .obsidian: return AppTheme.obsidianThemes
        }
    }

    /// Accent retenu par défaut pour ce skin.
    var defaultTheme: AppTheme {
        themes[0]
    }

    static var preferred: AppSkin {
        let stored = UserDefaults.standard.string(forKey: "app_skin")
        return AppSkin(rawValue: stored ?? "") ?? .cinema
    }
}

// MARK: - Accent

/// Une couleur d'accent.
///
/// C'était une énumération de quinze cas figés. Les deux skins n'ayant ni le
/// même nombre d'accents ni les mêmes teintes — « Sakura » vaut #E0BFB8 côté
/// Cinéma et #FCBBDC côté Obsidian — une structure permet à chaque skin
/// d'apporter sa propre liste sans que l'une contamine l'autre.
struct AppTheme: Identifiable, Hashable, Sendable {

    /// Clé de persistance. Pour les accents « Cinéma » elle reprend
    /// exactement l'ancien `rawValue`, afin que le choix déjà enregistré
    /// par l'utilisateur soit toujours reconnu.
    let id: String
    let label: String
    let icon: String
    let accentColor: Color

    // MARK: Accents du skin Cinéma

    static let cinemaThemes: [AppTheme] = [
        AppTheme(id: "Sakura", label: "Sakura", icon: "🌸", accentColor: Color(hex: 0xE0BFB8)),
        AppTheme(id: "Océan", label: "Océan", icon: "🌊", accentColor: Color(hex: 0x64B4F6)),
        AppTheme(
            id: "Coucher de soleil", label: "Coucher de soleil", icon: "🌅",
            accentColor: Color(hex: 0xFF9864)),
        AppTheme(id: "Forêt", label: "Forêt", icon: "🌲", accentColor: Color(hex: 0x81C784)),
        AppTheme(id: "Lavande", label: "Lavande", icon: "💜", accentColor: Color(hex: 0xBA96DC)),
        AppTheme(id: "Braise", label: "Braise", icon: "🔥", accentColor: Color(hex: 0xEF5350)),
        AppTheme(id: "Or", label: "Or", icon: "✨", accentColor: Color(hex: 0xFFD764)),
        AppTheme(id: "Menthe", label: "Menthe", icon: "🍃", accentColor: Color(hex: 0x64DDC8)),
        AppTheme(id: "Mauve", label: "Mauve", icon: "☂️", accentColor: Color(hex: 0x887C87)),
        AppTheme(id: "Sauge", label: "Sauge", icon: "🌿", accentColor: Color(hex: 0x6E8B66)),
        AppTheme(id: "Abricot", label: "Abricot", icon: "🍑", accentColor: Color(hex: 0xFBA060)),
        AppTheme(id: "Sable", label: "Sable", icon: "🏜️", accentColor: Color(hex: 0xFADCC6)),
        AppTheme(id: "Galet", label: "Galet", icon: "🪨", accentColor: Color(hex: 0x76776E)),
        AppTheme(id: "Prune", label: "Prune", icon: "🍇", accentColor: Color(hex: 0x9B6982)),
        AppTheme(id: "Ardoise", label: "Ardoise", icon: "🌌", accentColor: Color(hex: 0x6F6F95)),
    ]

    // MARK: Accents du skin Obsidian Remote
    //
    // Les huit accents de `AppTheme` côté mobile, à l'identique. Les
    // identifiants sont préfixés : « Sakura » existe des deux côtés avec deux
    // teintes différentes, et un identifiant commun ferait basculer l'un sur
    // l'autre au changement de skin.

    static let obsidianThemes: [AppTheme] = [
        AppTheme(
            id: "obsidian.sakura", label: "Sakura", icon: "🌸", accentColor: Color(hex: 0xFCBBDC)),
        AppTheme(id: "obsidian.azur", label: "Azur", icon: "💎", accentColor: Color(hex: 0x89B4FA)),
        AppTheme(id: "obsidian.ambre", label: "Ambre", icon: "🥃", accentColor: Color(hex: 0xF9CB8C)),
        AppTheme(id: "obsidian.jade", label: "Jade", icon: "🌿", accentColor: Color(hex: 0xA6D189)),
        AppTheme(
            id: "obsidian.amethyste", label: "Améthyste", icon: "💜",
            accentColor: Color(hex: 0xCBA6F7)),
        AppTheme(
            id: "obsidian.corail", label: "Corail", icon: "🪸", accentColor: Color(hex: 0xF38BA8)),
        AppTheme(
            id: "obsidian.champagne", label: "Champagne", icon: "✨",
            accentColor: Color(hex: 0xE5C890)),
        AppTheme(
            id: "obsidian.opale", label: "Opale", icon: "🫧", accentColor: Color(hex: 0x94E2D5)),
    ]

    static func theme(id: String, in skin: AppSkin) -> AppTheme? {
        skin.themes.first { $0.id == id }
    }
}

// MARK: - Couleur hexadécimale

extension Color {
    /// Construit une couleur à partir d'un littéral hexadécimal (0xRRGGBB).
    init(hex: UInt32) {
        self.init(
            red: Double((hex >> 16) & 0xFF) / 255,
            green: Double((hex >> 8) & 0xFF) / 255,
            blue: Double(hex & 0xFF) / 255
        )
    }
}
