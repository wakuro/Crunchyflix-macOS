//
//  ObsidianDetailComponents.swift
//  Crunchyflix
//
//  Fiche détaillée du skin « Obsidian Remote ».
//
//  Ce n'est pas une variante de couleur de la fiche « Cinéma » : c'est une
//  autre mise en page, reprise de l'app Android.
//
//    Cinéma           │ Obsidian Remote
//    ─────────────────┼──────────────────────────────────────────────
//    affiche à gauche │ bandeau plein cadre, informations en surimpression
//    titre à droite   │ titre géant, aligné sur la colonne de contenu
//    méta en badges   │ une ligne : année · note · genre · durée
//    onglets soulignés│ onglets en pilules, contour accentué pour l'actif
//    grille de cartes │ liste de lignes : vignette, titre, S1:E1, pastille vue
//
//  Sur mobile ce bloc est un empilement centré sous l'image : l'écran est
//  trop étroit pour autre chose. Sur un écran d'ordinateur ce même empilement
//  centré gâche l'espace et casse la lecture — l'en-tête reprend donc la
//  disposition habituelle d'un hero de bureau (image en fond, texte ancré en
//  bas à gauche, boutons à leur taille naturelle plutôt qu'étirés pleine
//  largeur), alignée sur la même colonne que `contentForSelectedTab` dans
//  `MediaDetailView`. Les pilules et boutons gardent le même habillage
//  visuel que le reste du skin — seule la disposition change.
//
//  Les composants « Cinéma » restent intacts dans `MediaDetailView.swift` :
//  les deux habillages coexistent, la vue principale choisit.
//

import SwiftUI

// MARK: - En-tête

struct ObsidianDetailHeader: View {
    let item: JellyfinItem
    @Bindable var vm: MediaDetailViewModel
    var onPlay: () -> Void = {}

    @State private var isFavorite = false
    @State private var favoriteScale: CGFloat = 1.0
    @State private var isHoveringPlay = false

    /// Même formule que `HeroCarouselContainer` sur l'accueil : 16:9, plafonné,
    /// dans une marge de 40pt de chaque côté — la fiche reprend la carte du
    /// carrousel plutôt qu'une forme qui lui est propre.
    private let heroMaxHeight: CGFloat = 520
    private let heroCornerRadius: CGFloat = 32

    /// Largeur du bloc de texte, cohérente avec la colonne de contenu en
    /// dessous plutôt qu'une valeur choisie au hasard.
    private let infoMaxWidth: CGFloat = 600

    var body: some View {
        VStack(spacing: 0) {
            hero
            ObsidianTabPills(selectedTab: $vm.selectedTab)
                .padding(.horizontal, LayoutMetrics.horizontalPadding)
                .frame(maxWidth: LayoutMetrics.contentMaxWidth, alignment: .leading)
                .frame(maxWidth: .infinity, alignment: .leading)
                .padding(.top, 28)
        }
        .onAppear { isFavorite = item.userData?.isFavorite ?? false }
    }

    // MARK: Bandeau

    /// La même carte que le carrousel de l'accueil : coins arrondis à 32,
    /// marge de 40pt, ombre portée — avec un liseré rose (l'accent de
    /// l'app) en plus. À l'intérieur, la même disposition que
    /// `HeroContentOverlay` : l'image remplit la carte, un dégradé
    /// l'assombrit vers le bas, le texte est ancré en bas à gauche.
    private var hero: some View {
        GeometryReader { geo in
            let cardHeight = min(geo.size.width * 9 / 16, heroMaxHeight)

            ZStack(alignment: .bottomLeading) {
                JellyfinImageView.backdrop(item: item, width: 1920)
                    .scaledToFill()
                    .frame(width: geo.size.width, height: cardHeight)
                    .clipped()

                LinearGradient(
                    colors: [.clear, .black.opacity(0.4), .black.opacity(0.85)],
                    startPoint: .center, endPoint: .bottom
                )

                info
                    .padding(.leading, 50)
                    .padding(.trailing, 28)
                    .padding(.bottom, 44)
            }
            .frame(width: geo.size.width, height: cardHeight)
            .clipShape(RoundedRectangle(cornerRadius: heroCornerRadius))
            .overlay(
                RoundedRectangle(cornerRadius: heroCornerRadius)
                    .stroke(Color.mediaAccent.opacity(0.9), lineWidth: 1.5)
            )
            .shadow(color: .black.opacity(0.5), radius: 30, y: 15)
        }
        .padding(.horizontal, 40)
        .frame(height: heroMaxHeight)
    }

    // MARK: Bloc d'informations

    private var info: some View {
        VStack(alignment: .leading, spacing: 16) {
            Text(item.name)
                .font(.clashDisplay(.bold, size: 40))
                .foregroundColor(.white)
                .multilineTextAlignment(.leading)
                .fixedSize(horizontal: false, vertical: true)
                .lineLimit(2)
                .shadow(color: .black.opacity(0.7), radius: 6, y: 3)
                .frame(maxWidth: infoMaxWidth, alignment: .leading)

            metaRow

            if let overview = item.overview, !overview.isEmpty {
                synopsis(overview)
            }

            actions
        }
    }

    /// `2026 · ★ 7,4 · Animation · 1h 43m`, la note dans une pastille pleine.
    private var metaRow: some View {
        HStack(spacing: 12) {
            if let year = item.productionYear {
                metaText("\(year)")
                separator
            }

            if let rating = item.communityRating {
                HStack(spacing: 5) {
                    Image(systemName: "star.fill")
                        .font(.system(size: 12))
                    Text(String(format: "%.1f", rating).replacingOccurrences(of: ".", with: ","))
                        .font(.clashDisplay(.semibold, size: 16))
                }
                .foregroundColor(Color(hex: 0x191218))
                .padding(.horizontal, 14)
                .padding(.vertical, 8)
                .background(Color.mediaAccent, in: RoundedRectangle(cornerRadius: 10))

                separator
            }

            if let genre = item.genres?.first {
                metaText(genre)
                separator
            }

            if let duration = item.formattedDuration {
                metaText(duration)
            }
        }
    }

    private func metaText(_ text: String) -> some View {
        Text(text)
            .font(.clashDisplay(.regular, size: 17))
            .foregroundColor(.white)
    }

    private var separator: some View {
        Text("·")
            .font(.clashDisplay(.regular, size: 17))
            .foregroundColor(.white.opacity(0.85))
    }

    private func synopsis(_ overview: String) -> some View {
        VStack(alignment: .leading, spacing: 8) {
            Text(overview)
                .font(.clashDisplay(.regular, size: 16))
                .foregroundColor(.white)
                .lineSpacing(6)
                .lineLimit(vm.isOverviewExpanded ? nil : 3)
                .multilineTextAlignment(.leading)
                .fixedSize(horizontal: false, vertical: true)
                .animation(.easeInOut(duration: 0.2), value: vm.isOverviewExpanded)

            Button(vm.isOverviewExpanded ? "Réduire" : "Lire la suite") {
                withAnimation(.easeInOut(duration: 0.25)) { vm.isOverviewExpanded.toggle() }
            }
            .font(.clashDisplay(.medium, size: 15))
            .foregroundColor(.white)
            .buttonStyle(.plain)
        }
        .frame(maxWidth: infoMaxWidth, alignment: .leading)
    }

    /// Bouton Lecture à sa taille naturelle puis le cœur en bouton circulaire.
    /// Sur mobile ce bouton s'étire pleine largeur d'écran ; sur un écran
    /// d'ordinateur, à côté d'un bandeau de plus de mille pixels, l'étirer
    /// pareillement produirait un bouton absurdement long — il garde donc la
    /// taille de son contenu, comme les autres boutons de la fiche.
    ///
    /// La forme et le matériau reprennent `SpatialButton` (style Primary) du
    /// mobile à l'identique : un rectangle à coins arrondis de 14pt — pas une
    /// pilule — avec un dégradé qui éclaircit le haut (le bouton a l'air
    /// « bombé », comme une touche physique) et une bordure directionnelle
    /// claire en haut, sombre en bas.
    private var actions: some View {
        HStack(spacing: 14) {
            Button(action: onPlay) {
                HStack(spacing: 10) {
                    Image(systemName: "play.fill")
                        .font(.system(size: 15, weight: .bold))
                    Text("Lecture")
                        .font(.clashDisplay(.semibold, size: 15))
                }
                .foregroundColor(Color(hex: 0x191218))
                .padding(.horizontal, 26)
                .padding(.vertical, 14)
                .background(Color.mediaAccent, in: RoundedRectangle(cornerRadius: 14))
                .overlay(
                    // Reflet spéculaire : simule le dégradé 3 tons de
                    // `SpatialButton` (accent éclairci → accent → accent) en
                    // posant un voile blanc qui s'estompe sur la moitié haute.
                    RoundedRectangle(cornerRadius: 14)
                        .fill(
                            LinearGradient(
                                stops: [
                                    .init(color: .white.opacity(0.30), location: 0),
                                    .init(color: .clear, location: 0.5),
                                ],
                                startPoint: .top, endPoint: .bottom
                            )
                        )
                )
                .overlay(
                    RoundedRectangle(cornerRadius: 14)
                        .stroke(
                            LinearGradient(
                                colors: [.white.opacity(0.20), .black.opacity(0.15)],
                                startPoint: .top, endPoint: .bottom
                            ), lineWidth: 1)
                )
                .shadow(
                    color: .black.opacity(isHoveringPlay ? 0.30 : 0.20),
                    radius: isHoveringPlay ? 16 : 12, y: 4)
            }
            .buttonStyle(.plain)
            .scaleEffect(isHoveringPlay ? 1.02 : 1.0)
            .animation(.spring(response: 0.3), value: isHoveringPlay)
            .onHover { isHoveringPlay = $0 }

            // Cœur : même matériau « verre obsidienne » que les pilules et
            // les lignes d'épisode (`obsidianGlass` côté mobile) — pas une
            // surface interactive pleine.
            Button(action: toggleFavorite) {
                Image(systemName: isFavorite ? "heart.fill" : "heart")
                    .font(.system(size: 18))
                    .foregroundColor(.white)
                    .frame(width: 52, height: 52)
                    .background(Color.black.opacity(0.88), in: Circle())
                    .overlay(Circle().strokeBorder(.white.opacity(0.8), lineWidth: 1))
            }
            .buttonStyle(.plain)
            .accessibilityLabel(isFavorite ? "Retirer des favoris" : "Ajouter aux favoris")
            .scaleEffect(favoriteScale)
        }
    }

    private func toggleFavorite() {
        let newValue = !isFavorite
        withAnimation(.spring(response: 0.3, dampingFraction: 0.5)) {
            isFavorite = newValue
            favoriteScale = 1.25
        }
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.2) {
            withAnimation(.spring(response: 0.3, dampingFraction: 0.6)) { favoriteScale = 1.0 }
        }

        Task {
            let userId = Session.userId
            do {
                if newValue {
                    try await JellyfinAPI.shared.addFavorite(itemId: item.id, userId: userId)
                } else {
                    try await JellyfinAPI.shared.removeFavorite(itemId: item.id, userId: userId)
                }
                NotificationCenter.default.post(
                    name: FavoritesViewModel.favoritesChangedNotification, object: nil)
            } catch {
                await MainActor.run { withAnimation { isFavorite = !newValue } }
            }
        }
    }
}

// MARK: - Onglets en pilules

struct ObsidianTabPills: View {
    @Binding var selectedTab: DetailTab

    var body: some View {
        HStack(spacing: 12) {
            ForEach(DetailTab.allCases, id: \.self) { tab in
                ObsidianPill(
                    label: tab.rawValue,
                    isSelected: selectedTab == tab
                ) {
                    withAnimation(.snappy) { selectedTab = tab }
                }
            }
        }
    }
}

/// Pilule d'onglet : même verre obsidienne que le reste du skin — le mobile
/// ne change pas le fond d'une pilule sélectionnée, seul son contour
/// s'accentue et son texte passe en blanc plein (au lieu de ~55 %).
struct ObsidianPill: View {
    let label: String
    var icon: String? = nil
    let isSelected: Bool
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            HStack(spacing: 8) {
                if let icon {
                    Image(systemName: icon)
                        .font(.system(size: 13))
                }
                Text(label)
                    .font(.clashDisplay(isSelected ? .semibold : .medium, size: 15))
            }
            .foregroundColor(isSelected ? .textPrimary : .textTertiary)
            .padding(.horizontal, 22)
            .padding(.vertical, 12)
            .cinemaGlassStyle(radius: 50, shadow: false)
            .overlay(
                Capsule()
                    .stroke(isSelected ? Color.appAccent : Color.clear, lineWidth: 1.5)
            )
        }
        .buttonStyle(.plain)
    }
}

// MARK: - Sélecteur de saison

/// Une pilule par saison — pas un menu déroulant. Le mobile n'a pas de
/// `Menu` : chaque saison est visible et se choisit d'un tap direct.
///
/// Pas de défilement horizontal non plus : sur mobile le `LazyRow` qui
/// défile est une contrainte de largeur d'écran, pas un choix de design —
/// avec l'espace d'un écran d'ordinateur, mieux vaut montrer toutes les
/// saisons d'un coup (une poignée en pratique) qu'imposer un geste de
/// défilement absent du reste de l'interface, et laisser la rangée garder
/// sa largeur naturelle au lieu de s'étirer et d'isoler le badge qui suit.
struct ObsidianSeasonSelector: View {
    let seasons: [Season]
    let selectedSeason: Season?
    let onSeasonChange: (Season) -> Void

    var body: some View {
        HStack(spacing: 10) {
            ForEach(seasons) { season in
                let isSelected = season.id == selectedSeason?.id
                Button(action: { onSeasonChange(season) }) {
                    HStack(spacing: 8) {
                        Image(systemName: "calendar")
                            .font(.system(size: 13))
                            .foregroundColor(.textTertiary)
                        Text(season.name)
                            .font(.clashDisplay(isSelected ? .semibold : .regular, size: 15))
                    }
                    .foregroundColor(isSelected ? .textPrimary : .textTertiary)
                    .padding(.horizontal, 18)
                    .padding(.vertical, 11)
                    .cinemaGlassStyle(radius: 50, shadow: false)
                    .overlay(
                        Capsule().stroke(isSelected ? Color.appAccent : Color.clear, lineWidth: 1)
                    )
                }
                .buttonStyle(.plain)
            }
        }
    }
}

// MARK: - Carte d'épisode

/// Une grille de cartes, pas une liste : vignette en 16:9 en haut, repères
/// et titre en dessous. La ligne pleine largeur d'une première version
/// laissait l'essentiel d'un écran large vide à droite du texte ; la carte
/// se répète en 2 à 4 colonnes selon la largeur disponible, comme la grille
/// du skin Cinéma.
struct ObsidianEpisodeCard: View {
    let episode: JellyfinItem
    var onPlay: () -> Void = {}
    var onDetail: () -> Void = {}

    @State private var isHovered = false
    @State private var isMarkedPlayed: Bool? = nil
    @State private var playFocused = false
    @FocusState private var cardFocused: Bool

    private var isWatched: Bool {
        isMarkedPlayed ?? (episode.userData?.played ?? false)
    }

    var body: some View {
        ZStack(alignment: .topLeading) {
            Button(action: onPlay) {
                cardContent
            }
            .buttonStyle(.plain)
            .focused($cardFocused)
            .accessibilityLabel(episode.accessibilityDescription)
            .accessibilityHint("Lance l'épisode")
            .accessibilityAction(named: Text("Voir les détails")) { onDetail() }
            .overlay {
                RoundedRectangle(cornerRadius: 14, style: .continuous)
                    .strokeBorder(.black, lineWidth: 4)
                    .overlay(RoundedRectangle(cornerRadius: 14, style: .continuous)
                        .strokeBorder(.white, lineWidth: 2))
                    .opacity(cardFocused ? 1 : 0)
                    .allowsHitTesting(false)
            }

            GeometryReader { geo in
                let mediaRadius = ThemeManager.shared.palette.mediaCornerRadius
                let inset: CGFloat = 8
                let thumbnailWidth = max(0, geo.size.width - 20)
                let thumbnailHeight = thumbnailWidth * 9 / 16
                VStack {
                    Spacer(minLength: 0)
                    ObsidianPlayButton(
                        title: episode.progressValue > 0 ? "Reprendre" : "Regarder",
                        radius: obsidianActionRadius(mediaRadius: mediaRadius, inset: inset, height: 36),
                        action: onPlay,
                        onFocusChange: { playFocused = $0 }
                    )
                    .padding(.horizontal, inset)
                    .padding(.bottom, episode.progressValue > 0 ? 11 : 8)
                }
                .frame(width: thumbnailWidth, height: thumbnailHeight)
                .background(alignment: .bottom) {
                    LinearGradient(colors: [.clear, .black.opacity(0.86)],
                                   startPoint: .center, endPoint: .bottom)
                        .padding(.bottom, episode.progressValue > 0 ? 3 : 0)
                        .allowsHitTesting(false)
                }
                .clipShape(RoundedRectangle(cornerRadius: mediaRadius, style: .continuous))
                .offset(x: 10, y: 10)
                .obsidianActionVisibility(isHovered || cardFocused || playFocused)
            }
        }
        .onHover { isHovered = $0 }
        .contextMenu {
            Button(action: onPlay) {
                Label(episode.progressValue > 0 ? "Reprendre" : "Lire", systemImage: "play.fill")
            }
            Button(action: onDetail) {
                Label("Voir les détails", systemImage: "info.circle")
            }
            Divider()
            Button(action: markPlayed) { Label("Marquer comme vu", systemImage: "eye") }
            Button(action: markUnplayed) {
                Label("Marquer comme non vu", systemImage: "eye.slash")
            }
        }
    }

    private var cardContent: some View {
        VStack(alignment: .leading, spacing: 10) {
            thumbnail

            VStack(alignment: .leading, spacing: 4) {
                HStack(spacing: 8) {
                    if let formatted = episode.formattedEpisode {
                        Text(formatted)
                            .font(.clashDisplay(.medium, size: 13))
                            .foregroundColor(.appAccent)
                    }
                    if let duration = episode.formattedDuration {
                        Text(duration)
                            .font(.clashDisplay(.regular, size: 13))
                            .foregroundColor(.textTertiary)
                    }
                    Spacer(minLength: 4)
                    watchedIndicator
                }

                Text(episode.name)
                    .font(.clashDisplay(.semibold, size: 16))
                    .foregroundColor(.textPrimary)
                    .lineLimit(1)

                if let overview = episode.overview, !overview.isEmpty {
                    Text(overview)
                        .font(.clashDisplay(.regular, size: 13))
                        .foregroundColor(.textSecondary)
                        .lineLimit(2)
                }
            }
        }
        .padding(10)
        // Même verre obsidienne (rayon 14, sans ombre) que côté mobile —
        // le survol se contente d'éclaircir légèrement le verre, une
        // nuance que le tactile n'a pas besoin d'exprimer.
        .cinemaGlassStyle(radius: 14, shadow: false)
        .brightness(isHovered ? 0.03 : 0)
        .contentShape(Rectangle())
    }

    private var thumbnail: some View {
        GeometryReader { geo in
            ZStack {
                JellyfinImageView.episodeThumbnail(item: episode, width: 480)
                    .aspectRatio(contentMode: .fill)
                    .frame(width: geo.size.width, height: geo.size.height)
                    .clipped()

                // Pastille de lecture, comme sur mobile : toujours présente,
                // elle se renforce au survol plutôt que d'apparaître d'un coup.
                Circle()
                    .fill(Color.black.opacity(0.78))
                    .frame(width: 38, height: 38)
                    .overlay(
                        Image(systemName: "play.fill")
                            .font(.system(size: 14))
                            .foregroundColor(.white)
                    )
                    .opacity(isHovered || cardFocused || playFocused ? 0 : 1)
                    .accessibilityHidden(true)

                if episode.progressValue > 0 {
                    VStack {
                        Spacer()
                        ZStack(alignment: .leading) {
                            Rectangle().fill(Color.white.opacity(0.25))
                            Rectangle()
                                .fill(Color.mediaAccent)
                                .frame(width: geo.size.width * episode.progressValue)
                        }
                        .frame(height: 3)
                    }
                }
            }
        }
        .aspectRatio(16.0 / 9.0, contentMode: .fit)
        .clipShape(RoundedRectangle(cornerRadius: ThemeManager.shared.palette.mediaCornerRadius, style: .continuous))
    }

    private var watchedIndicator: some View {
        Group {
            if isWatched {
                Image(systemName: "checkmark.circle.fill")
                    .font(.system(size: 15))
                    .foregroundColor(.appAccent)
            } else {
                Circle()
                    .stroke(Color.white.opacity(0.18), lineWidth: 1.3)
                    .frame(width: 15, height: 15)
            }
        }
    }

    private func markPlayed() {
        Task {
            try? await JellyfinAPI.shared.markPlayed(
                itemId: episode.id, userId: Session.userId)
            await MainActor.run {
                isMarkedPlayed = true
                NotificationCenter.default.post(name: .refreshContent, object: nil)
            }
        }
    }

    private func markUnplayed() {
        Task {
            try? await JellyfinAPI.shared.markUnplayed(
                itemId: episode.id, userId: Session.userId)
            await MainActor.run {
                isMarkedPlayed = false
                NotificationCenter.default.post(name: .refreshContent, object: nil)
            }
        }
    }
}
