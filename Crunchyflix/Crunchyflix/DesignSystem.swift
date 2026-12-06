//
//  DesignSystem.swift
//  Crunchyflix
//
//  Charte Graphique "Cinema Luxe" - macOS
//  Interface immersive OLED avec Glassmorphism sombre
//

import AppKit
import SwiftUI

// MARK: - Theme System
//
// `AppTheme` (les accents) et `AppSkin` (l'habillage complet) vivent désormais
// dans `App/AppSkin.swift`. Le gestionnaire ci-dessous garde la trace du skin
// actif *et* de l'accent choisi pour chacun des deux, pour qu'un aller-retour
// entre skins ne perde pas la couleur retenue de part et d'autre.

@MainActor
@Observable
class ThemeManager {
    static let shared = ThemeManager()

    private static let skinKey = "app_skin"

    /// Clé de l'accent, par skin.
    ///
    /// Le skin Cinéma conserve la clé historique `app_theme` : le choix déjà
    /// enregistré par l'utilisateur reste reconnu après la mise à jour.
    private static func themeKey(for skin: AppSkin) -> String {
        skin == .cinema ? "app_theme" : "app_theme_\(skin.rawValue)"
    }

    var currentSkin: AppSkin {
        didSet {
            UserDefaults.standard.set(currentSkin.rawValue, forKey: Self.skinKey)
            // Un accent appartient à un skin : en changeant d'habillage on
            // retrouve celui qui avait été retenu ici, pas celui d'en face.
            currentTheme = Self.storedTheme(for: currentSkin)
        }
    }

    var currentTheme: AppTheme {
        didSet {
            // Obsidian's legacy key is migration input, never write it on a skin switch.
            if currentSkin == .cinema {
                UserDefaults.standard.set(currentTheme.id, forKey: Self.themeKey(for: .cinema))
            }
        }
    }

    /// Jetons visuels du skin actif.
    let obsidian = ObsidianPreferences()
    var systemScheme: ColorScheme = .dark
    var increasedContrast = false
    var reducedTransparency = false
    var obsidianScheme: ColorScheme { obsidian.mode.resolve(systemScheme) }
    var obsidianFamily: ObsidianFamily { obsidian.family(obsidianScheme) }
    var effectiveContrast: Double { increasedContrast ? 150 : obsidian.contrast }
    var tokens: ObsidianTokens { obsidianFamily.tokens(obsidianScheme, contrast: effectiveContrast) }
    var palette: SkinPalette {
        let geometry = currentSkin.palette
        guard currentSkin == .obsidian else { return geometry }
        let t = tokens
        return SkinPalette(background: Color(hex: t.background), surface: Color(hex: t.surface),
                           elevatedSurface: Color(hex: t.elevated), interactiveSurface: Color(hex: t.interactive),
                           divider: Color(hex: t.divider), surfaceOpacity: reducedTransparency ? 1 : obsidian.glass / 100,
                           borderTopAlpha: effectiveContrast / 400, borderBottomAlpha: effectiveContrast / 950,
                           cardCornerRadius: geometry.cardCornerRadius, panelCornerRadius: geometry.panelCornerRadius,
                           mediaCornerRadius: geometry.mediaCornerRadius, shadowOpacity: geometry.shadowOpacity,
                           shadowRadius: geometry.shadowRadius)
    }

    var accentColor: Color { currentSkin == .obsidian ? Color(hex: tokens.accent) : currentTheme.accentColor }
    /// A media overlay always sits on dark artwork/scrim, not on the interface background.
    var mediaAccent: Color { currentSkin == .obsidian ? obsidianFamily.highlight : accentColor }

    private static func storedTheme(for skin: AppSkin) -> AppTheme {
        let stored = UserDefaults.standard.string(forKey: themeKey(for: skin)) ?? ""
        return AppTheme.theme(id: stored, in: skin) ?? skin.defaultTheme
    }

    private init() {
        let skin = AppSkin.preferred
        self.currentSkin = skin
        self.currentTheme = Self.storedTheme(for: skin)
    }

    /// Rétablit l'habillage et l'accent d'origine.
    func reset() {
        currentSkin = .cinema
        currentTheme = AppSkin.cinema.defaultTheme
    }
}

// MARK: - Color Palette

extension Color {

    // MARK: - Brand Colors (Accent) - Dynamic
    /// Rose Poudré #E0BFB8 - Couleur accent par défaut
    static let rosePoudre = Color(red: 224 / 255, green: 191 / 255, blue: 184 / 255)

    // MARK: - Backgrounds
    //
    // Ces trois jetons étaient des constantes : le fond et les surfaces de
    // l'app ne pouvaient pas changer avec l'habillage. Ils lisent maintenant la
    // palette du skin actif, ce qui suffit à propager le changement aux
    // quarante-neuf endroits qui les utilisent déjà.

    /// Fond général de la fenêtre.
    @MainActor static var cinemaBlack: Color {
        ThemeManager.shared.palette.background
    }

    /// Base des panneaux, avant le flou natif.
    @MainActor static var glassSurface: Color {
        ThemeManager.shared.palette.surface
    }

    /// Surface plus haute dans l'axe Z : barres, feuilles.
    @MainActor static var elevatedSurface: Color {
        ThemeManager.shared.palette.elevatedSurface
    }

    /// Séparateurs et éléments désactivés.
    @MainActor static var skinDivider: Color {
        ThemeManager.shared.palette.divider
    }

    // MARK: - Semantic Aliases (Dynamic)
    // Ces accesseurs sont lus depuis des corps de vue, donc sur le MainActor —
    // comme ThemeManager (ARC-03).
    @MainActor static var appAccent: Color {
        ThemeManager.shared.accentColor
    }
    @MainActor static var appBackground: Color { cinemaBlack }
    @MainActor static var tintColor: Color {
        ThemeManager.shared.accentColor
    }

    // MARK: - Text Colors
    /// Text Primary - #FFFFFF 100%
    @MainActor static var textPrimary: Color {
        let t = ThemeManager.shared
        return t.currentSkin == .obsidian ? Color(hex: t.tokens.primary) : .white
    }

    @MainActor static var textSecondary: Color {
        let t = ThemeManager.shared
        return t.currentSkin == .obsidian ? Color(hex: t.tokens.secondary) : Color(red: 235/255, green: 235/255, blue: 245/255).opacity(0.6)
    }

    @MainActor static var textTertiary: Color {
        let t = ThemeManager.shared
        return t.currentSkin == .obsidian ? Color(hex: t.tokens.tertiary) : Color(red: 235/255, green: 235/255, blue: 245/255).opacity(0.55)
    }
    @MainActor static var mediaAccent: Color { ThemeManager.shared.mediaAccent }
    @MainActor static var playerAccent: Color { ThemeManager.shared.currentTheme.accentColor }

    // MARK: - Statuts
    /// Avertissement — ambre lisible sur fond sombre (~7,7:1)
    static let warningAmber = Color(red: 245 / 255, green: 190 / 255, blue: 90 / 255)

    /// Succès / contenu déjà vu — vert lisible sur fond sombre
    static let successGreen = Color(red: 110 / 255, green: 205 / 255, blue: 130 / 255)
}

// MARK: - Cinema Glass Modifier (Glassmorphism)

struct CinemaGlassModifier: ViewModifier {
    /// `nil` → le rayon du skin actif. Un appelant qui impose une valeur la garde.
    var cornerRadius: CGFloat?
    var addShadow: Bool = true

    func body(content: Content) -> some View {
        let theme = ThemeManager.shared
        let palette = theme.palette
        let radius = cornerRadius ?? palette.panelCornerRadius
        let edge: Color = theme.currentSkin == .obsidian && theme.obsidianScheme == .light ? .black : .white

        return
            content
            .background {
                if ThemeManager.shared.currentSkin == .obsidian {
                    ObsidianGlassBackground()
                } else {
                    Rectangle().fill(.ultraThinMaterial)
                        .background(palette.surface.opacity(palette.surfaceOpacity))
                }
            }
            .cornerRadius(radius)
            .overlay(
                // Bordure du skin. Sur « Obsidian Remote » elle est dégradée —
                // claire en haut, sombre en bas — pour simuler une lumière
                // zénithale ; sur « Cinéma » les deux extrémités sont égales,
                // ce qui redonne exactement la bordure uniforme d'origine.
                RoundedRectangle(cornerRadius: radius)
                    .stroke(
                        LinearGradient(
                            colors: [
                                edge.opacity(palette.borderTopAlpha),
                                edge.opacity(palette.borderBottomAlpha),
                            ],
                            startPoint: .top,
                            endPoint: .bottom
                        ),
                        lineWidth: 1
                    )
            )
            .shadow(
                color: addShadow ? .black.opacity(palette.shadowOpacity) : .clear,
                radius: addShadow ? palette.shadowRadius : 0,
                x: 0,
                y: 5
            )
    }
}

extension View {
    /// Style verre du skin actif.
    ///
    /// `radius: nil` — le défaut — laisse le skin décider : 12 pt sur Cinéma,
    /// 16 pt sur Obsidian Remote. Les appelants qui imposaient une valeur la
    /// conservent.
    func cinemaGlassStyle(radius: CGFloat? = nil, shadow: Bool = true) -> some View {
        self.modifier(CinemaGlassModifier(cornerRadius: radius, addShadow: shadow))
    }

    /// Alias pour compatibilité
    func glassPanel(cornerRadius: CGFloat? = nil) -> some View {
        self.cinemaGlassStyle(radius: cornerRadius)
    }

    /// Carte : rayon plus généreux que celui d'un panneau.
    @MainActor func glassCard() -> some View {
        self.cinemaGlassStyle(radius: ThemeManager.shared.palette.cardCornerRadius)
    }
}

// MARK: - Cinema Background View

struct CinemaBackgroundView: View {
    var body: some View {
        Color.cinemaBlack
            .ignoresSafeArea()
    }
}

// Alias pour compatibilité
typealias VisionBackgroundView = CinemaBackgroundView

// MARK: - Button Styles

/// Anneau de focus clavier commun à tous les styles du design system.
///
/// `.focusEffectDisabled()` était appliqué au lecteur et à la fiche sans rien
/// mettre à la place ; combiné aux dizaines de `.buttonStyle(.plain)`, qui n'ont
/// aucune apparence de focus par défaut, la navigation au clavier était
/// entièrement invisible (UI-09).
private struct FocusRing: ViewModifier {
    let isFocused: Bool
    var cornerRadius: CGFloat = 8

    func body(content: Content) -> some View {
        content.overlay(
            RoundedRectangle(cornerRadius: cornerRadius)
                .stroke(Color.appAccent, lineWidth: 2)
                .padding(-2)
                .opacity(isFocused ? 1 : 0)
        )
    }
}

extension View {
    /// Affiche l'anneau de focus du design system quand la vue a le focus clavier.
    func cinemaFocusRing(_ isFocused: Bool, cornerRadius: CGFloat = 8) -> some View {
        modifier(FocusRing(isFocused: isFocused, cornerRadius: cornerRadius))
    }

    /// Curseur « main pointeur » sur un élément cliquable.
    ///
    /// Dans les deux branches, la pile de curseurs reste équilibrée — c'est tout
    /// l'intérêt par rapport à `NSCursor.push()` / `.pop()`, qui laissait le
    /// curseur bloqué quand la vue disparaissait pendant le survol (BUG-08).
    func linkPointer() -> some View {
        modifier(LinkPointerStyle())
    }
}

private struct LinkPointerStyle: ViewModifier {
    func body(content: Content) -> some View {
        if #available(macOS 15.0, *) {
            content.pointerStyle(.link)
        } else {
            content.onContinuousHover { phase in
                switch phase {
                case .active: NSCursor.pointingHand.set()
                case .ended: NSCursor.arrow.set()
                }
            }
        }
    }
}

/// Bouton principal avec couleur accent (Rose Poudré)
struct CinemaPrimaryButtonStyle: ButtonStyle {
    var fullWidth: Bool = false
    @FocusState private var isFocused: Bool

    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .font(.clashDisplay(.semibold, size: 14))
            .foregroundColor(Color.cinemaBlack)
            .padding(.horizontal, 24)
            .padding(.vertical, 12)
            .frame(maxWidth: fullWidth ? .infinity : nil)
            .background(Color.appAccent)
            .cornerRadius(8)
            .cinemaFocusRing(isFocused)
            .opacity(configuration.isPressed ? 0.85 : 1.0)
            .scaleEffect(configuration.isPressed ? 0.98 : 1.0)
            .animation(.easeOut(duration: 0.15), value: configuration.isPressed)
            .focusable()
            .focused($isFocused)
    }
}

/// Bouton secondaire avec glassmorphism
struct CinemaSecondaryButtonStyle: ButtonStyle {
    var fullWidth: Bool = false
    @FocusState private var isFocused: Bool

    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .font(.clashDisplay(.medium, size: 14))
            .foregroundColor(.textPrimary)
            .padding(.horizontal, 24)
            .padding(.vertical, 12)
            .frame(maxWidth: fullWidth ? .infinity : nil)
            .background(.ultraThinMaterial)
            .background(Color.glassSurface.opacity(0.3))
            .cornerRadius(8)
            .overlay(
                RoundedRectangle(cornerRadius: 8)
                    .stroke(.white.opacity(0.15), lineWidth: 1)
            )
            .cinemaFocusRing(isFocused)
            .opacity(configuration.isPressed ? 0.85 : 1.0)
            .scaleEffect(configuration.isPressed ? 0.98 : 1.0)
            .animation(.easeOut(duration: 0.15), value: configuration.isPressed)
            .focusable()
            .focused($isFocused)
    }
}

/// Bouton destructif — les actions irréversibles (déconnexion, suppression)
/// étaient jusqu'ici stylées à la main, chacune à sa façon (UI-06).
struct CinemaDestructiveButtonStyle: ButtonStyle {
    var fullWidth: Bool = false
    @FocusState private var isFocused: Bool

    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .font(.clashDisplay(.semibold, size: 14))
            .foregroundColor(.white)
            .padding(.horizontal, 24)
            .padding(.vertical, 12)
            .frame(maxWidth: fullWidth ? .infinity : nil)
            .background(Color(red: 176 / 255, green: 42 / 255, blue: 55 / 255))
            .cornerRadius(8)
            .cinemaFocusRing(isFocused)
            .opacity(configuration.isPressed ? 0.85 : 1.0)
            .scaleEffect(configuration.isPressed ? 0.98 : 1.0)
            .animation(.easeOut(duration: 0.15), value: configuration.isPressed)
            .focusable()
            .focused($isFocused)
    }
}

/// Bouton discret — texte seul sur fond transparent (UI-06).
struct CinemaQuietButtonStyle: ButtonStyle {
    @FocusState private var isFocused: Bool

    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .font(.clashDisplay(.medium, size: 14))
            .foregroundColor(.textSecondary)
            .padding(.horizontal, 14)
            .padding(.vertical, 8)
            .background(
                RoundedRectangle(cornerRadius: 8)
                    .fill(Color.white.opacity(configuration.isPressed ? 0.12 : 0.06))
            )
            .cinemaFocusRing(isFocused)
            .animation(.easeOut(duration: 0.15), value: configuration.isPressed)
            .focusable()
            .focused($isFocused)
    }
}

/// Bouton icône seule — taille de cible constante et focus visible (UI-06, UI-09).
struct CinemaIconButtonStyle: ButtonStyle {
    var dimension: CGFloat = 32
    @FocusState private var isFocused: Bool

    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .foregroundColor(.textSecondary)
            .frame(width: dimension, height: dimension)
            .background(
                Circle()
                    .fill(Color.white.opacity(configuration.isPressed ? 0.15 : 0.06))
            )
            .cinemaFocusRing(isFocused, cornerRadius: dimension / 2)
            .contentShape(Circle())
            .animation(.easeOut(duration: 0.15), value: configuration.isPressed)
            .focusable()
            .focused($isFocused)
    }
}

/// Bouton avec effet néon subtil (glow)
struct CinemaGlowButtonStyle: ButtonStyle {
    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .font(.clashDisplay(.semibold, size: 14))
            .foregroundColor(Color.cinemaBlack)
            .padding(.horizontal, 24)
            .padding(.vertical, 12)
            .background(Color.appAccent)
            .cornerRadius(8)
            .shadow(color: Color.appAccent.opacity(configuration.isPressed ? 0.2 : 0.4), radius: 15)
            .opacity(configuration.isPressed ? 0.9 : 1.0)
            .scaleEffect(configuration.isPressed ? 0.98 : 1.0)
            .animation(.easeOut(duration: 0.15), value: configuration.isPressed)
    }
}

extension ButtonStyle where Self == CinemaPrimaryButtonStyle {
    static var cinemaPrimary: CinemaPrimaryButtonStyle { .init() }
    static var visionPrimary: CinemaPrimaryButtonStyle { .init() }  // Alias
}

extension ButtonStyle where Self == CinemaSecondaryButtonStyle {
    static var cinemaSecondary: CinemaSecondaryButtonStyle { .init() }
    static var visionSecondary: CinemaSecondaryButtonStyle { .init() }  // Alias
}

extension ButtonStyle where Self == CinemaGlowButtonStyle {
    static var cinemaGlow: CinemaGlowButtonStyle { .init() }
}

extension ButtonStyle where Self == CinemaDestructiveButtonStyle {
    static var cinemaDestructive: CinemaDestructiveButtonStyle { .init() }
}

extension ButtonStyle where Self == CinemaQuietButtonStyle {
    static var cinemaQuiet: CinemaQuietButtonStyle { .init() }
}

extension ButtonStyle where Self == CinemaIconButtonStyle {
    static var cinemaIcon: CinemaIconButtonStyle { .init() }
}

// MARK: - Typography

extension Font {
    /// Display Large - Titres majeurs (Bold, 48pt)
    static let displayLarge = Font.system(.largeTitle, weight: .bold)

    /// Display Medium - Titres de sections (Semibold, 32pt)
    static let displayMedium = Font.system(.title, weight: .semibold)

    /// Display Small - Sous-titres importants (Medium, 24pt)
    static let displaySmall = Font.system(.title2, weight: .medium)

    /// Headline - Titres de cartes (Semibold, 20pt)
    static let headline = Font.system(.title3, weight: .semibold)

    /// Subheadline - Titres secondaires (Medium, 18pt)
    static let subheadline = Font.system(.title3, weight: .medium)

    /// Body - Texte courant (Regular, 16pt)
    static let bodyText = Font.system(.body, weight: .regular)

    /// Body Medium - Texte courant accentué (Medium, 16pt)
    static let bodyMedium = Font.system(.body, weight: .medium)

    /// Caption - Métadonnées (Regular, 14pt)
    static let caption = Font.system(.footnote, weight: .regular)

    /// Caption Medium - Métadonnées accentuées (Medium, 14pt)
    static let captionMedium = Font.system(.footnote, weight: .medium)

    /// Small Caption - Petits textes (Light, 12pt)
    static let smallCaption = Font.system(.caption2, weight: .light)

    /// Label - Labels UI (Medium, 13pt)
    static let label = Font.system(.caption, weight: .medium)

    /// Choisit un style système qui suit le réglage de taille de texte.
    static func clashDisplay(_ weight: ClashDisplayWeight, size: CGFloat) -> Font {
        Font.system(textStyle(forSize: size), weight: weight.systemWeight)
    }

    /// Style Dynamic Type de référence le plus proche d'une taille en points.
    static func textStyle(forSize size: CGFloat) -> Font.TextStyle {
        switch size {
        case ..<12: return .caption2
        case ..<13: return .caption
        case ..<15: return .footnote
        case ..<16: return .subheadline
        case ..<18: return .body
        case ..<21: return .title3
        case ..<28: return .title2
        case ..<36: return .title
        default: return .largeTitle
        }
    }
}

enum ClashDisplayWeight {
    case extralight, light, regular, medium, semibold, bold

    var systemWeight: Font.Weight {
        switch self {
        case .extralight: return .ultraLight
        case .light: return .light
        case .regular: return .regular
        case .medium: return .medium
        case .semibold: return .semibold
        case .bold: return .bold
        }
    }
}

// MARK: - Image Overlay Modifier

struct CinemaImageOverlayModifier: ViewModifier {
    var opacity: Double = 0.7
    var cornerRadius: CGFloat = 12

    func body(content: Content) -> some View {
        content
            .overlay(
                LinearGradient(
                    colors: [
                        Color.black.opacity(0),
                        Color.black.opacity(opacity),
                    ],
                    startPoint: .top,
                    endPoint: .bottom
                )
            )
            .cornerRadius(cornerRadius)
    }
}

extension View {
    /// Overlay sombre pour les images de fond (meilleure lisibilité)
    func cinemaImageOverlay(opacity: Double = 0.7, radius: CGFloat = 12) -> some View {
        self.modifier(CinemaImageOverlayModifier(opacity: opacity, cornerRadius: radius))
    }
}

// MARK: - Hover Effect Modifier

struct CinemaHoverModifier: ViewModifier {
    @State private var isHovered = false
    var scaleEffect: CGFloat = 1.03
    var glowColor: Color = .appAccent
    var addGlow: Bool = false

    func body(content: Content) -> some View {
        content
            .scaleEffect(isHovered ? scaleEffect : 1.0)
            .shadow(
                color: addGlow && isHovered ? glowColor.opacity(0.3) : .clear,
                radius: 15
            )
            .animation(.spring(response: 0.3, dampingFraction: 0.7), value: isHovered)
            .onHover { hovering in
                isHovered = hovering
            }
    }
}

extension View {
    /// Effet de survol avec scale et glow optionnel
    func cinemaHoverEffect(scale: CGFloat = 1.03, glow: Bool = false) -> some View {
        self.modifier(CinemaHoverModifier(scaleEffect: scale, addGlow: glow))
    }

    /// Alias pour compatibilité
    func hoverScale(_ scale: CGFloat = 1.03) -> some View {
        self.cinemaHoverEffect(scale: scale)
    }
}

// MARK: - Progress Bar Style

struct CinemaProgressBar: View {
    var progress: Double
    var height: CGFloat = 4
    var showGlow: Bool = true

    var body: some View {
        GeometryReader { geo in
            ZStack(alignment: .leading) {
                // Background track
                Capsule()
                    .fill(Color.white.opacity(0.2))
                    .frame(height: height)

                // Progress fill
                Capsule()
                    .fill(Color.appAccent)
                    .frame(width: geo.size.width * min(max(progress, 0), 1), height: height)
                    .shadow(color: showGlow ? Color.appAccent.opacity(0.5) : .clear, radius: 8)
            }
        }
        .frame(height: height)
    }
}

// MARK: - Preview

#Preview("Cinema Luxe Design System") {
    ZStack {
        CinemaBackgroundView()

        VStack(spacing: 40) {
            // Title
            Text("Cinema Luxe")
                .font(.displayLarge)
                .foregroundColor(.textPrimary)

            // Color swatches
            HStack(spacing: 20) {
                VStack {
                    Circle()
                        .fill(Color.rosePoudre)
                        .frame(width: 60, height: 60)
                    Text("Rose Poudré")
                        .font(.caption)
                        .foregroundColor(.textSecondary)
                }

                VStack {
                    Circle()
                        .fill(Color.cinemaBlack)
                        .frame(width: 60, height: 60)
                        .overlay(Circle().stroke(.white.opacity(0.2), lineWidth: 1))
                    Text("Cinema Black")
                        .font(.caption)
                        .foregroundColor(.textSecondary)
                }

                VStack {
                    Circle()
                        .fill(Color.glassSurface)
                        .frame(width: 60, height: 60)
                    Text("Glass Surface")
                        .font(.caption)
                        .foregroundColor(.textSecondary)
                }
            }

            // Glass panel example
            VStack(spacing: 16) {
                Text("Glass Panel")
                    .font(.headline)
                    .foregroundColor(.textPrimary)

                Text("Glassmorphism avec flou natif macOS")
                    .font(.caption)
                    .foregroundColor(.textSecondary)
            }
            .padding(24)
            .cinemaGlassStyle(radius: 16)

            // Buttons
            HStack(spacing: 16) {
                Button("Lecture") {}
                    .buttonStyle(.cinemaPrimary)

                Button("Ma Liste") {}
                    .buttonStyle(.cinemaSecondary)

                Button("Glow") {}
                    .buttonStyle(.cinemaGlow)
            }

            // Progress bar
            VStack(alignment: .leading, spacing: 8) {
                Text("Progress Bar")
                    .font(.caption)
                    .foregroundColor(.textSecondary)
                CinemaProgressBar(progress: 0.65)
                    .frame(width: 300)
            }
        }
        .padding(60)
    }
    .frame(width: 800, height: 700)
}
