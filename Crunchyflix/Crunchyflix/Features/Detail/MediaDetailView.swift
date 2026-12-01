import Observation
import Kingfisher
import SwiftUI

// MARK: - Design System

/// Centralized layout constants for consistent spacing and sizing
///
/// Pas `private` : `ObsidianDetailComponents.swift` s'y aligne pour que le
/// bloc de titre du bandeau retombe sur la même colonne que le contenu en
/// dessous, quelle que soit la largeur de la fenêtre.
enum LayoutMetrics {
    // Spacing (original values)
    static let sectionSpacing: CGFloat = 24
    static let itemSpacing: CGFloat = 16
    static let compactSpacing: CGFloat = 8
    static let largeSpacing: CGFloat = 32

    // Sizing - Poster (Matched to MovieDetailView)
    static let posterWidth: CGFloat = 260  // Was 220
    static let posterHeight: CGFloat = 390  // Was 330

    // Sizing - Cards (original values, NOT increased)
    static let episodeCardMinWidth: CGFloat = 300  // Original
    static let personCardWidth: CGFloat = 100  // Original

    // Typography - Titles (~1.25x increase for hero section only)
    static let titleSize: CGFloat = 44  // Was 36, ~1.2x
    static let descriptionSize: CGFloat = 17  // Was 15, slight increase
    static let sectionTitleSize: CGFloat = 18  // Original
    static let buttonTextSize: CGFloat = 16  // Original
    static let readMoreSize: CGFloat = 14  // Original

    // Content constraints
    static let contentMaxWidth: CGFloat = 1400  // Original

    // Corner Radius (original values)
    static let cardRadius: CGFloat = 12
    static let buttonRadius: CGFloat = 22

    // Padding (original values)
    static let horizontalPadding: CGFloat = 24
    static let verticalPadding: CGFloat = 20
}

// MARK: - Detail Tabs Enum

enum DetailTab: String, CaseIterable {
    case episodes = "Épisodes"
    case videos = "Vidéos"
    case similar = "Similaires"
    case cast = "Casting"
}

// MARK: - 1. View Model (Logic Layer)

@MainActor
@Observable
final class MediaDetailViewModel {
    // MARK: - State Properties
    var selectedTab: DetailTab = .episodes
    var selectedSeason: Season?
    var seasons: [Season] = []
    var episodes: [JellyfinItem] = []
    var seriesDetails: JellyfinItem?
    var similarItems: [JellyfinItem] = []
    var trailers: [JellyfinItem] = []

    // UI States
    var isLoadingDetails = true
    var isLoadingEpisodes = false
    var isLoadingSimilar = false
    var isLoadingTrailers = false
    var isOverviewExpanded = false

    // MARK: - Dependencies
    private let api: JellyfinAPI
    private let userId: String

    // MARK: - Computed
    /// Returns full details if available, otherwise falls back to the list item
    func displayItem(fallback: JellyfinItem) -> JellyfinItem {
        seriesDetails ?? fallback
    }

    // MARK: - Initialization
    // MARK: - Initialization
    init() {
        self.api = JellyfinAPI.shared
        self.userId = Session.userId
    }

    // MARK: - Actions

    func loadInitialData(item: JellyfinItem) async {
        isLoadingDetails = true
        let seriesId = item.seriesId ?? item.id

        do {
            // Parallel execution for performance
            async let detailsTask = api.getItemDetails(itemId: seriesId, userId: userId)
            async let seasonsTask = api.getSeasons(seriesId: seriesId, userId: userId)

            let (details, fetchedSeasons) = try await (detailsTask, seasonsTask)

            self.seriesDetails = details
            self.seasons = fetchedSeasons

            // Auto-select first season
            if let firstSeason = fetchedSeasons.first {
                await selectSeason(firstSeason, seriesId: seriesId)
            }
        } catch {
            Logger.error("Failed to load initial data: \(error)")
        }

        isLoadingDetails = false
    }

    /// - Parameter silent: en mode silencieux, `isLoadingEpisodes` n'est pas
    ///   remis à `true`. Au retour du lecteur, la liste d'épisodes disparaissait
    ///   derrière un spinner avant de revenir — exactement l'effet que le
    ///   « rafraîchissement silencieux » cherchait à éviter (RFR-07).
    func selectSeason(_ season: Season, seriesId: String? = nil, silent: Bool = false) async {
        guard let sId = seriesId ?? seriesDetails?.id else { return }

        selectedSeason = season
        if !silent { isLoadingEpisodes = true }

        do {
            self.episodes = try await api.getEpisodes(
                seriesId: sId,
                seasonId: season.id,
                userId: userId
            )
        } catch {
            Logger.error("Failed to load episodes: \(error)")
        }

        if !silent { isLoadingEpisodes = false }
    }

    /// Recharge la fiche complète après une lecture : épisodes ET détails de la
    /// série (le décompte d'épisodes non vus vit dans `seriesDetails`).
    func silentRefresh(fallbackSeriesId: String) async {
        let sId = seriesDetails?.id ?? fallbackSeriesId

        if let season = selectedSeason {
            await selectSeason(season, seriesId: sId, silent: true)
        }

        if let refreshed = try? await api.getItemDetails(itemId: sId, userId: userId) {
            seriesDetails = refreshed
        }
    }

    func loadSimilar(itemId: String) async {
        guard similarItems.isEmpty else { return }  // Cache check
        isLoadingSimilar = true

        do {
            similarItems = try await api.getSimilarItems(
                itemId: itemId,
                userId: userId,
                limit: 12
            )
        } catch {
            Logger.error("Failed to load similar items: \(error)")
        }
        isLoadingSimilar = false
    }

    func loadTrailers(itemId: String) async {
        guard trailers.isEmpty else { return }  // Cache check
        isLoadingTrailers = true

        do {
            trailers = try await api.getLocalTrailers(
                itemId: itemId,
                userId: userId
            )
        } catch {
            Logger.error("Failed to load trailers: \(error)")
        }
        isLoadingTrailers = false
    }
}

// MARK: - 2. Main View

struct MediaDetailView: View {
    let item: JellyfinItem
    var onDismiss: () -> Void = {}

    // ViewModel Ownership
    @State private var vm = MediaDetailViewModel()

    // Player State
    @State private var showPlayer = false
    @State private var itemToPlay: JellyfinItem?

    /// Pistes retenues dans la fiche de l'épisode, transmises au lecteur.
    /// Elles étaient reçues par `onPlay` puis abandonnées sur place.
    @State private var pendingAudioIndex: Int?
    @State private var pendingSubtitleIndex: Int?

    // Actor Filmography State (Cross-Linking)
    @State private var selectedPerson: Person?

    // Episode Detail Overlay State
    @State private var selectedEpisodeForDetail: JellyfinItem?

    /// Habillage actif. Il décide de la structure de la page, pas seulement
    /// de ses couleurs.
    private var isObsidian: Bool {
        ThemeManager.shared.currentSkin == .obsidian
    }

    var body: some View {
        ZStack {
            // Main content
            ScrollView(.vertical, showsIndicators: false) {
                // Les deux habillages n'ont pas la même anatomie : « Cinéma »
                // pose l'affiche à gauche et le texte à droite dans une colonne
                // bornée, « Obsidian Remote » ouvre sur un bandeau pleine
                // largeur surmonté d'un titre centré. Le bandeau doit donc
                // déborder de la marge horizontale, d'où les deux branches
                // plutôt qu'un simple échange d'en-tête.
                if isObsidian {
                    VStack(spacing: 0) {
                        ObsidianDetailHeader(
                            item: vm.displayItem(fallback: item),
                            vm: vm,
                            onPlay: { playFirstEpisode() }
                        )

                        contentForSelectedTab
                            .padding(.horizontal, LayoutMetrics.horizontalPadding)
                            .frame(maxWidth: LayoutMetrics.contentMaxWidth, alignment: .center)
                            .frame(maxWidth: .infinity)
                            .padding(.top, 40)
                            .padding(.bottom, 60)
                    }
                } else {
                    VStack(spacing: 0) {
                        DetailHeaderView(
                            item: vm.displayItem(fallback: item),
                            vm: vm,
                            accentColor: Color.appAccent,
                            onPlay: { playFirstEpisode() }
                        )
                        .padding(.top, LayoutMetrics.verticalPadding)

                        // Tab Content Switcher
                        contentForSelectedTab
                            .padding(.top, LayoutMetrics.largeSpacing)
                            .padding(.bottom, 60)
                    }
                    .padding(.horizontal, LayoutMetrics.horizontalPadding)
                    // Constrain width on large screens and center
                    .frame(maxWidth: LayoutMetrics.contentMaxWidth, alignment: .center)
                    .frame(maxWidth: .infinity)
                }
            }
            .background {
                if isObsidian {
                    // Le fond prend la couleur dominante de l'affiche.
                    AmbientMist(item: vm.displayItem(fallback: item))
                } else {
                    BackdropView(item: vm.displayItem(fallback: item), accentColor: Color.appAccent)
                }
            }
            // Floating back button using safeAreaInset
            .safeAreaInset(edge: .top, alignment: .leading, spacing: 0) {
                FloatingBackButton(action: onDismiss)
            }
            .ignoresSafeArea(edges: .top)
            .task {
                await vm.loadInitialData(item: item)
            }

            // Video Player Overlay
            if showPlayer, let episode = itemToPlay {
                VideoPlayerView(
                    item: episode,
                    onDismiss: {
                        withAnimation(.easeInOut(duration: 0.3)) {
                            showPlayer = false
                            itemToPlay = nil
                        }
                        // Le bouton retour et la touche Échap ne déclenchaient
                        // rien : la page derrière la fiche ignorait tout de ce
                        // qui venait de se passer (RFR-02).
                        NotificationCenter.default.post(name: .refreshContent, object: nil)
                    },
                    onPlaybackEnded: {
                        // `onPlaybackEnded` n'est appelé qu'après la réponse du
                        // serveur (RFR-05) : plus besoin de dormir 500 ms.
                        Task {
                            await vm.silentRefresh(fallbackSeriesId: item.seriesId ?? item.id)
                            NotificationCenter.default.post(name: .refreshContent, object: nil)
                        }
                    },
                    allEpisodes: vm.episodes,
                    onPlayNext: { nextEpisode in
                        playEpisode(nextEpisode)
                    },
                    onPlayPrevious: { prevEpisode in
                        playEpisode(prevEpisode)
                    },
                    preferredAudioIndex: pendingAudioIndex,
                    preferredSubtitleIndex: pendingSubtitleIndex
                )
                // CRITICAL: Force view recreation when episode changes (so @State viewModel is recreated)
                .id(episode.id)
                .transition(.opacity)
                .zIndex(100)
            }

            // Episode Detail Custom Overlay
            if let episode = selectedEpisodeForDetail {
                ZStack {
                    Color.black.opacity(0.6)
                        .ignoresSafeArea()
                        .onTapGesture {
                            withAnimation(.spring(response: 0.4, dampingFraction: 0.9)) {
                                selectedEpisodeForDetail = nil
                            }
                        }

                    EpisodeDetailSheet(
                        episode: episode,
                        onDismiss: {
                            withAnimation(.spring(response: 0.4, dampingFraction: 0.9)) {
                                selectedEpisodeForDetail = nil
                            }
                        },
                        onPlay: { audioIdx, subIdx in
                            withAnimation(.spring(response: 0.4, dampingFraction: 0.9)) {
                                selectedEpisodeForDetail = nil
                            }
                            DispatchQueue.main.asyncAfter(deadline: .now() + 0.3) {
                                playEpisode(
                                    episode, audioIndex: audioIdx, subtitleIndex: subIdx)
                            }
                        }
                    )
                    .clipShape(RoundedRectangle(cornerRadius: 16))
                    .shadow(color: .black.opacity(0.3), radius: 30, x: 0, y: 15)
                    // Keep it extremely large in the ZStack. EpisodeDetailSheet itself has the 80% width logic
                    .padding(40)
                    .transition(.move(edge: .bottom).combined(with: .opacity).combined(with: .scale(scale: 0.95)))
                }
                .zIndex(90)
            }

            // Person Filmography Overlay (Actor Cross-Linking)
            if let person = selectedPerson {
                PersonFilmographyView(
                    person: person,
                    onDismiss: {
                        withAnimation(.easeInOut(duration: 0.3)) {
                            selectedPerson = nil
                        }
                    },
                    onItemSelected: { selectedItem in
                        // Fermer la filmographie et ouvrir l'item sélectionné
                        // Note: L'item est affiché dans une nouvelle navigation
                        selectedPerson = nil
                        // Pour une meilleure UX, on pourrait utiliser une navigation stack
                    }
                )
                .transition(.opacity)
                .zIndex(50)
            }
        }
        // MARK: - Keyboard Shortcuts
        .focusable()
        .focusEffectDisabled()
        .onKeyPress(.escape) {
            if showPlayer {
                // If player is showing, close player first
                withAnimation(.easeInOut(duration: 0.3)) {
                    showPlayer = false
                    itemToPlay = nil
                }
            } else {
                // Otherwise dismiss the detail view
                onDismiss()
            }
            return .handled
        }
    }

    // MARK: - Play Actions

    /// Smart Play: Joue le prochain épisode non-vu (Next Up) ou le premier épisode si la série n'a jamais été commencée
    private func playFirstEpisode() {
        Task {
            let seriesId = item.seriesId ?? item.id
            let userId = Session.userId

            // 1. Essayer de récupérer le "Next Up" (prochain épisode non-vu)
            if let nextUp = try? await JellyfinAPI.shared.getNextUpForSeries(
                seriesId: seriesId, userId: userId)
            {
                // Trouver et sélectionner la bonne saison si besoin
                // Note: Pour un épisode, parentId pointe vers la saison
                if let episodeSeasonId = nextUp.parentId,
                    let season = vm.seasons.first(where: { $0.id == episodeSeasonId })
                {
                    if vm.selectedSeason?.id != episodeSeasonId {
                        await vm.selectSeason(season)
                    }
                }
                playEpisode(nextUp)
                return
            }

            // 2. Fallback: Pas de Next Up, donc série jamais commencée -> jouer S01E01
            if let firstEpisode = vm.episodes.first {
                playEpisode(firstEpisode)
            } else if let season = vm.seasons.first {
                // Charger la première saison et jouer le premier épisode
                await vm.selectSeason(season)
                if let episode = vm.episodes.first {
                    playEpisode(episode)
                }
            }
        }
    }

    /// Lance un épisode.
    ///
    /// `audioIndex` / `subtitleIndex` ne sont fournis que lorsque la lecture
    /// part de la fiche détaillée, où l'utilisateur a pu choisir ses pistes.
    /// Ailleurs (épisode suivant, précédent, clic direct) on laisse le lecteur
    /// appliquer les pistes par défaut du fichier.
    private func playEpisode(
        _ episode: JellyfinItem,
        audioIndex: Int? = nil,
        subtitleIndex: Int? = nil
    ) {
        pendingAudioIndex = audioIndex
        pendingSubtitleIndex = subtitleIndex
        itemToPlay = episode
        showPlayer = true
    }

    @ViewBuilder
    private var contentForSelectedTab: some View {
        switch vm.selectedTab {
        case .episodes:
            EpisodesTabContent(
                seasons: vm.seasons,
                selectedSeason: $vm.selectedSeason,
                episodes: vm.episodes,
                isLoading: vm.isLoadingEpisodes,
                onSeasonChange: { season in
                    Task { await vm.selectSeason(season) }
                },
                onEpisodePlay: { episode in
                    playEpisode(episode)
                },
                selectedEpisodeForDetail: $selectedEpisodeForDetail
            )
        case .videos:
            TrailersTabContent(
                trailers: vm.trailers,
                remoteTrailers: vm.displayItem(fallback: item).remoteTrailers ?? [],
                isLoading: vm.isLoadingTrailers,
                onLoadTrigger: {
                    Task { await vm.loadTrailers(itemId: item.seriesId ?? item.id) }
                }
            )
        case .similar:
            SimilarContentView(
                items: vm.similarItems,
                isLoading: vm.isLoadingSimilar,
                onLoadTrigger: {
                    Task { await vm.loadSimilar(itemId: item.id) }
                }
            )
        case .cast:
            CastGridView(
                item: vm.displayItem(fallback: item),
                onPersonSelected: { person in
                    selectedPerson = person
                }
            )
        }
    }
}

// MARK: - 3. Header View

struct DetailHeaderView: View {
    let item: JellyfinItem
    @Bindable var vm: MediaDetailViewModel
    var accentColor: Color = .clear
    var onPlay: () -> Void = {}
    @State private var isHoveringPlay = false
    @State private var isFavorite: Bool = false
    @State private var favoriteScale: CGFloat = 1.0

    var body: some View {
        VStack(spacing: LayoutMetrics.largeSpacing) {
            // Enforce horizontal center layout to sit next to large posters seamlessly
            HStack(alignment: .center, spacing: 40) {
                StickerPosterView(
                    item: item,
                    width: LayoutMetrics.posterWidth,
                    height: LayoutMetrics.posterHeight,
                    cornerRadius: LayoutMetrics.cardRadius
                )
                infoColumn
            }

            // Tab Navigation
            DetailTabBar(selectedTab: $vm.selectedTab)
        }
        .onAppear {
            isFavorite = item.userData?.isFavorite ?? false
        }
    }

    private var infoColumn: some View {
        VStack(alignment: .leading, spacing: LayoutMetrics.itemSpacing) {
            MetadataTagsRow(item: item)

            Text(item.name)
                .font(.clashDisplay(.bold, size: LayoutMetrics.titleSize))
                .foregroundColor(.textPrimary)
                .fixedSize(horizontal: false, vertical: true)

            if let overview = item.overview {
                overviewSection(overview)
            }

            actionButtons
                .padding(.top, LayoutMetrics.compactSpacing)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    @ViewBuilder
    private func overviewSection(_ overview: String) -> some View {
        VStack(alignment: .leading, spacing: 10.0) {
            Text("Synopsis")
                .font(Font.clashDisplay(.bold, size: 16.0))
                .foregroundColor(Color.textPrimary)

            Text(overview)
                .font(.clashDisplay(.regular, size: LayoutMetrics.descriptionSize))
                .foregroundColor(Color.textSecondary)
                .lineLimit(vm.isOverviewExpanded ? nil : 4)
                .lineSpacing(6.0)
                .animation(.easeInOut(duration: 0.2), value: vm.isOverviewExpanded)

            Button(vm.isOverviewExpanded ? "Réduire" : "Lire la suite") {
                withAnimation(.easeInOut(duration: 0.25)) {
                    vm.isOverviewExpanded.toggle()
                }
            }
            .font(.clashDisplay(.medium, size: LayoutMetrics.readMoreSize))
            .foregroundColor(Color.appAccent)
            .buttonStyle(.plain)
        }
        .frame(maxWidth: 1000.0, alignment: .leading)
    }

    private var actionButtons: some View {
        HStack(spacing: LayoutMetrics.itemSpacing) {
            // Primary Action: Play Button
            Button(action: onPlay) {
                HStack(spacing: 12) {
                    Image(systemName: "play.fill")
                        .font(.clashDisplay(.regular, size: 18))
                    Text("Lecture")
                        .font(.clashDisplay(.semibold, size: LayoutMetrics.buttonTextSize))
                }
                .foregroundColor(Color(red: 0.11, green: 0.11, blue: 0.12))
                .padding(.horizontal, 36)
                .padding(.vertical, 18)
                .background(Color.appAccent, in: Capsule())
                .shadow(
                    color: isHoveringPlay ? Color.appAccent.opacity(0.5) : .clear,
                    radius: 18
                )
            }
            .buttonStyle(.plain)
            .scaleEffect(isHoveringPlay ? 1.03 : 1.0)
            .animation(.spring(response: 0.3), value: isHoveringPlay)
            .onHover { isHoveringPlay = $0 }

            // Favorite Button
            SecondaryActionButton(
                iconName: isFavorite ? "heart.fill" : "heart",
                activeColor: isFavorite ? Color.appAccent : .textPrimary,
                action: { toggleFavorite() }
            )
            .scaleEffect(favoriteScale)

            // Add to list
            SecondaryActionButton(iconName: "plus", activeColor: .textPrimary, action: {})
        }
    }

    // MARK: - Favorite Toggle

    private func toggleFavorite() {
        let newValue = !isFavorite
        withAnimation(.spring(response: 0.3, dampingFraction: 0.5)) {
            isFavorite = newValue
            favoriteScale = 1.3
        }
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.2) {
            withAnimation(.spring(response: 0.3, dampingFraction: 0.6)) {
                favoriteScale = 1.0
            }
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
                await MainActor.run {
                    withAnimation { isFavorite = !newValue }
                }
            }
        }
    }
}

// MARK: - 4. Tab Content Components

struct EpisodesTabContent: View {
    let seasons: [Season]
    @Binding var selectedSeason: Season?
    let episodes: [JellyfinItem]
    let isLoading: Bool
    var onSeasonChange: (Season) -> Void
    var onEpisodePlay: (JellyfinItem) -> Void = { _ in }

    @Binding var selectedEpisodeForDetail: JellyfinItem?

    // Remaining episodes count
    private var remainingEpisodes: Int {
        episodes.filter { !($0.userData?.played == true) }.count
    }

    private var isObsidian: Bool {
        ThemeManager.shared.currentSkin == .obsidian
    }

    var body: some View {
        VStack(alignment: .leading, spacing: LayoutMetrics.sectionSpacing) {
            // Season Selector with remaining count
            HStack(spacing: 16) {
                if seasons.count > 1 {
                    if isObsidian {
                        ObsidianSeasonSelector(
                            seasons: seasons,
                            selectedSeason: selectedSeason,
                            onSeasonChange: onSeasonChange
                        )
                    } else {
                        SeasonPicker(
                            seasons: seasons,
                            selectedSeason: selectedSeason,
                            onSeasonChange: onSeasonChange
                        )
                    }
                }

                // Remaining episodes badge
                if !isLoading && !episodes.isEmpty && remainingEpisodes > 0 {
                    Text(
                        "\(remainingEpisodes) épisode\(remainingEpisodes > 1 ? "s" : "") restant\(remainingEpisodes > 1 ? "s" : "")"
                    )
                    .font(.clashDisplay(.medium, size: 13))
                    .foregroundColor(.white.opacity(0.7))
                    .padding(.horizontal, 12)
                    .padding(.vertical, 6)
                    .background(Color.white.opacity(0.1), in: Capsule())
                } else if !isLoading && !episodes.isEmpty && remainingEpisodes == 0 {
                    HStack(spacing: 4) {
                        Image(systemName: "checkmark.circle.fill")
                            .foregroundColor(.appAccent)
                        Text("Saison terminée")
                    }
                    .font(.clashDisplay(.medium, size: 13))
                    .foregroundColor(.appAccent)
                }
            }

            // Episodes Grid
            episodesContent
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    @ViewBuilder
    private var episodesContent: some View {
        if isLoading {
            ProgressView()
                .frame(maxWidth: .infinity, minHeight: 200)
        } else if episodes.isEmpty {
            ContentUnavailableView("Aucun épisode", systemImage: "tv.slash")
                .frame(maxWidth: .infinity, minHeight: 200)
        } else if isObsidian {
            // 2 à 4 cartes par ligne selon la largeur disponible — la liste
            // à une colonne par ligne laissait l'essentiel d'un écran large
            // vide à droite du texte.
            LazyVGrid(
                columns: [
                    GridItem(.adaptive(minimum: 280, maximum: 360), spacing: 16)
                ],
                spacing: 16
            ) {
                ForEach(episodes) { episode in
                    ObsidianEpisodeCard(
                        episode: episode,
                        onPlay: { onEpisodePlay(episode) },
                        onDetail: { selectedEpisodeForDetail = episode }
                    )
                }
            }
        } else {
            LazyVGrid(
                columns: [
                    GridItem(
                        .adaptive(minimum: LayoutMetrics.episodeCardMinWidth),
                        spacing: LayoutMetrics.verticalPadding
                    )
                ],
                spacing: LayoutMetrics.sectionSpacing
            ) {
                ForEach(episodes) { episode in
                    EpisodeCard(
                        episode: episode,
                        onPlay: { onEpisodePlay(episode) },
                        onDetail: { selectedEpisodeForDetail = episode }
                    )
                }
            }
        }
    }
}

struct SeasonPicker: View {
    let seasons: [Season]
    let selectedSeason: Season?
    let onSeasonChange: (Season) -> Void

    var body: some View {
        Menu {
            ForEach(seasons) { season in
                Button(season.name) {
                    onSeasonChange(season)
                }
            }
        } label: {
            HStack(spacing: 10) {
                Image(systemName: "calendar")
                Text(selectedSeason?.name ?? "Sélectionner une saison")
                    .fontWeight(.medium)
                Image(systemName: "chevron.down")
                    .font(.clashDisplay(.regular, size: 12))
            }
            .font(.clashDisplay(.regular, size: 14))
            .foregroundColor(.textPrimary)
            .padding(.horizontal, LayoutMetrics.itemSpacing)
            .padding(.vertical, 10)
            .background(.ultraThinMaterial, in: Capsule())
            .overlay(
                Capsule()
                    .stroke(Color.white.opacity(0.15), lineWidth: 1)
            )
        }
        .buttonStyle(.plain)
    }
}

// MARK: - Trailers Tab Content (Videos & Bande-annonces)

struct TrailersTabContent: View {
    let trailers: [JellyfinItem]
    var remoteTrailers: [RemoteTrailer] = []
    let isLoading: Bool
    let onLoadTrigger: () -> Void

    /// Aucune vidéo à afficher, ni locale ni distante
    private var isEmpty: Bool { trailers.isEmpty && remoteTrailers.isEmpty }

    var body: some View {
        VStack(alignment: .leading, spacing: LayoutMetrics.sectionSpacing) {
            Text("Vidéos & Bande-annonces")
                .font(.headline)
                .foregroundColor(.textPrimary)

            if isLoading {
                ProgressView()
                    .frame(maxWidth: .infinity, minHeight: 200)
            } else if isEmpty {
                VStack(spacing: 12) {
                    Image(systemName: "film.stack")
                        .font(.clashDisplay(.regular, size: 48))
                        .foregroundColor(.textTertiary)
                    Text("Aucune bande-annonce disponible")
                        .foregroundColor(.textSecondary)
                }
                .frame(maxWidth: .infinity, minHeight: 150)
            } else {
                ScrollView(.horizontal, showsIndicators: false) {
                    HStack(spacing: LayoutMetrics.itemSpacing) {
                        ForEach(remoteTrailers) { trailer in
                            MediaRemoteTrailerCard(trailer: trailer)
                        }
                        ForEach(trailers) { trailer in
                            TrailerCard(trailer: trailer)
                        }
                    }
                    .padding(.horizontal, 4)
                    .padding(.vertical, 4)
                }
            }
        }
        .task { onLoadTrigger() }
    }
}

struct TrailerCard: View {
    let trailer: JellyfinItem
    @State private var isHovered = false

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            ZStack {
                // Thumbnail
                JellyfinImageView.thumbnail(item: trailer, width: 400)
                    .aspectRatio(16 / 9, contentMode: .fill)
                    .frame(width: 320, height: 180)
                    .clipped()

                // Play overlay
                Color.black.opacity(isHovered ? 0.5 : 0.3)

                Image(systemName: "play.circle.fill")
                    .font(.clashDisplay(.regular, size: 48))
                    .foregroundStyle(.white)
                    .opacity(isHovered ? 1 : 0.8)
            }
            .clipShape(RoundedRectangle(cornerRadius: 12))
            .overlay(
                RoundedRectangle(cornerRadius: 12)
                    .stroke(Color.white.opacity(isHovered ? 0.3 : 0.1), lineWidth: 1)
            )
            .shadow(color: .black.opacity(0.4), radius: isHovered ? 12 : 6)
            .scaleEffect(isHovered ? 1.03 : 1.0)

            Text(trailer.name)
                .font(.caption)
                .foregroundColor(.textPrimary)
                .lineLimit(2)
                .frame(width: 320, alignment: .leading)
        }
        .animation(.spring(response: 0.3), value: isHovered)
        .onHover { isHovered = $0 }
    }
}

/// Bande-annonce distante (YouTube & co) exposée par Jellyfin dans `RemoteTrailers`.
/// La vignette vient de img.youtube.com ; le clic ouvre la vidéo dans le navigateur.
struct MediaRemoteTrailerCard: View {
    let trailer: RemoteTrailer

    @Environment(\.openURL) private var openURL
    @State private var isHovered = false

    private var thumbnailURL: URL? {
        guard let id = trailer.youtubeId else { return nil }
        return URL(string: "https://img.youtube.com/vi/\(id)/hqdefault.jpg")
    }

    var body: some View {
        Button {
            if let url = URL(string: trailer.url) { openURL(url) }
        } label: {
            VStack(alignment: .leading, spacing: 8) {
                ZStack {
                    if let thumbnailURL {
                        KFImage(thumbnailURL)
                            .placeholder { Color.glassSurface }
                            .fade(duration: 0.25)
                            .cacheOriginalImage()
                            .resizable()
                            .aspectRatio(16 / 9, contentMode: .fill)
                            .frame(width: 320, height: 180)
                            .clipped()
                    } else {
                        Color.glassSurface
                            .frame(width: 320, height: 180)
                    }

                    Color.black.opacity(isHovered ? 0.5 : 0.3)

                    Image(systemName: "play.circle.fill")
                        .font(.clashDisplay(.regular, size: 48))
                        .foregroundStyle(.white)
                        .opacity(isHovered ? 1 : 0.8)
                }
                .clipShape(RoundedRectangle(cornerRadius: 12))
                .overlay(
                    RoundedRectangle(cornerRadius: 12)
                        .stroke(Color.white.opacity(isHovered ? 0.3 : 0.1), lineWidth: 1)
                )
                .shadow(color: .black.opacity(0.4), radius: isHovered ? 12 : 6)
                .scaleEffect(isHovered ? 1.03 : 1.0)

                Text(trailer.name ?? "Bande-annonce")
                    .font(.caption)
                    .foregroundColor(.textPrimary)
                    .lineLimit(2)
                    .frame(width: 320, alignment: .leading)
            }
        }
        .buttonStyle(.plain)
        .animation(.spring(response: 0.3), value: isHovered)
        .onHover { isHovered = $0 }
    }
}

struct SimilarContentView: View {
    let items: [JellyfinItem]
    let isLoading: Bool
    let onLoadTrigger: () -> Void

    var body: some View {
        VStack(alignment: .leading, spacing: LayoutMetrics.sectionSpacing) {
            Text("Contenu similaire")
                .font(.headline)
                .foregroundColor(.textPrimary)

            if isLoading {
                ProgressView()
                    .frame(maxWidth: .infinity, minHeight: 200)
            } else if items.isEmpty {
                Text("Aucun contenu similaire trouvé")
                    .foregroundColor(.textSecondary)
                    .frame(maxWidth: .infinity, minHeight: 100)
            } else {
                ScrollView(.horizontal, showsIndicators: false) {
                    HStack(spacing: LayoutMetrics.verticalPadding) {
                        ForEach(items) { item in
                            SimilarItemCard(item: item)
                        }
                    }
                    .padding(.horizontal, 4)  // Space for shadows
                    .padding(.vertical, 4)
                }
            }
        }
        .task { onLoadTrigger() }
    }
}

struct CastGridView: View {
    let item: JellyfinItem
    var onPersonSelected: ((Person) -> Void)?

    var body: some View {
        VStack(alignment: .leading, spacing: LayoutMetrics.sectionSpacing) {
            Text("Casting")
                .font(.headline)
                .foregroundColor(.textPrimary)

            if let people = item.people?.filter({ $0.type == "Actor" }), !people.isEmpty {
                LazyVGrid(
                    columns: [
                        GridItem(
                            .adaptive(minimum: LayoutMetrics.personCardWidth),
                            spacing: LayoutMetrics.itemSpacing
                        )
                    ],
                    spacing: LayoutMetrics.sectionSpacing
                ) {
                    ForEach(people.prefix(16)) { person in
                        Button(action: { onPersonSelected?(person) }) {
                            PersonCard(person: person)
                        }
                        .buttonStyle(.plain)
                    }
                }
            } else {
                Text("Information de casting non disponible")
                    .foregroundColor(.textSecondary)
                    .frame(maxWidth: .infinity, minHeight: 100)
            }
        }
    }
}

// MARK: - 5. Cards & UI Components

struct EpisodeCard: View {
    let episode: JellyfinItem
    var onPlay: () -> Void = {}
    var onDetail: (() -> Void)? = nil
    @State private var isHovered = false

    // Local state for instant UI update
    @State private var isMarkedPlayed: Bool? = nil

    // Watched status (uses local override if available)
    private var isWatched: Bool {
        isMarkedPlayed ?? (episode.userData?.played == true)
    }

    private var isInProgress: Bool {
        guard let percentage = episode.userData?.playedPercentage else { return false }
        return percentage > 5 && percentage < 90
    }

    var body: some View {
        VStack(alignment: .leading, spacing: LayoutMetrics.cardRadius) {
            // Thumbnail with overlays — triggers play
            Button(action: onPlay) {
                thumbnailView
            }
            .buttonStyle(.plain)

            // Episode Info — triggers detail sheet
            Button(action: { if let onDetail { onDetail() } else { onPlay() } }) {
                episodeInfo
            }
            .buttonStyle(.plain)
        }
        .scaleEffect(isHovered ? 1.02 : 1.0)
        .animation(.spring(response: 0.3), value: isHovered)
        .onHover { isHovered = $0 }
        .contentShape(Rectangle())
        .opacity(isWatched && !isHovered ? 0.7 : 1.0)  // Dim watched episodes
        .contextMenu {
            // Play
            Button(action: onPlay) {
                Label("Lire", systemImage: "play.fill")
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
        }
    }

    // MARK: - Context Menu Actions

    private func markAsWatched() {
        Task {
            let userId = Session.userId
            try? await JellyfinAPI.shared.markPlayed(itemId: episode.id, userId: userId)
            await MainActor.run {
                isMarkedPlayed = true
                NotificationCenter.default.post(
                    name: .refreshContent, object: nil)
            }
        }
    }

    private func markAsUnwatched() {
        Task {
            let userId = Session.userId
            try? await JellyfinAPI.shared.markUnplayed(itemId: episode.id, userId: userId)
            await MainActor.run {
                isMarkedPlayed = false
                NotificationCenter.default.post(
                    name: .refreshContent, object: nil)
            }
        }
    }

    private var thumbnailView: some View {
        ZStack {
            // Foreground Content (clipped)
            ZStack {
                // Base thumbnail
                JellyfinImageView.episodeThumbnail(item: episode, width: 400)
                    .aspectRatio(16 / 9, contentMode: .fill)
                    .clipped()

                // Play Overlay - always subtle scrim, stronger on hover
                Color.black.opacity(isHovered ? 0.45 : 0.15)

                if isHovered {
                    Image(systemName: "play.fill")
                        .font(.title)
                        .foregroundStyle(.white)
                        .shadow(color: .black.opacity(0.6), radius: 8)
                }

                // Watched badge (checkmark)
                if isWatched && !isHovered {
                    VStack {
                        HStack {
                            Spacer()
                            Image(systemName: "checkmark.circle.fill")
                                .font(.clashDisplay(.regular, size: 24))
                                .foregroundStyle(.white, Color.appAccent)
                                .shadow(color: .black.opacity(0.5), radius: 3)
                                .padding(8)
                        }
                        Spacer()
                    }
                }
            }
            .clipShape(RoundedRectangle(cornerRadius: LayoutMetrics.cardRadius))
            // Progress bar as overlay - properly positioned at bottom
            .overlay(alignment: .bottom) {
                if episode.progressValue > 0 && !isWatched {
                    ProgressStripe(progress: episode.progressValue)
                }
            }
            .overlay {
                RoundedRectangle(cornerRadius: LayoutMetrics.cardRadius)
                    .stroke(Color.white.opacity(isHovered ? 0.3 : 0.1), lineWidth: 1)
            }
        }
        .aspectRatio(16 / 9, contentMode: .fit)
        .shadow(
            color: .black.opacity(0.2),
            radius: 4,
            y: 2
        )
    }

    private var episodeInfo: some View {
        VStack(alignment: .leading, spacing: 4) {
            // Episode number as discrete subtitle
            if let index = episode.indexNumber {
                Text("Épisode \(index)")
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }
            // Episode title as primary text - reserve 2-line height for uniform cards
            Text(episode.name)
                .font(.subheadline.weight(.semibold))
                .foregroundColor(.textPrimary)
                .lineLimit(2)
                .frame(maxWidth: .infinity, minHeight: 36, alignment: .topLeading)

            HStack(spacing: LayoutMetrics.compactSpacing) {
                if let duration = episode.formattedDuration {
                    Label(duration, systemImage: "clock")
                }
                if let rating = episode.communityRating {
                    Label(String(format: "%.1f", rating), systemImage: "star.fill")
                        .foregroundStyle(.yellow)
                }
            }
            .font(.caption)
            .foregroundColor(.textTertiary)
        }
    }
}

/// Reusable progress stripe component - fixes the GeometryReader issue
struct ProgressStripe: View {
    let progress: Double

    var body: some View {
        GeometryReader { proxy in
            Rectangle()
                .fill(Color.appAccent)
                .frame(width: proxy.size.width * progress)
        }
        .frame(height: 3)
        .clipped()
    }
}

struct FloatingBackButton: View {
    let action: () -> Void

    var body: some View {
        HStack {
            Button(action: action) {
                HStack(spacing: LayoutMetrics.compactSpacing) {
                    Image(systemName: "chevron.left")
                    Text("Retour")
                }
                .font(.clashDisplay(.semibold, size: 15))
                .foregroundStyle(.white)
                .padding(.horizontal, LayoutMetrics.itemSpacing)
                .padding(.vertical, 10)
                .background(.ultraThinMaterial, in: Capsule())
                .overlay(
                    Capsule()
                        .stroke(Color.white.opacity(0.2), lineWidth: 1)
                )
                .shadow(color: .black.opacity(0.2), radius: 4)
            }
            .buttonStyle(.plain)

            Spacer()
        }
        .padding(.horizontal, LayoutMetrics.verticalPadding)
        .padding(.top, 52)  // Extra top padding to avoid macOS traffic light buttons
        .background(
            LinearGradient(
                colors: [.black.opacity(0.7), .clear],
                startPoint: .top,
                endPoint: .bottom
            )
            .allowsHitTesting(false)
        )
    }
}

struct DetailTabBar: View {
    @Binding var selectedTab: DetailTab

    var body: some View {
        VStack(spacing: 0) {
            HStack(spacing: 0) {
                ForEach(DetailTab.allCases, id: \.self) { tab in
                    TabButton(
                        tab: tab,
                        isSelected: selectedTab == tab,
                        action: {
                            withAnimation(.snappy) { selectedTab = tab }
                        }
                    )
                }
            }

            // Separator line - properly positioned
            Rectangle()
                .fill(Color.white.opacity(0.1))
                .frame(height: 1)
        }
        .padding(.top, LayoutMetrics.verticalPadding)
    }
}

private struct TabButton: View {
    let tab: DetailTab
    let isSelected: Bool
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            VStack(spacing: LayoutMetrics.compactSpacing) {
                Text(tab.rawValue)
                    .font(.clashDisplay(isSelected ? .semibold : .medium, size: 14))
                    .foregroundColor(isSelected ? .textPrimary : .textSecondary)

                Rectangle()
                    .fill(isSelected ? Color.appAccent : Color.clear)
                    .frame(height: 2)
            }
        }
        .buttonStyle(.plain)
        .frame(maxWidth: .infinity)
    }
}

struct SecondaryActionButton: View {
    let iconName: String
    var activeColor: Color = .textPrimary
    let action: () -> Void
    @State private var isHovered = false

    var body: some View {
        Button(action: action) {
            Image(systemName: iconName)
                .font(.clashDisplay(.medium, size: 16))
                .foregroundColor(activeColor)
                .frame(width: 44, height: 44)
                .background(.ultraThinMaterial, in: Circle())
                .overlay(
                    Circle()
                        .stroke(Color.white.opacity(isHovered ? 0.3 : 0.1), lineWidth: 1)
                )
        }
        .buttonStyle(.plain)
        .scaleEffect(isHovered ? 1.05 : 1.0)
        .animation(.spring(response: 0.3), value: isHovered)
        .onHover { isHovered = $0 }
    }
}

// MARK: - 6. Helper Views (Backdrop, Posters, Tags)

struct BackdropView: View {
    let item: JellyfinItem
    var accentColor: Color = .clear

    var body: some View {
        GeometryReader { proxy in
            ZStack {
                Color.cinemaBlack

                JellyfinImageView.backdrop(item: item, width: 1920)
                    .aspectRatio(contentMode: .fill)
                    .frame(
                        width: proxy.size.width,
                        height: proxy.size.height
                    )
                    .blur(radius: 30)
                    .saturation(0.9)
                    .opacity(0.55)

                // Multi-layered gradient for guaranteed readability
                // Layer 1: Strong top-to-bottom darkening
                LinearGradient(
                    stops: [
                        .init(color: Color.cinemaBlack.opacity(0.6), location: 0),
                        .init(color: Color.cinemaBlack.opacity(0.4), location: 0.25),
                        .init(color: Color.cinemaBlack.opacity(0.65), location: 0.55),
                        .init(color: Color.cinemaBlack, location: 0.85)
                    ],
                    startPoint: .top,
                    endPoint: .bottom
                )

                // Layer 2: Radial vignette to darken edges further
                RadialGradient(
                    colors: [
                        Color.clear,
                        Color.cinemaBlack.opacity(0.4)
                    ],
                    center: .center,
                    startRadius: proxy.size.width * 0.25,
                    endRadius: proxy.size.width * 0.7
                )
            }
            // Extend slightly for scroll bounce effect
            .frame(height: proxy.size.height + proxy.safeAreaInsets.top + 50)
            .offset(y: -proxy.safeAreaInsets.top)
        }
        .ignoresSafeArea()
    }
}


struct MetadataTagsRow: View {
    let item: JellyfinItem

    var body: some View {
        HStack(spacing: 10) {
            if let genres = item.genres {
                ForEach(genres.prefix(2), id: \.self) { genre in
                    TagBadge(text: genre)
                }
            }
            if let year = item.productionYear {
                TagBadge(text: String(year))
            }
        }
    }
}

struct TagBadge: View {
    let text: String

    var body: some View {
        Text(text)
            .font(.caption.weight(.medium))
            .foregroundColor(.textSecondary)
            .padding(.horizontal, 10)
            .padding(.vertical, 5)
            .background(Color.glassSurface.opacity(0.6), in: Capsule())
            .overlay(
                Capsule()
                    .stroke(Color.white.opacity(0.1), lineWidth: 1)
            )
    }
}

struct PersonCard: View {
    let person: Person

    var body: some View {
        VStack(spacing: LayoutMetrics.compactSpacing) {
            KFImage(
                JellyfinAPI.shared.getImageURL(
                    itemId: person.id,
                    type: .primary,
                    tag: person.primaryImageTag,
                    maxWidth: 160
                )
            )
            .placeholder { personPlaceholder.overlay(ProgressView().scaleEffect(0.5)) }
            .fade(duration: 0.25)
            .cacheOriginalImage()
            .resizable()
            .scaledToFill()
            .frame(width: 80, height: 80)
            .clipShape(Circle())
            .overlay(
                Circle()
                    .stroke(Color.white.opacity(0.1), lineWidth: 1)
            )

            Text(person.name)
                .font(.caption)
                .foregroundColor(.textSecondary)
                .lineLimit(2)
                .multilineTextAlignment(.center)
                .frame(width: LayoutMetrics.personCardWidth)
        }
        .frame(width: LayoutMetrics.personCardWidth)
    }

    private var personPlaceholder: some View {
        Color.gray.opacity(0.3)
            .overlay(
                Image(systemName: "person.fill")
                    .foregroundStyle(.gray)
            )
    }
}

struct SimilarItemCard: View {
    let item: JellyfinItem
    @State private var isHovered = false

    private static let cardWidth: CGFloat = 120
    private static let cardHeight: CGFloat = 180

    var body: some View {
        VStack(spacing: LayoutMetrics.compactSpacing) {
            JellyfinImageView.poster(item: item, width: 200)
                .frame(width: Self.cardWidth, height: Self.cardHeight)
                .clipShape(RoundedRectangle(cornerRadius: LayoutMetrics.compactSpacing))
                .overlay(
                    RoundedRectangle(cornerRadius: LayoutMetrics.compactSpacing)
                        .stroke(Color.white.opacity(isHovered ? 0.3 : 0.1), lineWidth: 1)
                )
                .shadow(
                    color: Color.black.opacity(0.2),
                    radius: 8,
                    y: 4
                )

            Text(item.name)
                .font(.caption)
                .foregroundColor(.textSecondary)
                .lineLimit(2)
                .multilineTextAlignment(.center)
                .frame(width: Self.cardWidth)
        }
        .scaleEffect(isHovered ? 1.05 : 1.0)
        .animation(.spring(response: 0.3), value: isHovered)
        .onHover { isHovered = $0 }
    }
}

struct PlaceholderTabContent: View {
    let title: String

    var body: some View {
        ContentUnavailableView(title, systemImage: "play.slash")
            .frame(maxWidth: .infinity, minHeight: 200)
    }
}
