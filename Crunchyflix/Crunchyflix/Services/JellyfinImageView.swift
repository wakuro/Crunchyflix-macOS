//
//  JellyfinImageView.swift
//  Crunchyflix
//
//  Chargement d'images Jellyfin, adossé à Kingfisher (PRF-01, UI-08).
//
//  Le projet embarquait quatre systèmes concurrents : AsyncImage,
//  CascadingAsyncImage (URLSession manuel, décodage sur le MainActor, sans
//  aucun cache mémoire), CachedJellyfinImage (Kingfisher, jamais instancié) et
//  des AsyncImage écrits à la main dans trois vues. Tout passe désormais par
//  Kingfisher : cache mémoire LRU, cache disque, décodage hors thread principal.
//

import Kingfisher
import SwiftUI

// MARK: - Jellyfin Image View

struct JellyfinImageView: View {

    let itemId: String
    let imageType: JellyfinAPI.ImageType
    var tag: String?
    var maxWidth: Int?
    var aspectRatio: CGFloat?
    var contentMode: SwiftUI.ContentMode = .fill

    var body: some View {
        // If we have a specific image tag, don't use imageIndex - let the server find the image by tag
        // When tag is nil, use imageIndex: 0 to get the first/default image
        // This ensures we get images even when imageTags is not populated
        let imageIndex: Int? = (tag == nil) ? 0 : nil

        let url = JellyfinAPI.shared.getImageURL(
            itemId: itemId,
            type: imageType,
            tag: tag,
            imageIndex: imageIndex,
            maxWidth: maxWidth
        )

        // Debug: Log URL for carousel backdrops
        let _ = {
            if imageType == .backdrop, let u = url {
                Logger.image("Image URL: \(u.absoluteString)")
            }
        }()

        if let url = url {
            let content = Color.clear
                .overlay(
                    KFImage(url)
                        .placeholder { PlaceholderView(imageType: imageType) }
                        .fade(duration: 0.25)
                        .cacheOriginalImage()
                        .diskCacheExpiration(.days(7))
                        .resizable()
                        .aspectRatio(contentMode: contentMode)
                )
                .clipped()

            if let ratio = aspectRatio {
                content.aspectRatio(ratio, contentMode: .fit)
            } else {
                content
            }
        } else {
            PlaceholderView(imageType: imageType)
        }
    }
}

// MARK: - Placeholder View (Basic)

struct PlaceholderView: View {
    let imageType: JellyfinAPI.ImageType
    var showError: Bool = false

    private var gradientColors: [Color] {
        switch imageType {
        case .backdrop, .art:
            return [Color.glassSurface, Color.cinemaBlack]
        case .primary:
            return [Color.glassSurface.opacity(0.8), Color.cinemaBlack.opacity(0.6)]
        case .logo:
            return [.clear, .clear]
        case .thumb:
            return [Color.glassSurface.opacity(0.6), Color.cinemaBlack.opacity(0.4)]
        }
    }

    private var icon: String {
        switch imageType {
        case .backdrop, .art: return "tv"
        case .primary: return "film.fill"
        case .logo: return "text.quote"
        case .thumb: return "photo"
        }
    }

    var body: some View {
        ZStack {
            LinearGradient(
                colors: gradientColors,
                startPoint: .topLeading,
                endPoint: .bottomTrailing
            )

            if imageType != .logo {
                Image(systemName: showError ? "exclamationmark.triangle" : icon)
                    .font(.clashDisplay(.regular, size: 30))
                    .foregroundColor(.white.opacity(0.15))
            }
        }
    }
}

// MARK: - Procedural Poster Placeholder (Apple Style)

/// Élégant placeholder généré procéduralement quand aucune image n'est disponible
/// Inspiré du style Apple TV+/Music avec dégradé dynamique et typographie soignée
struct ProceduralPosterPlaceholder: View {
    let itemName: String
    let itemType: String
    let aspectRatio: CGFloat

    init(itemName: String, itemType: String = "Series", aspectRatio: CGFloat = 2 / 3) {
        self.itemName = itemName
        self.itemType = itemType
        self.aspectRatio = aspectRatio
    }

    /// Génère une couleur à partir du nom, de façon stable d'un lancement à
    /// l'autre — `hashValue` est salé aléatoirement par le runtime (BUG-09).
    private var accentColor: Color {
        let hue = Double(itemName.stableHash % 360) / 360.0
        // Saturation modérée, luminosité moyenne pour un look premium
        return Color(hue: hue, saturation: 0.35, brightness: 0.45)
    }

    private var secondaryColor: Color {
        let hue = Double((itemName.stableHash &+ 127) % 360) / 360.0
        return Color(hue: hue, saturation: 0.25, brightness: 0.25)
    }

    private var icon: String {
        switch itemType {
        case "Movie": return "film.fill"
        case "Series": return "tv.fill"
        case "Episode": return "play.rectangle.fill"
        case "Season": return "list.bullet.rectangle.fill"
        default: return "sparkles.tv.fill"
        }
    }

    /// Tronque intelligemment le titre pour l'affichage
    private var displayTitle: [String] {
        let words = itemName.split(separator: " ").map(String.init)
        if words.count <= 2 {
            return [itemName]
        }
        // Divise en 2 lignes si nécessaire
        let midpoint = words.count / 2
        let line1 = words[0..<midpoint].joined(separator: " ")
        let line2 = words[midpoint...].joined(separator: " ")
        return [line1, line2]
    }

    var body: some View {
        GeometryReader { geo in
            ZStack {
                // Background gradient
                LinearGradient(
                    colors: [
                        accentColor,
                        secondaryColor,
                        Color.cinemaBlack.opacity(0.9),
                    ],
                    startPoint: .topLeading,
                    endPoint: .bottomTrailing
                )

                // Subtle pattern overlay
                Color.white.opacity(0.02)

                // Icon background (large, subtle)
                Image(systemName: icon)
                    .font(.system(size: geo.size.width * 0.4))
                    .foregroundColor(.white.opacity(0.08))
                    .offset(x: geo.size.width * 0.15, y: -geo.size.height * 0.15)

                // Content
                VStack(spacing: 8) {
                    Spacer()

                    // Title
                    VStack(spacing: 2) {
                        ForEach(displayTitle, id: \.self) { line in
                            Text(line)
                                .font(
                                    .system(
                                        size: min(geo.size.width * 0.12, 18), weight: .semibold,
                                        design: .rounded)
                                )
                                .foregroundColor(.white.opacity(0.9))
                                .lineLimit(1)
                                .minimumScaleFactor(0.7)
                        }
                    }
                    .padding(.horizontal, 12)
                    .padding(.bottom, geo.size.height * 0.15)
                }

                // Subtle border
                RoundedRectangle(cornerRadius: 8)
                    .stroke(Color.white.opacity(0.1), lineWidth: 1)
            }
        }
        .aspectRatio(aspectRatio, contentMode: .fill)
        .clipShape(RoundedRectangle(cornerRadius: 8))
    }
}

/// Vue intelligente pour les affiches avec cascade de fallback robuste
/// Pour les épisodes: TOUJOURS utiliser l'affiche de la série (jamais l'image de l'épisode)
/// Pour les autres: Primary → Parent Primary → Procedural Placeholder
struct SmartPosterView: View {
    let item: JellyfinItem
    var width: Int

    /// Cascade calculée **une fois**, à la construction de la vue.
    ///
    /// Le `@State private var cachedURLs: [URL]?` d'origine n'était jamais
    /// assigné : il valait `nil` en permanence, si bien que la cascade — jusqu'à
    /// quatre `URLComponents` — était reconstruite à chaque évaluation de `body`,
    /// pour chaque affiche visible (PRF-02).
    private let urls: [URL]

    init(item: JellyfinItem, width: Int = 300) {
        self.item = item
        self.width = width
        self.urls = Self.computeURLCascade(item: item, width: width)
    }

    /// Calcule la cascade d'URLs à essayer
    /// IMPORTANT: Pour les épisodes, on n'utilise JAMAIS l'image de l'épisode lui-même
    private static func computeURLCascade(item: JellyfinItem, width: Int) -> [URL] {
        var urls: [URL] = []

        // Déterminer l'ID correct pour l'affiche
        // Pour les épisodes: utiliser seriesId
        // Pour les autres: utiliser l'ID de l'item
        let posterId: String
        let posterTag: String?

        if item.isEpisode {
            // Pour les épisodes: TOUJOURS utiliser la série
            posterId = item.seriesId ?? item.id
            posterTag = item.seriesPrimaryImageTag
        } else {
            // Pour les films/séries: utiliser l'item lui-même
            posterId = item.id
            posterTag = item.imageTags?.primary
        }

        // 1. Primary avec tag (meilleure qualité)
        if let tag = posterTag {
            if let url = JellyfinAPI.shared.getImageURL(
                itemId: posterId,
                type: .primary,
                tag: tag,
                maxWidth: width
            ) {
                urls.append(url)
            }
        }

        // 2. Primary sans tag (imageIndex=0)
        if let url = JellyfinAPI.shared.getImageURL(
            itemId: posterId,
            type: .primary,
            imageIndex: 0,
            maxWidth: width
        ) {
            if !urls.contains(url) {
                urls.append(url)
            }
        }

        // 3. Pour les épisodes sans seriesId, essayer parentId (la saison, puis remonter)
        if item.isEpisode && item.seriesId == nil, let parentId = item.parentId {
            if let url = JellyfinAPI.shared.getImageURL(
                itemId: parentId,
                type: .primary,
                imageIndex: 0,
                maxWidth: width
            ) {
                if !urls.contains(url) {
                    urls.append(url)
                }
            }
        }

        // 4. Parent Primary (pour items sans image propre)
        if !item.isEpisode, let parentId = item.parentId {
            if let url = JellyfinAPI.shared.getImageURL(
                itemId: parentId,
                type: .primary,
                imageIndex: 0,
                maxWidth: width
            ) {
                if !urls.contains(url) {
                    urls.append(url)
                }
            }
        }

        return urls
    }

    var body: some View {
        CascadingPosterImage(
            urls: urls,
            itemName: item.name,
            itemType: item.type
        )
        // Set the frame ratio if needed by the container
        .aspectRatio(2 / 3, contentMode: .fill)
    }
}

/// Essaie les URLs en cascade jusqu'à trouver une image valide.
///
/// La cascade est déléguée à `alternativeSources` de Kingfisher : c'est lui qui
/// enchaîne les URLs, met en cache (mémoire + disque) et décode hors du thread
/// principal. L'implémentation précédente téléchargeait avec `URLSession` puis
/// décodait via `NSImage(data:)` dans un `.task` hérité du MainActor de la vue,
/// sans aucun cache mémoire — dans un `LazyHStack`, chaque aller-retour de
/// scroll re-téléchargeait et re-décodait toutes les affiches (PRF-01).
private struct CascadingPosterImage: View {
    let urls: [URL]
    let itemName: String
    let itemType: String

    @State private var allFailed = false

    var body: some View {
        ZStack {
            if let first = urls.first, !allFailed {
                Color.clear
                    .overlay(
                        KFImage(first)
                            .alternativeSources(urls.dropFirst().map { Source.network($0) })
                            .placeholder {
                                PlaceholderView(imageType: .primary)
                                    .overlay(
                                        ProgressView()
                                            .progressViewStyle(
                                                CircularProgressViewStyle(
                                                    tint: .white.opacity(0.5))
                                            )
                                            .scaleEffect(0.8)
                                    )
                            }
                            .onFailure { _ in
                                Logger.debug(
                                    "Image cascade: \(urls.count) URL(s) en échec pour \(itemName)")
                                allFailed = true
                            }
                            .fade(duration: 0.25)
                            .cacheOriginalImage()
                            .diskCacheExpiration(.days(7))
                            .resizable()
                            .aspectRatio(contentMode: .fill)
                    )
                    .clipped()
            } else {
                ProceduralPosterPlaceholder(
                    itemName: itemName,
                    itemType: itemType
                )
            }
        }
    }
}

// MARK: - Glassmorphism Backdrop View (Fallback when no horizontal image)

struct GlassmorphismBackdropView: View {
    let item: JellyfinItem
    let width: CGFloat
    let height: CGFloat

    var body: some View {
        ZStack {
            // Blurred poster as background
            JellyfinImageView.poster(item: item, width: Int(width))
                .frame(width: width * 1.5, height: height * 1.5)
                .blur(radius: 50)
                .scaleEffect(1.2)

            // Gradient overlay
            LinearGradient(
                colors: [
                    Color.black.opacity(0.7),
                    Color.black.opacity(0.5),
                    Color.black.opacity(0.7),
                ],
                startPoint: .topLeading,
                endPoint: .bottomTrailing
            )

            // Glass effect
            Color.white.opacity(0.05)

            // Logo centered
            JellyfinImageView.logo(item: item, width: Int(width * 0.4))
                .frame(maxWidth: width * 0.4)
        }
        .frame(width: width, height: height)
        .clipped()
    }
}

// MARK: - Convenience Extensions

extension JellyfinImageView {

    /// Creates a poster image view (Primary, 2:3 aspect)
    static func poster(item: JellyfinItem, width: Int = 300) -> JellyfinImageView {
        // Debug: log when image tags are missing
        if item.imageTags?.primary == nil {
            Logger.debug("No primary tag for: \(item.name) (id: \(item.id), type: \(item.type))")
        }

        return JellyfinImageView(
            itemId: item.bestPrimaryItemId,
            imageType: .primary,
            tag: item.imageTags?.primary,  // Can be nil - Jellyfin will still return default image
            maxWidth: width,
            aspectRatio: 2 / 3,
            contentMode: .fill
        )
    }

    /// Creates a poster image view with explicit itemId and tag (for series posters from episodes)
    static func poster(itemId: String, tag: String?, width: Int = 300) -> JellyfinImageView {
        JellyfinImageView(
            itemId: itemId,
            imageType: .primary,
            tag: tag,
            maxWidth: width,
            aspectRatio: 2 / 3,
            contentMode: .fill
        )
    }

    /// Creates a backdrop image view (16:9 aspect)
    static func backdrop(item: JellyfinItem, width: Int = 1920) -> JellyfinImageView {
        JellyfinImageView(
            itemId: item.bestBackdropItemId,
            imageType: .backdrop,
            tag: item.backdropImageTags?.first ?? item.parentBackdropImageTags?.first,
            maxWidth: width,
            aspectRatio: 16 / 9,
            contentMode: .fill
        )
    }

    // MARK: - Smart Carousel Backdrop

    /// Result type for carousel backdrop selection
    enum CarouselBackdropResult {
        case backdrop(JellyfinImageView)  // Has quality backdrop (16:9)
        case thumb(JellyfinImageView)  // Has thumb fallback (16:9)
        case glassmorphism  // Only Primary available - use blurred glass effect
    }

    /// Simple backdrop selection for carousel - Like Media Bar, prioritize Backdrop
    /// Priority: 1) Item Backdrop 2) Parent Backdrop 3) Glassmorphism fallback
    /// Note: We use Backdrop directly like Media Bar does - if it's a banner, that's a server metadata issue
    static func carouselBackdrop(item: JellyfinItem, width: Int = 1920) -> CarouselBackdropResult {

        // Priority: 1) Parent backdrop for episodes 2) Item backdrop 3) Parent backdrop 4) Glassmorphism

        // PRIORITY 1: For episodes/seasons, use parent series backdrop first
        if item.isEpisode || item.type == "Season" {
            if let seriesId = item.seriesId,
                let parentBackdropTags = item.parentBackdropImageTags,
                !parentBackdropTags.isEmpty
            {
                let view = JellyfinImageView(
                    itemId: seriesId,
                    imageType: .backdrop,
                    tag: parentBackdropTags.first,
                    maxWidth: width,
                    aspectRatio: 16 / 9,
                    contentMode: .fill
                )
                return .backdrop(view)
            }
        }

        // PRIORITY 2: Item's own backdrop (like Media Bar: /Items/{id}/Images/Backdrop/0)
        if let backdropTags = item.backdropImageTags, !backdropTags.isEmpty {
            let view = JellyfinImageView(
                itemId: item.id,
                imageType: .backdrop,
                tag: backdropTags.first,
                maxWidth: width,
                aspectRatio: 16 / 9,
                contentMode: .fill
            )
            return .backdrop(view)
        }

        // PRIORITY 3: Parent backdrop for non-episodes
        if let parentTags = item.parentBackdropImageTags, !parentTags.isEmpty {
            let parentId = item.seriesId ?? item.parentLogoItemId ?? item.id
            let view = JellyfinImageView(
                itemId: parentId,
                imageType: .backdrop,
                tag: parentTags.first,
                maxWidth: width,
                aspectRatio: 16 / 9,
                contentMode: .fill
            )
            return .backdrop(view)
        }

        // FALLBACK: No quality horizontal image available
        return .glassmorphism
    }

    // MARK: - Smart Async Backdrop (checks dimensions via API)

    /// Async version that queries the API to find the best widescreen HD image
    /// This avoids displaying banners or low-res images
    static func carouselBackdropAsync(item: JellyfinItem, width: Int = 1920) async
        -> CarouselBackdropResult
    {
        // Async version queries API to find the best widescreen HD image

        // Try to find the best image via API
        if let best = await JellyfinAPI.shared.getBestCarouselImage(itemId: item.id) {
            let view = JellyfinImageView(
                itemId: item.id,
                imageType: best.type,
                tag: best.tag,
                maxWidth: width,
                aspectRatio: 16 / 9,
                contentMode: .fill
            )
            return best.type == .thumb ? .thumb(view) : .backdrop(view)
        }

        // For episodes, also check parent series
        if item.isEpisode || item.type == "Season", let seriesId = item.seriesId {
            if let best = await JellyfinAPI.shared.getBestCarouselImage(itemId: seriesId) {
                Logger.info("Using parent series image")
                let view = JellyfinImageView(
                    itemId: seriesId,
                    imageType: best.type,
                    tag: best.tag,
                    maxWidth: width,
                    aspectRatio: 16 / 9,
                    contentMode: .fill
                )
                return best.type == .thumb ? .thumb(view) : .backdrop(view)
            }
        }

        // Fallback to sync version if API doesn't return good results
        Logger.warning("API didn't find suitable image, using sync fallback")
        return carouselBackdrop(item: item, width: width)
    }

    /// Creates a thumbnail image view (16:9 aspect)
    static func thumbnail(item: JellyfinItem, width: Int = 400) -> JellyfinImageView {
        JellyfinImageView(
            itemId: item.bestThumbItemId,
            imageType: .thumb,
            tag: item.imageTags?.thumb ?? item.parentThumbImageTag,
            maxWidth: width,
            aspectRatio: 16 / 9,
            contentMode: .fill
        )
    }

    /// Creates an episode thumbnail - uses Primary image which is where Jellyfin stores episode screenshots
    static func episodeThumbnail(item: JellyfinItem, width: Int = 400) -> JellyfinImageView {
        JellyfinImageView(
            itemId: item.id,  // Use episode's own ID, not parent
            imageType: .primary,
            tag: item.imageTags?.primary,
            maxWidth: width,
            aspectRatio: 16 / 9,
            contentMode: .fill
        )
    }

    /// Creates a logo image view
    static func logo(item: JellyfinItem, width: Int = 500) -> JellyfinImageView {
        JellyfinImageView(
            itemId: item.bestLogoItemId,
            imageType: .logo,
            tag: item.bestLogoImageTag,
            maxWidth: width,
            aspectRatio: nil,
            contentMode: .fit
        )
    }
}

// MARK: - Sticker Poster View (3D Holographic Effect)

/// Un effet "Sticker 3D & Ambilight" interactif pour les affiches.
/// La carte s'incline en suivant le curseur (ou le doigt), un reflet dynamique l'illumine
/// et un "Ambilight" intense déborde à l'arrière pour une immersion totale.
struct StickerPosterView: View {
    let item: JellyfinItem
    var width: CGFloat = 260
    var height: CGFloat = 390
    var cornerRadius: CGFloat = 16

    // Track cursor/touch position for 3D effect
    @State private var hoverLocation: CGPoint? = nil
    @State private var isHovered: Bool = false

    // Max rotation angle for the 3D tilt
    private let maxRotation: Double = 15.0

    var body: some View {
        GeometryReader { geo in
            let rect = geo.frame(in: .local)

            // Calcul des pourcentages de position (-1 à +1) par rapport au centre
            let px = hoverLocation.map { ($0.x / rect.width) * 2 - 1 } ?? 0
            let py = hoverLocation.map { ($0.y / rect.height) * 2 - 1 } ?? 0

            ZStack {
                // LAYER 1: AMBILIGHT GLOW
                // Intense blurred image bleeding outside the poster
                SmartPosterView(item: item, width: Int(width * 1.5))
                    .frame(width: width, height: height)
                    .blur(radius: isHovered ? 80 : 60)
                    .opacity(isHovered ? 0.9 : 0.6)
                    .saturation(isHovered ? 2.0 : 1.5)
                    .scaleEffect(isHovered ? 1.25 : 1.05)
                    .offset(y: isHovered ? 15 : 5)
                    .animation(Animation.spring(response: 0.5, dampingFraction: 0.8), value: isHovered)

                // LAYER 2 & 3: POSTER & GLARE
                ZStack {
                    // MAIN POSTER
                    SmartPosterView(item: item, width: Int(width * 2))
                        .frame(width: width, height: height)
                        .clipped()

                    // LAYER 3: DYNAMIC GLARE (REFLET)
                    // Fait briller la carte là où se trouve le curseur
                    if let location = hoverLocation {
                        RadialGradient(
                            colors: [
                                Color.white.opacity(0.8),
                                Color.white.opacity(0.1),
                                Color.clear
                            ],
                            center: UnitPoint(x: location.x / rect.width, y: location.y / rect.height),
                            startRadius: 0,
                            endRadius: rect.width * 1.5
                        )
                        .blendMode(.softLight)
                        .opacity(isHovered ? 1.0 : 0.0)
                    } else {
                        // Static subtle sheen when not active
                        LinearGradient(
                            colors: [.white.opacity(0.2), .clear, .clear],
                            startPoint: .topLeading,
                            endPoint: .bottomTrailing
                        )
                        .blendMode(.softLight)
                    }
                }
                .clipShape(RoundedRectangle(cornerRadius: cornerRadius))
                // BORDURE LUMINEUSE (pour donner un effet "verre/plastique" sur les bords)
                .overlay(
                    RoundedRectangle(cornerRadius: cornerRadius)
                        .stroke(
                            LinearGradient(
                                colors: [
                                    Color.white.opacity(0.5),
                                    Color.white.opacity(0.1),
                                    Color.white.opacity(0.3)
                                ],
                                startPoint: .topLeading,
                                endPoint: .bottomTrailing
                            ),
                            lineWidth: 1
                        )
                )
                // OMBRE PORTÉE (pour détacher la carte du glow)
                .shadow(
                    color: Color.black.opacity(isHovered ? 0.6 : 0.4),
                    radius: isHovered ? 25 : 15,
                    x: 0,
                    y: isHovered ? 25 : 15
                )
                // ROTATION 3D INVERSE (-px / -py) DE SORTE QUE LA CARTE S'INCLINE VERS LE CURSEUR
                .rotation3DEffect(
                    Angle.degrees(py * -maxRotation),
                    axis: (x: 1, y: 0, z: 0),
                    perspective: 0.5
                )
                .rotation3DEffect(
                    Angle.degrees(px * maxRotation),
                    axis: (x: 0, y: 1, z: 0),
                    perspective: 0.5
                )
                .scaleEffect(isHovered ? 1.03 : 1.0)
            }
            // TRACKING DU CURSEUR (macOS)
            .onContinuousHover { phase in
                switch phase {
                case .active(let location):
                    withAnimation(Animation.interactiveSpring(response: 0.3, dampingFraction: 0.7, blendDuration: 0.1)) {
                        self.hoverLocation = location
                        self.isHovered = true
                    }
                case .ended:
                    withAnimation(Animation.spring(response: 0.5, dampingFraction: 0.6, blendDuration: 0.2)) {
                        self.hoverLocation = nil
                        self.isHovered = false
                    }
                }
            }
        }
        .frame(width: width, height: height)
    }
}

// MARK: - Preview

#Preview {
    ZStack {
        Color.cinemaBlack.ignoresSafeArea()

        HStack(spacing: 20) {
            PlaceholderView(imageType: .primary)
                .frame(width: 150, height: 225)
                .clipShape(RoundedRectangle(cornerRadius: 12))

            PlaceholderView(imageType: .backdrop)
                .frame(width: 300, height: 170)
                .clipShape(RoundedRectangle(cornerRadius: 12))

            PlaceholderView(imageType: .thumb)
                .frame(width: 200, height: 112)
                .clipShape(RoundedRectangle(cornerRadius: 12))
        }
    }
}
