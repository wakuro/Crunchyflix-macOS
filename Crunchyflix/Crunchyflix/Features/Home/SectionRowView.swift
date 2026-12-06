//
//  SectionRowView.swift
//  Crunchyflix
//
//  Horizontal scrolling row of media cards
//

import SwiftUI

struct SectionRowView: View {

    let section: HomeSection
    var onItemTap: ((JellyfinItem) -> Void)?
    var onItemPlay: ((JellyfinItem) -> Void)?
    var onSeeAll: ((HomeSection) -> Void)?

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            // Section Header
            HStack {
                Text(section.title)
                    .font(.clashDisplay(.bold, size: 22))
                    .foregroundColor(.textPrimary)

                Spacer()

                if onSeeAll != nil {
                    Button(action: { onSeeAll?(section) }) {
                        HStack(spacing: 6) {
                            Text("Voir tout")
                            Image(systemName: "chevron.right")
                        }
                        .font(.clashDisplay(.medium, size: 14))
                        .foregroundColor(.textSecondary)
                    }
                    .buttonStyle(.plain)
                }
            }
            .padding(.horizontal, 60)

            // Scrollable Cards - LazyHStack for performance (only renders visible items)
            ScrollView(.horizontal, showsIndicators: false) {
                LazyHStack(spacing: cardSpacing) {
                    ForEach(section.items) { item in
                        // Use different card view based on section style
                        if section.style == .progress {
                            ContinueWatchingCard(
                                item: item,
                                onTap: { onItemTap?(item) },
                                onPlay: onItemPlay.map { play in { play(item) } }
                            )
                        } else {
                            StandardMediaCard(
                                item: item,
                                style: section.style,
                                onPlay: onItemPlay.map { play in { play(item) } },
                                onDetail: onItemTap.map { detail in { detail(item) } }
                            )
                        }
                    }
                }
                .padding(.horizontal, 60)
                .padding(.vertical, 16)  // Tight padding
            }
            .scrollClipDisabled()  // Allow glow/shadow to overflow
        }
    }

    private var cardSpacing: CGFloat {
        switch section.style {
        case .hero: return 0
        case .large: return 24
        case .standard: return 20
        case .progress: return 16
        }
    }
}

// MARK: - Continue Watching Card (Horizontal/Landscape)

struct ContinueWatchingCard: View {

    let item: JellyfinItem
    var onTap: () -> Void = {}
    var onPlay: (() -> Void)? = nil
    @State private var isHovered = false
    @State private var playFocused = false
    @FocusState private var cardFocused: Bool
    @State private var isMarkedPlayed: Bool? = nil  // For instant UI update

    // Horizontal card dimensions (16:9 for episode thumbnails)
    private let cardWidth: CGFloat = 320
    private let cardHeight: CGFloat = 180

    var body: some View {
        Group {
            if ThemeManager.shared.currentSkin == .obsidian {
                obsidianBody
            } else {
                cinemaBody
            }
        }
    }

    private var cinemaBody: some View {
        VStack(alignment: .leading, spacing: 10) {
            // Thumbnail (landscape)
            ZStack {
                // Background Ambilight Glow (UNCLIPPED)
                // Single tight layer for max 5mm diffusion
                Group {
                    if item.isEpisode {
                        JellyfinImageView.episodeThumbnail(item: item, width: 400)
                    } else {
                        JellyfinImageView.backdrop(item: item, width: 400)
                    }
                }
                .frame(width: cardWidth, height: cardHeight)
                .blur(radius: isHovered ? 12 : 8) // Very tight blur (approx 4-5mm diffusion)
                .opacity(isHovered ? 0.3 : 0.0) // Extremely subtle
                .saturation(1.2) // Boost color to keep gradient visible even at low opacity
                .scaleEffect(isHovered ? 1.02 : 1.0) // Barely expands past the card width
                .offset(y: isHovered ? 3 : 0) // Shift slightly down

                // Foreground Content (CLIPPED)
                ZStack(alignment: .bottom) {
                    // Main Image
                    if item.isEpisode {
                        JellyfinImageView.episodeThumbnail(item: item, width: 400)
                            .frame(width: cardWidth, height: cardHeight)
                            .clipped()
                    } else {
                        // For movies, use backdrop
                        JellyfinImageView.backdrop(item: item, width: 400)
                            .frame(width: cardWidth, height: cardHeight)
                            .clipped()
                    }

                    // Bottom gradient for text readability
                    LinearGradient(
                        colors: [.clear, .black.opacity(0.8)],
                        startPoint: .center,
                        endPoint: .bottom
                    )

                    // Progress bar and info
                    VStack(spacing: 0) {
                        Spacer()

                        // Episode/Movie info overlay
                        HStack {
                            VStack(alignment: .leading, spacing: 2) {
                                // Title
                                Text(item.isEpisode ? (item.seriesName ?? item.name) : item.name)
                                    .font(.clashDisplay(.semibold, size: 13))
                                    .foregroundColor(.white)
                                    .lineLimit(1)

                                // Episode info or duration
                                if item.isEpisode, let ep = item.formattedEpisode {
                                    Text("\(ep) • \(item.name)")
                                        .font(.clashDisplay(.regular, size: 11))
                                        .foregroundColor(.white.opacity(0.7))
                                        .lineLimit(1)
                                } else if let duration = item.formattedDuration {
                                    Text(duration)
                                        .font(.clashDisplay(.regular, size: 11))
                                        .foregroundColor(.white.opacity(0.7))
                                }
                            }

                            Spacer()

                            // Remaining time
                            if let position = item.userData?.formattedPosition {
                                Text(position)
                                    .font(.clashDisplay(.medium, size: 11))
                                    .foregroundColor(.white.opacity(0.7))
                            }
                        }
                        .padding(.horizontal, 12)
                        .padding(.bottom, 8)

                        // Progress bar
                        if item.progressValue > 0 {
                            GeometryReader { geo in
                                ZStack(alignment: .leading) {
                                    Rectangle()
                                        .fill(Color.white.opacity(0.3))
                                        .frame(height: 3)

                                    Rectangle()
                                        .fill(Color.appAccent)
                                        .frame(width: geo.size.width * item.progressValue, height: 3)
                                        .shadow(color: Color.appAccent.opacity(0.5), radius: 4)
                                }
                            }
                            .frame(height: 3)
                        }
                    }

                }
                .clipShape(RoundedRectangle(cornerRadius: 12))
                .overlay(
                    RoundedRectangle(cornerRadius: 12)
                        .stroke(Color.white.opacity(isHovered ? 0.2 : 0.08), lineWidth: 1)
                )
            }
            .shadow(
                color: .black.opacity(0.3),
                radius: 8,
                y: 5
            )
            .scaleEffect(isHovered ? 1.03 : 1.0)
            .animation(.spring(response: 0.3, dampingFraction: 0.8), value: isHovered)
            .onHover { hovering in
                isHovered = hovering
            }
            // « Reprendre la lecture » et « À suivre » n'existent que pour relancer
            // un épisode : un clic sur la vignette le lance directement, sans
            // pastille de survol ni détour par la fiche. La fiche reste
            // accessible par « Voir les détails » du menu contextuel.
            .onTapGesture {
                onPlay?()
            }
        }
        .frame(width: cardWidth)  // Force fixed card width
        .contentShape(Rectangle())
        .mediaCardAccessibility(
            item,
            hint: item.progressValue > 0 ? "Reprend la lecture" : "Lance la lecture")
        .zIndex(isHovered ? 100 : 0)  // Ensure hovered card is on top
        .contextMenu {
            // Libellé conforme à l'état réel : « Reprendre » n'a de sens que
            // si une progression existe (UX-09)
            if let onPlay {
                Button(action: onPlay) {
                    Label(
                        item.progressValue > 0 ? "Reprendre" : "Lire",
                        systemImage: "play.fill")
                }
            }

            // View details
            Button(action: onTap) {
                Label("Voir les détails", systemImage: "info.circle")
            }

            Divider()

            // Mark as watched - removes from continue watching
            Button(action: { markAsWatched() }) {
                Label("Marquer comme vu", systemImage: "eye")
            }

            // Ce bouton appelle markUnplayed : il efface la progression, il ne
            // « retire » pas d'une liste. Le libellé le dit maintenant (UX-09).
            Button(action: { removeFromContinueWatching() }) {
                Label("Marquer comme non vu", systemImage: "eye.slash")
            }
        }
    }

    private var obsidianBody: some View {
        let radius = ThemeManager.shared.palette.mediaCornerRadius
        let shape = RoundedRectangle(cornerRadius: radius, style: .continuous)
        return ZStack(alignment: .bottom) {
            Button(action: { onPlay?() }) {
                ZStack(alignment: .bottom) {
                    Group {
                        if item.isEpisode {
                            JellyfinImageView.episodeThumbnail(item: item, width: 400)
                        } else {
                            JellyfinImageView.backdrop(item: item, width: 400)
                        }
                    }
                    .frame(width: cardWidth, height: cardHeight)
                    .clipped()
                    LinearGradient(colors: [.clear, .black.opacity(0.9)],
                                   startPoint: .center, endPoint: .bottom)
                    VStack(spacing: 0) {
                        Spacer()
                        HStack {
                            VStack(alignment: .leading, spacing: 2) {
                                Text(item.isEpisode ? (item.seriesName ?? item.name) : item.name)
                                    .font(.clashDisplay(.semibold, size: 13))
                                    .foregroundColor(.white).lineLimit(1)
                                if item.isEpisode, let ep = item.formattedEpisode {
                                    Text("\(ep) • \(item.name)")
                                        .font(.clashDisplay(.regular, size: 11))
                                        .foregroundColor(.white).lineLimit(1)
                                } else if let duration = item.formattedDuration {
                                    Text(duration).font(.clashDisplay(.regular, size: 11))
                                        .foregroundColor(.white).lineLimit(1)
                                }
                            }
                            Spacer()
                            if let position = item.userData?.formattedPosition {
                                Text(position).font(.clashDisplay(.medium, size: 11))
                                    .foregroundColor(.white)
                            }
                        }
                        .padding(.horizontal, 12).padding(.bottom, 8)
                        if item.progressValue > 0 {
                            GeometryReader { geo in
                                ZStack(alignment: .leading) {
                                    Color.white.opacity(0.4)
                                    Color.mediaAccent.frame(width: geo.size.width * item.progressValue)
                                }
                            }
                            .frame(height: 3)
                        }
                    }
                }
                .frame(width: cardWidth, height: cardHeight)
                .clipShape(shape)
                .overlay(shape.strokeBorder(.white.opacity(0.25), lineWidth: 1))
            }
            .buttonStyle(.plain)
            .focused($cardFocused)
            .accessibilityLabel(item.accessibilityDescription)
            .accessibilityHint(item.progressValue > 0 ? "Reprend la lecture" : "Lance la lecture")
            .overlay {
                shape.strokeBorder(.black, lineWidth: 4)
                    .overlay(shape.strokeBorder(.white, lineWidth: 2))
                    .opacity(cardFocused ? 1 : 0).allowsHitTesting(false)
            }

            if let onPlay {
                ObsidianPlayButton(
                    title: item.progressValue > 0 ? "Reprendre" : "Regarder",
                    radius: obsidianActionRadius(mediaRadius: radius, inset: 8, height: 36),
                    action: onPlay,
                    onFocusChange: { playFocused = $0 }
                )
                .padding(.horizontal, 8)
                .padding(.bottom, 58)
                .background(alignment: .bottom) {
                    LinearGradient(colors: [.clear, .black.opacity(0.75), .clear],
                                   startPoint: .top, endPoint: .bottom)
                        .allowsHitTesting(false)
                }
                .obsidianActionVisibility(isHovered || cardFocused || playFocused)
            }
        }
        .frame(width: cardWidth, height: cardHeight)
        .onHover { isHovered = $0 }
        .contextMenu {
            if let onPlay {
                Button(action: onPlay) {
                    Label(item.progressValue > 0 ? "Reprendre" : "Lire", systemImage: "play.fill")
                }
            }
            Button(action: onTap) { Label("Voir les détails", systemImage: "info.circle") }
            Divider()
            Button(action: markAsWatched) { Label("Marquer comme vu", systemImage: "eye") }
            Button(action: removeFromContinueWatching) {
                Label("Marquer comme non vu", systemImage: "eye.slash")
            }
        }
    }

    // MARK: - Context Menu Actions

    private func markAsWatched() {
        Task {
            let userId = Session.userId
            try? await JellyfinAPI.shared.markPlayed(itemId: item.id, userId: userId)
            await MainActor.run {
                isMarkedPlayed = true
                // Notify views to refresh their content
                NotificationCenter.default.post(
                    name: .refreshContent, object: nil)
            }
        }
    }

    private func removeFromContinueWatching() {
        Task {
            let userId = Session.userId
            // Reset progress by marking as unplayed
            try? await JellyfinAPI.shared.markUnplayed(itemId: item.id, userId: userId)
            await MainActor.run {
                isMarkedPlayed = false
                // Notify views to refresh their content
                NotificationCenter.default.post(
                    name: .refreshContent, object: nil)
            }
        }
    }
}

// MARK: - Standard Media Card (Vertical/Portrait)

struct StandardMediaCard: View {

    let item: JellyfinItem
    let style: HomeSection.SectionStyle
    var onPlay: (() -> Void)? = nil  // Callback for play button
    var onDetail: (() -> Void)? = nil  // Callback for detail view
    @State private var isHovered = false
    @State private var isTitleHovered = false
    @State private var isMarkedPlayed: Bool? = nil  // nil = use item.userData, non-nil = override
    @State private var isFavorite: Bool = false
    @State private var favoriteScale: CGFloat = 1.0
    @State private var playFocused = false
    @State private var favoriteFocused = false
    @State private var updatingFavorite = false
    @FocusState private var detailFocused: Bool
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    private var cardWidth: CGFloat {
        style == .large ? 240 : 200
    }

    // Poster aspect ratio (2:3)
    private var cardHeight: CGFloat {
        cardWidth * 1.5
    }

    /// For episodes, display the series name; otherwise the item name
    private var displayTitle: String {
        if item.isEpisode {
            return item.seriesName ?? item.name
        }
        return item.name
    }

    /// For episodes, use the series poster ID
    private var posterId: String {
        item.seriesPosterItemId
    }

    /// Titre déjà vu.
    ///
    /// Une carte poster n'avait aucun état « vu » : quand Jellyfin marque un
    /// titre comme lu il remet `PlaybackPositionTicks` à zéro, la barre de
    /// progression disparaît, et la carte redevenait identique à celle d'un film
    /// jamais lancé. `isMarkedPlayed` ne pilotait que le libellé du menu
    /// contextuel (RFR-04).
    private var isWatched: Bool {
        isMarkedPlayed ?? (item.userData?.played ?? false)
    }

    var body: some View {
        Group {
            if ThemeManager.shared.currentSkin == .obsidian {
                obsidianBody
            } else {
                cinemaBody.onTapGesture { onDetail?() }
            }
        }
    }

    private var cinemaBody: some View {
        VStack(alignment: .leading, spacing: 16) {
            // Poster Image
            ZStack {
                // Background Glow (UNCLIPPED)
                // Single tight layer for max 5mm diffusion
                SmartPosterView(item: item, width: Int(cardWidth * 2))
                    .frame(width: cardWidth, height: cardHeight)
                    .blur(radius: isHovered ? 12 : 8) // Very tight blur
                    .opacity(isHovered ? 0.3 : 0.0) // Extremely subtle
                    .saturation(1.2)
                    .scaleEffect(isHovered ? 1.02 : 1.0) // Barely expands
                    .offset(y: isHovered ? 3 : 0)

                // Foreground Content (CLIPPED)
                ZStack(alignment: .topTrailing) {
                    ZStack(alignment: .bottom) {
                        // SmartPosterView handles all fallback logic automatically
                        SmartPosterView(item: item, width: Int(cardWidth * 2))
                            .frame(width: cardWidth, height: cardHeight)
                            .clipped()

                        // Progress bar for in-progress items
                        if item.progressValue > 0 && item.progressValue < 0.9 {
                            VStack(spacing: 0) {
                                Spacer()

                                // La carte poster n'avait qu'une barre de 4 px,
                                // sans temps restant ni numéro d'épisode : rien
                                // ne disait « il te reste 12 minutes » (UX-11).
                                if isHovered, let position = item.userData?.formattedPosition {
                                    Text(position)
                                        .font(.clashDisplay(.medium, size: 11))
                                        .foregroundColor(.white)
                                        .padding(.horizontal, 8)
                                        .padding(.vertical, 4)
                                        .background(Color.black.opacity(0.65), in: Capsule())
                                        .padding(.bottom, 6)
                                        .transition(.opacity)
                                }

                                GeometryReader { geo in
                                    ZStack(alignment: .leading) {
                                        Rectangle()
                                            .fill(Color.black.opacity(0.5))
                                            .frame(height: 4)

                                        Rectangle()
                                            .fill(Color.appAccent)
                                            .frame(
                                                width: geo.size.width * item.progressValue, height: 4
                                            )
                                            .shadow(color: Color.appAccent.opacity(0.6), radius: 3)
                                    }
                                }
                                .frame(height: 4)
                            }
                        }

                        // Hover overlay - centered play button
                        if isHovered {
                            // Full overlay background
                            Color.black.opacity(0.4)

                            // Centered play button (in its own ZStack to ensure centering)
                            VStack(spacing: 8) {
                                Image(systemName: "play.fill")
                                    .font(.clashDisplay(.regular, size: 36))
                                    .foregroundColor(.white)
                                    .shadow(color: .black.opacity(0.5), radius: 8)

                                Text("Regarder")
                                    .font(.clashDisplay(.semibold, size: 13))
                                    .foregroundColor(.white.opacity(0.9))
                            }
                            .frame(maxWidth: .infinity, maxHeight: .infinity)
                            .contentShape(Rectangle())
                            .onTapGesture {
                                onPlay?()
                            }
                            .transition(.scale.combined(with: .opacity))
                        }
                    }

                    // Top-left: Favorite heart button (visible on hover or if favorited)
                    if isHovered || isFavorite {
                        Button {
                            toggleFavorite()
                        } label: {
                            Image(systemName: isFavorite ? "heart.fill" : "heart")
                                .font(.system(size: 14, weight: .semibold))
                                .foregroundColor(isFavorite ? .red : .white)
                                .frame(width: 30, height: 30)
                                .background(.ultraThinMaterial)
                                .background(Color.black.opacity(0.3))
                                .clipShape(Circle())
                                .shadow(color: .black.opacity(0.4), radius: 4, y: 2)
                        }
                        .buttonStyle(.plain)
                        .scaleEffect(favoriteScale)
                        .transition(.scale.combined(with: .opacity))
                        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
                        .padding(8)
                    }

                    // Badge: Nombre d'épisodes non vus (pour les séries)
                    if item.type == "Series", let unplayedCount = item.userData?.unplayedItemCount,
                        unplayedCount > 0
                    {
                        Text("\(unplayedCount)")
                            .font(.clashDisplay(.bold, size: 11))
                            // Blanc sur l'accent rose poudré = 1,71:1. Le style de
                            // bouton principal pose déjà cinemaBlack sur accent,
                            // soit 10,98:1 (UI-02).
                            .foregroundColor(.cinemaBlack)
                            .padding(.horizontal, 6)
                            .padding(.vertical, 3)
                            .background(Color.appAccent)
                            .clipShape(Capsule())
                            .padding(8)
                    } else if isWatched && !isHovered {
                        // Badge « vu », repris de EpisodeCard (RFR-04)
                        Image(systemName: "checkmark.circle.fill")
                            .font(.clashDisplay(.regular, size: 22))
                            .foregroundStyle(.white, Color.successGreen)
                            .shadow(color: .black.opacity(0.5), radius: 3)
                            .padding(8)
                            .transition(.opacity)
                    }
                }
                .opacity(isWatched && !isHovered ? 0.7 : 1.0)
                .animation(.easeInOut(duration: 0.2), value: isWatched)
                .clipShape(RoundedRectangle(cornerRadius: 12))
                .overlay(
                    RoundedRectangle(cornerRadius: 12)
                        .stroke(Color.white.opacity(isHovered ? 0.2 : 0.08), lineWidth: 1)
                )
            }
            .shadow(
                color: .black.opacity(0.3),
                radius: 6,
                y: 4
            )
            // Note: scaleEffect moved to parent VStack so text scales with poster
            .onHover { hovering in
                isHovered = hovering
            }
            .animation(.easeInOut(duration: 0.2), value: isHovered)
            .onAppear {
                isFavorite = item.userData?.isFavorite ?? false
            }

            // Card Info - for episodes show series name
            VStack(alignment: .leading, spacing: 3) {
                Text(displayTitle)
                    .font(.clashDisplay(.semibold, size: 14))
                    .foregroundColor(isTitleHovered ? .appAccent : .textPrimary)
                    .lineLimit(1)
                    .underline(isTitleHovered, color: .appAccent.opacity(0.6))
                    .animation(.easeInOut(duration: 0.2), value: isTitleHovered)
                    .onHover { hovering in
                        isTitleHovered = hovering
                    }
                    // `NSCursor.pointingHand.push()` / `.pop()` déséquilibrait la
                    // pile de curseurs dès que la vue disparaissait pendant le
                    // survol : le curseur restait en main pointeur sur toute
                    // l'application (BUG-08).
                    .linkPointer()

                HStack(spacing: 6) {
                    if let year = item.productionYear {
                        Text(String(year))
                            .foregroundColor(.textTertiary)
                    }

                    if let rating = item.communityRating {
                        HStack(spacing: 2) {
                            Image(systemName: "star.fill")
                                .foregroundColor(.appAccent)
                            Text(String(format: "%.1f", rating))
                                .foregroundColor(.textSecondary)
                        }
                    }
                }
                .font(.clashDisplay(.regular, size: 12))
                .frame(minHeight: 16) // Prevent layout shift when empty
            }
            .frame(width: cardWidth, height: 42, alignment: .topLeading)
        }
        .scaleEffect(isHovered ? 1.05 : 1.0, anchor: .center)
        .motionAwareAnimation(.spring(response: 0.3, dampingFraction: 0.8), value: isHovered)
        .contentShape(Rectangle())
        .mediaCardAccessibility(item)
        .zIndex(isHovered ? 100 : 0)  // Ensure hovered card is on top
        .contextMenu {
            // Play button
            Button(action: { onPlay?() }) {
                Label("Lire", systemImage: "play.fill")
            }

            // View details
            Button(action: { onDetail?() }) {
                Label("Voir les détails", systemImage: "info.circle")
            }

            Divider()

            // Mark as watched/unwatched
            if isWatched {
                Button(action: { markAsUnwatched() }) {
                    Label("Marquer comme non vu", systemImage: "eye.slash")
                }
            } else {
                Button(action: { markAsWatched() }) {
                    Label("Marquer comme vu", systemImage: "eye")
                }
            }

            // Favorite toggle
            let isFavorite = item.userData?.isFavorite ?? false
            if isFavorite {
                Button(action: { toggleFavorite(add: false) }) {
                    Label("Retirer des favoris", systemImage: "heart.slash")
                }
            } else {
                Button(action: { toggleFavorite(add: true) }) {
                    Label("Ajouter aux favoris", systemImage: "heart")
                }
            }
        }
    }

    private var obsidianBody: some View {
        let radius = ThemeManager.shared.palette.mediaCornerRadius
        let shape = RoundedRectangle(cornerRadius: radius, style: .continuous)
        let inset: CGFloat = 8
        let actionRadius = obsidianActionRadius(mediaRadius: radius, inset: inset, height: 36)
        let showActions = isHovered || detailFocused || playFocused || favoriteFocused
        let hasProgress = item.progressValue > 0 && item.progressValue < 0.9

        return Group {
            if let onDetail {
                Button(action: onDetail) { obsidianPoster(shape: shape, hasProgress: hasProgress) }
                    .buttonStyle(.plain)
                    .focused($detailFocused)
                    .linkPointer()
                    .accessibilityLabel(item.accessibilityDescription)
                    .accessibilityHint("Ouvre la fiche")
            } else {
                obsidianPoster(shape: shape, hasProgress: hasProgress)
            }
        }
        .overlay(alignment: .top) {
            ZStack(alignment: .topLeading) {
                if let onPlay {
                    LinearGradient(colors: [.clear, .black.opacity(0.82)], startPoint: .center, endPoint: .bottom)
                        .padding(.bottom, hasProgress ? 4 : 0)
                        .allowsHitTesting(false)
                        .opacity(showActions ? 1 : 0)

                    VStack(spacing: 5) {
                        if hasProgress, let position = item.userData?.formattedPosition {
                            Text(position)
                                .font(.clashDisplay(.medium, size: 11))
                                .foregroundStyle(.white)
                                .padding(.horizontal, 8).padding(.vertical, 4)
                                .background(.black.opacity(0.9), in: Capsule())
                                .allowsHitTesting(false)
                        }
                        ObsidianPlayButton(title: item.progressValue > 0 ? "Reprendre" : "Regarder",
                                           radius: actionRadius, action: onPlay,
                                           onFocusChange: { playFocused = $0 })
                    }
                    .padding(.horizontal, inset)
                    .padding(.bottom, inset + (hasProgress ? 4 : 0))
                    .frame(maxHeight: .infinity, alignment: .bottom)
                    .obsidianActionVisibility(showActions)
                }

                ObsidianFavoriteButton(isFavorite: isFavorite, radius: actionRadius,
                                       action: toggleObsidianFavorite,
                                       onFocusChange: { favoriteFocused = $0 })
                    .padding(inset)
                    .obsidianActionVisibility(showActions || isFavorite)

                posterBadge.padding(inset)
                    .frame(maxWidth: .infinity, alignment: .topTrailing)
                    .allowsHitTesting(false)
            }
            .frame(width: cardWidth, height: cardHeight)
            .clipShape(shape)
            .obsidianActionFocus(detailFocused, radius: radius)
        }
        .onHover { isHovered = $0 }
        .onAppear { isFavorite = item.userData?.isFavorite ?? false }
        .onChange(of: item.userData?.isFavorite) { _, value in
            if !updatingFavorite { isFavorite = value ?? false }
        }
        .contextMenu {
            if let onPlay {
                Button(action: onPlay) {
                    Label(item.progressValue > 0 ? "Reprendre" : "Lire", systemImage: "play.fill")
                }
            }
            if let onDetail {
                Button(action: onDetail) { Label("Voir les détails", systemImage: "info.circle") }
            }
            Divider()
            if isWatched {
                Button(action: markAsUnwatched) { Label("Marquer comme non vu", systemImage: "eye.slash") }
            } else {
                Button(action: markAsWatched) { Label("Marquer comme vu", systemImage: "eye") }
            }
            Button(action: toggleObsidianFavorite) {
                Label(isFavorite ? "Retirer des favoris" : "Ajouter aux favoris",
                      systemImage: isFavorite ? "heart.slash" : "heart")
            }
        }
    }

    private func obsidianPoster(shape: RoundedRectangle, hasProgress: Bool) -> some View {
        VStack(alignment: .leading, spacing: 16) {
            SmartPosterView(item: item, width: Int(cardWidth * 2))
                .frame(width: cardWidth, height: cardHeight)
                .clipped()
                .overlay(alignment: .bottom) {
                    if hasProgress {
                        GeometryReader { geo in
                            ZStack(alignment: .leading) {
                                Color.black.opacity(0.82)
                                Color.mediaAccent.frame(width: geo.size.width * item.progressValue)
                            }
                        }.frame(height: 4)
                    }
                }
                .clipShape(shape)
                .overlay { shape.strokeBorder(.white.opacity(0.25), lineWidth: 1) }
            VStack(alignment: .leading, spacing: 3) {
                Text(displayTitle)
                    .font(.clashDisplay(.semibold, size: 14))
                    .foregroundStyle(Color.textPrimary)
                    .lineLimit(1)
                HStack(spacing: 6) {
                    if let year = item.productionYear { Text(String(year)).foregroundStyle(Color.textTertiary) }
                    if let rating = item.communityRating {
                        Image(systemName: "star.fill").foregroundStyle(Color.appAccent)
                        Text(String(format: "%.1f", rating)).foregroundStyle(Color.textSecondary)
                    }
                }.font(.clashDisplay(.regular, size: 12)).frame(minHeight: 16)
            }.frame(width: cardWidth, height: 42, alignment: .topLeading)
        }.contentShape(Rectangle())
    }

    @ViewBuilder private var posterBadge: some View {
        if item.type == "Series", let count = item.userData?.unplayedItemCount, count > 0 {
            Text("\(count)")
                .font(.clashDisplay(.bold, size: 11))
                .foregroundStyle(Color(hex: 0x191218))
                .padding(.horizontal, 6).padding(.vertical, 3)
                .background(Color.mediaAccent, in: Capsule())
        } else if isWatched {
            Image(systemName: "checkmark.circle.fill")
                .font(.system(size: 22))
                .foregroundStyle(.black, Color.successGreen)
                .shadow(color: .black.opacity(0.5), radius: 3)
        }
    }

    private func toggleObsidianFavorite() {
        guard !updatingFavorite else { return }
        updatingFavorite = true
        let next = !isFavorite
        isFavorite = next
        Task { @MainActor in
            defer { updatingFavorite = false }
            do {
                if next {
                    try await JellyfinAPI.shared.addFavorite(itemId: item.id, userId: Session.userId)
                } else {
                    try await JellyfinAPI.shared.removeFavorite(itemId: item.id, userId: Session.userId)
                }
                NotificationCenter.default.post(name: FavoritesViewModel.favoritesChangedNotification, object: nil)
            } catch {
                isFavorite = !next
            }
        }
    }

    // MARK: - Context Menu Actions

    private func markAsWatched() {
        Task {
            let userId = Session.userId
            try? await JellyfinAPI.shared.markPlayed(itemId: item.id, userId: userId)
            await MainActor.run {
                isMarkedPlayed = true
                // Notify views to refresh their content
                NotificationCenter.default.post(
                    name: .refreshContent, object: nil)
            }
        }
    }

    private func markAsUnwatched() {
        Task {
            let userId = Session.userId
            try? await JellyfinAPI.shared.markUnplayed(itemId: item.id, userId: userId)
            await MainActor.run {
                isMarkedPlayed = false
                // Notify views to refresh their content
                NotificationCenter.default.post(
                    name: .refreshContent, object: nil)
            }
        }
    }

    private func toggleFavorite(add: Bool) {
        Task {
            let userId = Session.userId
            if add {
                try? await JellyfinAPI.shared.addFavorite(itemId: item.id, userId: userId)
            } else {
                try? await JellyfinAPI.shared.removeFavorite(itemId: item.id, userId: userId)
            }
            NotificationCenter.default.post(
                name: FavoritesViewModel.favoritesChangedNotification, object: nil)
        }
    }

    /// Toggle from hover heart button (no parameter — uses @State isFavorite)
    private func toggleFavorite() {
        let newValue = !isFavorite
        if ThemeManager.shared.currentSkin == .obsidian && reduceMotion {
            isFavorite = newValue
        } else {
            withAnimation(.spring(response: 0.3, dampingFraction: 0.5)) {
                isFavorite = newValue
                favoriteScale = 1.3
            }
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.2) {
                withAnimation(.spring(response: 0.3, dampingFraction: 0.6)) {
                    favoriteScale = 1.0
                }
            }
        }
        toggleFavorite(add: newValue)
    }
}

// MARK: - See All Section View

struct SeeAllSectionView: View {
    let section: HomeSection
    var onItemTap: ((JellyfinItem) -> Void)?
    var onDismiss: (() -> Void)?

    @State private var hoveredItemId: String?

    var body: some View {
        ZStack {
            // Background
            Color.cinemaBlack.ignoresSafeArea()

            VStack(alignment: .leading, spacing: 0) {
                // Header with back button
                HStack(spacing: 16) {
                    Button(action: { onDismiss?() }) {
                        HStack(spacing: 8) {
                            Image(systemName: "chevron.left")
                            Text("Retour")
                        }
                        .font(.clashDisplay(.semibold, size: 15))
                        .foregroundStyle(.white)
                        .padding(.horizontal, 16)
                        .padding(.vertical, 10)
                        .background(.ultraThinMaterial, in: Capsule())
                        .overlay(
                            Capsule()
                                .stroke(Color.white.opacity(0.2), lineWidth: 1)
                        )
                    }
                    .buttonStyle(.plain)

                    Text(section.title)
                        .font(.clashDisplay(.bold, size: 28))
                        .foregroundColor(.textPrimary)

                    Spacer()

                    Text("\(section.items.count) éléments")
                        .font(.clashDisplay(.regular, size: 14))
                        .foregroundColor(.textSecondary)
                }
                .padding(.horizontal, 60)
                .padding(.top, 52)  // Space for traffic lights
                .padding(.bottom, 24)

                // Grid of items
                ScrollView {
                    LazyVGrid(
                        columns: [
                            GridItem(.adaptive(minimum: 200, maximum: 200), spacing: 16)
                        ],
                        spacing: 24
                    ) {
                        ForEach(section.items) { item in
                            SeeAllItemCard(item: item, isHovered: hoveredItemId == item.id)
                                .onTapGesture { onItemTap?(item) }
                                .onHover { isHovering in
                                    withAnimation(.spring(response: 0.3, dampingFraction: 0.8)) {
                                        hoveredItemId = isHovering ? item.id : nil
                                    }
                                }
                        }
                    }
                    .padding(.horizontal, 60)
                    .padding(.bottom, 60)
                }
            }
        }
    }
}

// MARK: - See All Item Card

private struct SeeAllItemCard: View {
    let item: JellyfinItem
    let isHovered: Bool

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            // Poster
            SmartPosterView(item: item, width: 400)
                .frame(width: 200, height: 300)
                .clipShape(RoundedRectangle(cornerRadius: 12))
                .overlay(
                    RoundedRectangle(cornerRadius: 12)
                        .stroke(Color.white.opacity(isHovered ? 0.3 : 0.1), lineWidth: 1)
                )
                .shadow(
                    color: Color.black.opacity(0.3),
                    radius: 8
                )
                .scaleEffect(isHovered ? 1.05 : 1.0)

            VStack(alignment: .leading, spacing: 10) {
                // Title
                Text(item.name)
                    .font(.clashDisplay(.semibold, size: 15))
                    .foregroundColor(.textPrimary)
                    .lineLimit(2)
                    .frame(width: 200, alignment: .topLeading)

                // Metadata
                HStack(spacing: 8) {
                    if item.type == "Series" {
                        Text("Série")
                            .font(.clashDisplay(.medium, size: 11))
                            .foregroundColor(.appAccent)
                            .padding(.horizontal, 8)
                            .padding(.vertical, 3)
                            .background(Color.appAccent.opacity(0.15))
                            .cornerRadius(4)
                    } else if item.type == "Movie" {
                        Text("Film")
                            .font(.clashDisplay(.medium, size: 11))
                            .foregroundColor(.appAccent)
                            .padding(.horizontal, 8)
                            .padding(.vertical, 3)
                            .background(Color.appAccent.opacity(0.15))
                            .cornerRadius(4)
                    }

                    if let year = item.productionYear {
                        Text(String(year))
                            .font(.clashDisplay(.regular, size: 12))
                            .foregroundColor(.textTertiary)
                    }

                    if let rating = item.communityRating {
                        HStack(spacing: 3) {
                            Image(systemName: "star.fill")
                                .font(.clashDisplay(.regular, size: 10))
                                .foregroundColor(.yellow)
                            Text(String(format: "%.1f", rating))
                                .font(.clashDisplay(.regular, size: 12))
                                .foregroundColor(.textSecondary)
                        }
                    }
                }
                .frame(minHeight: 20) // Prevent layout shift when empty or missing tags
            }
            .frame(height: 70, alignment: .topLeading)
        }
        .frame(width: 200)
        .contentShape(Rectangle())
        .mediaCardAccessibility(item)
    }
}

// MARK: - Preview

#Preview("Section Row") {
    ZStack {
        CinemaBackgroundView()

        VStack(spacing: 50) {
            Text("Preview requires backend connection")
                .foregroundColor(.textSecondary)
        }
    }
    .frame(width: 1400, height: 600)
}
