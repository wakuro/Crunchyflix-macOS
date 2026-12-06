//
//  HomeView.swift
//  Crunchyflix
//
//  Home screen with Hero Carousel and Section Rows
//

import SwiftUI

struct HomeView: View {

    @State private var viewModel = HomeViewModel()
    @State private var scrollOffset: CGFloat = 0
    @State private var selectedItem: JellyfinItem?
    @State private var itemToPlay: JellyfinItem?
    @State private var episodesForPlayer: [JellyfinItem] = []  // Episodes for next/previous navigation
    @State private var seeAllSection: HomeSection?  // Section to show in "See All" view

    /// PERFORMANCE: Check if player overlay is active (to suspend background rendering)
    private var isPlayerActive: Bool { itemToPlay != nil }

    var body: some View {
        GeometryReader { outerGeo in
            ZStack {
                ScrollView(.vertical, showsIndicators: false) {
                    VStack(spacing: 32) {
                        // Navigation Bar (scrolls with content)
                        TopNavigationBar()
                            .padding(.horizontal, 40)
                            .padding(.top, 20)
                            .zIndex(1000)  // Ensure navbar taps have priority

                        // Loading or Content
                        if viewModel.isLoading && viewModel.featuredItems.isEmpty {
                            // Custom animated loading
                            SakuraLoadingView()
                                .frame(
                                    width: outerGeo.size.width,
                                    height: outerGeo.size.height * 0.8)
                        } else if let error = viewModel.errorMessage {
                            // Error state
                            VStack(spacing: 16) {
                                Image(systemName: "exclamationmark.triangle")
                                    .font(.clashDisplay(.regular, size: 48))
                                    .foregroundColor(.appAccent)
                                Text(error)
                                    .foregroundColor(.textSecondary)
                                Button("Réessayer") {
                                    Task { await viewModel.refresh() }
                                }
                                .buttonStyle(.cinemaPrimary)
                            }
                            .frame(height: outerGeo.size.height * 0.5)
                        } else {
                            // Hero Carousel in rounded rectangle
                            ZStack {
                                // Removed HeroGlowBackground as requested

                                // Carousel container with 16:9 aspect ratio, max 70% of screen height
                                let carouselWidth = outerGeo.size.width - 80
                                let idealHeight = carouselWidth * 9 / 16  // 16:9 ratio
                                let maxHeight = outerGeo.size.height * 0.70  // Max 70% of screen
                                let carouselHeight = min(idealHeight, maxHeight)
                                HeroCarouselContainer(
                                    items: viewModel.featuredItems,
                                    itemsWithImages: viewModel.featuredItemsWithImages,
                                    currentIndex: $viewModel.currentHeroIndex,
                                    scrollOffset: scrollOffset,
                                    size: CGSize(
                                        width: carouselWidth,
                                        height: carouselHeight
                                    ),
                                    onItemSelected: { item in
                                        selectedItem = item
                                    },
                                    onItemPlay: { item in
                                        play(item)
                                    },
                                    onHoverChanged: { hovering in
                                        if hovering {
                                            viewModel.pauseAutoScroll()
                                        } else {
                                            viewModel.resumeAutoScroll()
                                        }
                                    }
                                )
                            }
                            .frame(
                                height: min(
                                    (outerGeo.size.width - 80) * 9 / 16,
                                    outerGeo.size.height * 0.70
                                )
                            )
                            .padding(.horizontal, 40)
                            // La brume ambiante du skin Obsidian suit l'affiche
                            // actuellement mise en avant.
                            .onChange(of: viewModel.currentHeroIndex, initial: true) { _, index in
                                AmbientFocus.shared.item =
                                    viewModel.featuredItems.indices.contains(index)
                                    ? viewModel.featuredItems[index] : nil
                            }

                            // Content Sections
                            VStack(spacing: 36) {
                                ForEach(viewModel.sections) { section in
                                    SectionRowView(
                                        section: section,
                                        onItemTap: { item in
                                            // For continue watching, go to detail to see episode info
                                            // User can click play icon to play directly
                                            selectedItem = item
                                        },
                                        onItemPlay: { item in
                                            play(item)
                                        },
                                        onSeeAll: { section in
                                            withAnimation(.easeInOut(duration: 0.3)) {
                                                seeAllSection = section
                                            }
                                        }
                                    )
                                }
                            }
                            .padding(.top, 20)
                            .padding(.bottom, 60)
                        }
                    }
                    .background(
                        GeometryReader { geo in
                            Color.clear
                                .preference(
                                    key: ScrollOffsetPreferenceKey.self,
                                    value: geo.frame(in: .named("scroll")).minY
                                )
                        }
                    )
                }
                .scrollClipDisabled()
                .coordinateSpace(name: "scroll")
                .onPreferenceChange(ScrollOffsetPreferenceKey.self) { value in
                    scrollOffset = value
                }
                .refreshable {
                    await viewModel.refresh()
                }
            }  // End ScrollView

            // See All Section overlay (keep in ZStack or move to sheet if preferred, but ZStack is fine for simple overlays)
            if let section = seeAllSection {
                SeeAllSectionView(
                    section: section,
                    onItemTap: { item in
                        seeAllSection = nil
                        DispatchQueue.main.asyncAfter(deadline: .now() + 0.1) {
                            selectedItem = item
                        }
                    },
                    onDismiss: {
                        withAnimation(.easeInOut(duration: 0.3)) {
                            seeAllSection = nil
                        }
                    }
                )
                .transition(.opacity.combined(with: .scale(scale: 0.98)))
                .zIndex(150)
            }

            // Detail sheet overlay
            if let item = selectedItem {
                detailView(for: item)
                    .transition(.opacity.combined(with: .scale(scale: 0.95)))
            }

            // Video Player overlay
            if let playItem = itemToPlay {
                VideoPlayerView(
                    item: playItem,
                    onDismiss: {
                        withAnimation(.easeInOut(duration: 0.3)) {
                            itemToPlay = nil
                            episodesForPlayer = []
                        }
                    },
                    onPlaybackEnded: {
                        // Le serveur a déjà répondu quand on arrive ici (RFR-05)
                        Task { await viewModel.silentRefresh() }
                    },
                    allEpisodes: episodesForPlayer,
                    onPlayNext: { nextEpisode in
                        // NOTE: episodesForPlayer already contains the correct episodes
                        // since we're navigating within the same series/season
                        Logger.debug(
                            "[HomeView] onPlayNext: \(nextEpisode.name), episodesForPlayer: \(episodesForPlayer.count)"
                        )
                        withAnimation(.easeInOut(duration: 0.3)) {
                            itemToPlay = nextEpisode
                        }
                    }
                )
                .id(playItem.id)
                .transition(.opacity)
                .zIndex(200)
            }
        }  // End ZStack
        // Also pause auto-scroll to prevent SwiftUI updates during playback
        .onChange(of: itemToPlay?.id) { _, newId in
            // Pause/resume auto-scroll based on player state
            if newId != nil {
                viewModel.pauseAutoScroll()
            } else {
                viewModel.resumeAutoScroll()
            }

            guard let item = itemToPlay, item.isEpisode else {
                episodesForPlayer = []
                return
            }

            // Load episodes in background
            Task {
                let userId = Session.userId
                let seriesId = item.seriesId ?? ""
                // Use seasonId first (available in Continue Watching), then fall back to parentId
                let seasonId = item.seasonId ?? item.parentId ?? ""

                Logger.debug(
                    "[HomeView] Loading episodes for item: \(item.name), seriesId: \(seriesId), seasonId: \(seasonId)"
                )

                guard !seriesId.isEmpty, !seasonId.isEmpty else {
                    Logger.debug("[HomeView] Cannot load episodes - missing seriesId or seasonId")
                    return
                }

                if let episodes = try? await JellyfinAPI.shared.getEpisodes(
                    seriesId: seriesId,
                    seasonId: seasonId,
                    userId: userId
                ) {
                    await MainActor.run {
                        episodesForPlayer = episodes
                        Logger.debug(
                            "[HomeView] ✅ Loaded \(episodes.count) episodes for player navigation, current item index: \(episodes.firstIndex(where: { $0.id == item.id }) ?? -1)"
                        )
                    }
                } else {
                    Logger.debug("[HomeView] ⚠️ Failed to load episodes for player navigation")
                }
            }
        }
        .onReceive(NotificationCenter.default.publisher(for: .refreshContent)) {
            _ in
            // Silently refresh content when items are marked as watched/unwatched
            Task {
                await viewModel.silentRefresh()
            }
        }
        // Rechargement complet demandé par l'utilisateur (⌘R) — `.refreshable`
        // n'expose aucun geste sur macOS (UX-13, RFR-03)
        .onReceive(NotificationCenter.default.publisher(for: .refreshLibrary)) { note in
            guard note.object == nil else { return }
            Task { await viewModel.refresh() }
        }
    }

    /// Lance un item — résolution de l'épisode déléguée à `PlaybackResolver` (BUG-02).
    private func play(_ item: JellyfinItem) {
        Task {
            let target = await PlaybackResolver.resolve(item)
            await MainActor.run {
                withAnimation(.easeInOut(duration: 0.3)) {
                    switch target {
                    case .play(let playable): itemToPlay = playable
                    case .openDetail(let fallback): selectedItem = fallback
                    }
                }
            }
        }
    }

    @ViewBuilder
    private func detailView(for item: JellyfinItem) -> some View {
        if item.type == "Movie" {
            MovieDetailView(
                item: item,
                onDismiss: { selectedItem = nil }
            )
        } else {
            MediaDetailView(
                item: item,
                onDismiss: { selectedItem = nil }
            )
        }
    }
}

// MARK: - Scroll Offset Preference Key

struct ScrollOffsetPreferenceKey: PreferenceKey {
    static let defaultValue: CGFloat = 0
    static func reduce(value: inout CGFloat, nextValue: () -> CGFloat) {
        value = nextValue()
    }
}

// MARK: - Hero Carousel Container

struct HeroCarouselContainer: View {

    let items: [JellyfinItem]
    var itemsWithImages: [FeaturedItemWithImage]?  // Optional pre-fetched images
    @Binding var currentIndex: Int
    var scrollOffset: CGFloat
    var size: CGSize
    var onItemSelected: (JellyfinItem) -> Void
    var onItemPlay: ((JellyfinItem) -> Void)?
    /// Survol du carrousel : l'utilisateur qui lit un synopsis se le faisait
    /// retirer en plein milieu, la rotation ne s'interrompant jamais (UX-12).
    var onHoverChanged: ((Bool) -> Void)?

    @State private var dragOffset: CGFloat = 0

    private var parallaxOffset: CGFloat {
        min(0, scrollOffset * 0.2)
    }

    /// Get optimized image info for an item if available
    private func getImageInfo(for item: JellyfinItem) -> (
        type: JellyfinAPI.ImageType, tag: String?
    )? {
        guard let itemsWithImages = itemsWithImages else { return nil }
        if let found = itemsWithImages.first(where: { $0.id == item.id }) {
            return (found.bestImageType, found.bestImageTag)
        }
        return nil
    }

    var body: some View {
        ZStack {
            // Hero Cards
            ForEach(Array(items.enumerated()), id: \.element.id) { index, item in
                let imageInfo = getImageInfo(for: item)
                HeroCard(
                    item: item,
                    isActive: index == currentIndex,
                    size: size,
                    onTap: { onItemSelected(item) },
                    onPlay: { onItemPlay?(item) },
                    optimizedImageType: imageInfo?.type,
                    optimizedImageTag: imageInfo?.tag
                )
                .offset(x: CGFloat(index - currentIndex) * size.width + dragOffset)
                .opacity(abs(index - currentIndex) <= 1 ? 1 : 0)
            }

            // Navigation arrows - positioned inside
            HStack {
                Button(action: { goToPrevious() }) {
                    Image(systemName: "chevron.left")
                        .font(.clashDisplay(.bold, size: 18))
                        .foregroundColor(.white)
                        .frame(width: 40, height: 40)
                        .background(.ultraThinMaterial, in: Circle())
                }
                .buttonStyle(.plain)
                .disabled(currentIndex == 0)
                .opacity(currentIndex > 0 ? 1 : 0.3)
                .accessibilityLabel("Élément précédent")

                Spacer()

                Button(action: { goToNext() }) {
                    Image(systemName: "chevron.right")
                        .font(.clashDisplay(.bold, size: 18))
                        .foregroundColor(.white)
                        .frame(width: 40, height: 40)
                        .background(.ultraThinMaterial, in: Circle())
                }
                .buttonStyle(.plain)
                .disabled(currentIndex >= items.count - 1)
                .opacity(currentIndex < items.count - 1 ? 1 : 0.3)
                .accessibilityLabel("Élément suivant")
            }
            .padding(.horizontal, 20)

            // Pagination dots - at bottom inside
            VStack {
                Spacer()

                HStack(spacing: 6) {
                    ForEach(0..<items.count, id: \.self) { index in
                        Button {
                            selectIndex(index)
                        } label: {
                            Capsule()
                                .fill(index == currentIndex ? Color.white : Color.white.opacity(0.55))
                                .frame(width: index == currentIndex ? 20 : 6, height: 6)
                                .frame(minWidth: 24, minHeight: 24)
                                .contentShape(Rectangle())
                        }
                        .buttonStyle(.plain)
                        .motionAwareAnimation(.spring(response: 0.3), value: currentIndex)
                        .accessibilityLabel("Élément \(index + 1) sur \(items.count)")
                        .accessibilityAddTraits(index == currentIndex ? .isSelected : [])
                    }
                }
                .padding(.horizontal, 14)
                .padding(.vertical, 8)
                .background(.ultraThinMaterial, in: Capsule())
                .padding(.bottom, 16)
            }
        }
        .frame(width: size.width, height: size.height)
        .onHover { onHoverChanged?($0) }
        .clipShape(RoundedRectangle(cornerRadius: 32))
        .overlay(
            RoundedRectangle(cornerRadius: 32)
                .stroke(
                    LinearGradient(
                        colors: [
                            Color.white.opacity(0.25),
                            Color.white.opacity(0.05),
                        ],
                        startPoint: .top,
                        endPoint: .bottom
                    ),
                    lineWidth: 1
                )
        )
        .shadow(color: .black.opacity(0.5), radius: 30, y: 15)
        .gesture(
            DragGesture()
                .onChanged { value in
                    dragOffset = value.translation.width
                }
                .onEnded { value in
                    handleDragEnd(value: value)
                }
        )
    }

    // MARK: - Navigation

    private func handleDragEnd(value: DragGesture.Value) {
        let threshold = size.width * 0.2

        withAnimation(.spring(response: 0.5, dampingFraction: 0.8)) {
            if value.translation.width < -threshold && currentIndex < items.count - 1 {
                currentIndex += 1
            } else if value.translation.width > threshold && currentIndex > 0 {
                currentIndex -= 1
            }
            dragOffset = 0
        }
    }

    private func goToPrevious() {
        guard currentIndex > 0 else { return }
        withAnimation(.spring(response: 0.5, dampingFraction: 0.8)) {
            currentIndex -= 1
        }
    }

    private func goToNext() {
        guard currentIndex < items.count - 1 else { return }
        withAnimation(.spring(response: 0.5, dampingFraction: 0.8)) {
            currentIndex += 1
        }
    }

    private func selectIndex(_ index: Int) {
        withAnimation(.spring(response: 0.5, dampingFraction: 0.8)) {
            currentIndex = index
        }
    }
}

// MARK: - Hero Card

struct HeroCard: View {

    let item: JellyfinItem
    let isActive: Bool
    let size: CGSize
    var onTap: () -> Void
    var onPlay: (() -> Void)?

    // Pre-fetched optimized image (optional)
    var optimizedImageType: JellyfinAPI.ImageType?
    var optimizedImageTag: String?

    var body: some View {

        Button(action: onTap) {
            ZStack(alignment: .bottomLeading) {
                // Background image - use pre-fetched optimized image if available
                Group {
                    if let imageType = optimizedImageType {
                        // Use pre-fetched optimized image
                        JellyfinImageView(
                            itemId: item.id,
                            imageType: imageType,
                            tag: optimizedImageTag,
                            maxWidth: 1920,
                            aspectRatio: 16 / 9,
                            contentMode: .fill
                        )
                        .scaledToFill()
                        .frame(width: size.width, height: size.height)
                        .clipped()
                    } else {
                        // Fallback: use carouselBackdrop selection
                        switch JellyfinImageView.carouselBackdrop(item: item, width: 1920) {
                        case .backdrop(let imageView), .thumb(let imageView):
                            imageView
                                .scaledToFill()
                                .frame(width: size.width, height: size.height)
                                .clipped()
                        case .glassmorphism:
                            GlassmorphismBackdropView(
                                item: item, width: size.width, height: size.height)
                        }
                    }
                }

                // Bottom gradient fade
                LinearGradient(
                    colors: [
                        Color.clear,
                        Color.black.opacity(0.4),
                        Color.black.opacity(0.85),
                    ],
                    startPoint: .center,
                    endPoint: .bottom
                )

                // Content Overlay
                HeroContentOverlay(item: item, onPlay: onPlay ?? {})
                    .padding(.leading, 50)
                    .padding(.trailing, 28)
                    .padding(.bottom, 50)
            }
        }
        .buttonStyle(.plain)
        .frame(width: size.width, height: size.height)
        .scaleEffect(isActive ? 1.0 : 0.95)
        .opacity(isActive ? 1.0 : 0.4)
        .animation(.spring(response: 0.4, dampingFraction: 0.8), value: isActive)
    }
}

// MARK: - Hero Content Overlay

struct HeroContentOverlay: View {

    let item: JellyfinItem
    var onPlay: () -> Void = {}

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            // Logo or Title - prefer logo if available
            if item.bestLogoImageTag != nil {
                // Display logo image - larger size
                JellyfinImageView(
                    itemId: item.bestLogoItemId,
                    imageType: .logo,
                    tag: item.bestLogoImageTag,
                    maxWidth: 600,
                    aspectRatio: nil,
                    contentMode: .fit
                )
                .frame(maxWidth: 500, maxHeight: 150, alignment: .leading)
                .shadow(color: .black.opacity(0.7), radius: 6, y: 3)
            } else {
                // Fallback to text title
                Text(item.name)
                    .font(.clashDisplay(.bold, size: 48))
                    .foregroundColor(.white)
                    .lineLimit(2)
                    .shadow(color: .black.opacity(0.7), radius: 6, y: 3)
            }

            // Metadata row - larger fonts
            HStack(spacing: 12) {
                // Rating badge
                if let rating = item.communityRating {
                    HStack(spacing: 4) {
                        Image(systemName: "star.fill")
                            .foregroundColor(.yellow)
                            .font(.clashDisplay(.regular, size: 14))
                        Text(String(format: "%.1f", rating))
                            .fontWeight(.semibold)
                    }
                    .font(.clashDisplay(.regular, size: 15))
                    .foregroundColor(.white)
                    .padding(.horizontal, 10)
                    .padding(.vertical, 6)
                    .background(.ultraThinMaterial, in: Capsule())
                }

                // Year
                if let year = item.productionYear {
                    Text(String(year))
                        .font(.clashDisplay(.medium, size: 15))
                        .foregroundColor(.white.opacity(0.85))
                }

                // Duration
                if let duration = item.formattedDuration {
                    Text("•")
                        .foregroundColor(.white.opacity(0.5))
                        .font(.clashDisplay(.regular, size: 12))
                    Text(duration)
                        .font(.clashDisplay(.medium, size: 15))
                        .foregroundColor(.white.opacity(0.85))
                }

                // Genres
                if let genres = item.genres {
                    ForEach(genres.prefix(2), id: \.self) { genre in
                        Text(genre)
                            .font(.clashDisplay(.medium, size: 13))
                            .foregroundColor(.white.opacity(0.75))
                            .padding(.horizontal, 10)
                            .padding(.vertical, 4)
                            .background(Color.white.opacity(0.15), in: Capsule())
                    }
                }
            }

            // Overview - larger and more lines
            if let overview = item.overview {
                Text(overview)
                    .font(.clashDisplay(.regular, size: 16))
                    .foregroundColor(.white.opacity(0.8))
                    .lineLimit(4)
                    .lineSpacing(4)
                    .frame(maxWidth: 600, alignment: .leading)
            }

            // Action Buttons - larger
            HStack(spacing: 14) {
                Button(action: onPlay) {
                    HStack(spacing: 8) {
                        Image(systemName: "play.fill")
                            .font(.clashDisplay(.regular, size: 16))
                        Text("Lecture")
                            .font(.clashDisplay(.semibold, size: 17))
                    }
                    .foregroundColor(ThemeManager.shared.currentSkin == .obsidian ? Color(hex: 0x191218) : .cinemaBlack)
                    .padding(.horizontal, 22)
                    .padding(.vertical, 12)
                    .background(Color.mediaAccent, in: Capsule())
                }
                .buttonStyle(.plain)

                Button(action: {}) {
                    HStack(spacing: 8) {
                        Image(systemName: "plus")
                            .font(.clashDisplay(.regular, size: 16))
                        Text("Ma Liste")
                            .font(.clashDisplay(.medium, size: 17))
                    }
                    .foregroundColor(.textPrimary)
                    .padding(.horizontal, 22)
                    .padding(.vertical, 12)
                    .background(.ultraThinMaterial, in: Capsule())
                    .background(Color.glassSurface.opacity(0.3), in: Capsule())
                    .overlay(Capsule().stroke(Color.white.opacity(0.15), lineWidth: 1))
                }
                .buttonStyle(.plain)

                Button(action: {}) {
                    Image(systemName: "info.circle")
                        .font(.clashDisplay(.regular, size: 24))
                        .foregroundColor(.textSecondary)
                }
                .buttonStyle(.plain)
            }
            .padding(.top, 8)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }
}

// Removed HeroGlowBackground
// MARK: - Preview

#Preview("Home View") {
    ZStack {
        CinemaBackgroundView()
        HomeView()
    }
    .frame(width: 1400, height: 900)
}
