//
//  MovieDetailView.swift
//  Crunchyflix
//
//  Detail view for Movies - Refactored with Design System
//

import Kingfisher
import SwiftUI

// MARK: - Design System

/// Centralized layout constants for Movie Detail View
private enum MovieLayoutMetrics {
    // Spacing (original values)
    static let sectionSpacing: CGFloat = 24
    static let itemSpacing: CGFloat = 16
    static let compactSpacing: CGFloat = 8
    static let largeSpacing: CGFloat = 50  // Keep this for poster-info spacing

    // Sizing - Poster (restored to fit better with the text column)
    static let posterWidth: CGFloat = 260  // Was 310
    static let posterHeight: CGFloat = 390  // Was 465
    // Typography - Hero Section
    static let titleSize: CGFloat = 42  // Was 50
    static let taglineSize: CGFloat = 16  // Was 18
    static let descriptionSize: CGFloat = 15  // Was 17

    // Typography - Other sections (original values)
    static let sectionTitleSize: CGFloat = 18  // Original
    static let buttonTextSize: CGFloat = 16  // Original
    static let readMoreSize: CGFloat = 14
    // Content constraints (original)
    static let contentMaxWidth: CGFloat = 1400
    static let horizontalPadding: CGFloat = 60

    // Corner Radius (original values)
    static let cardRadius: CGFloat = 16
    static let smallCardRadius: CGFloat = 12

    // Cast Grid (original values)
    static let castPhotoSize: CGFloat = 80
    static let castColumns: Int = 8
}

// MARK: - Movie Detail Tabs

enum MovieDetailTab: String, CaseIterable {
    case about = "À propos"
    case cast = "Casting"
    case similar = "Films similaires"
    case videos = "Vidéos"
}

// MARK: - Main View

struct MovieDetailView: View {
    let item: JellyfinItem
    var onDismiss: () -> Void = {}

    @State private var selectedTab: MovieDetailTab = .about
    @State private var isHoveringPlay = false
    @State private var showPlayer = false

    var body: some View {
        ZStack {
            // Blurred backdrop
            MovieBackdropView(item: item, accentColor: Color.appAccent)

            // Main content
            ScrollView(.vertical, showsIndicators: false) {
                VStack(spacing: 0) {
                    // Hero section: Poster + Info
                    MovieHeroSection(
                        item: item,
                        isHoveringPlay: $isHoveringPlay,
                        accentColor: Color.appAccent,
                        onPlay: {
                            withAnimation(.easeInOut(duration: 0.3)) {
                                showPlayer = true
                            }
                        }
                    )
                    .padding(.top, MovieLayoutMetrics.horizontalPadding)

                    // Tab navigation
                    MovieTabBar(selectedTab: $selectedTab)
                        .padding(.horizontal, MovieLayoutMetrics.horizontalPadding)
                        .padding(.top, 50)

                    // Content based on tab
                    contentForSelectedTab
                        .padding(.top, MovieLayoutMetrics.sectionSpacing)
                        .padding(.bottom, MovieLayoutMetrics.horizontalPadding)
                }
            }

            // Floating back button
            MovieFloatingBackButton(action: onDismiss)

            // Video Player Overlay
            if showPlayer {
                VideoPlayerView(item: item) {
                    withAnimation(.easeInOut(duration: 0.3)) {
                        showPlayer = false
                    }
                }
                .transition(.opacity)
                .zIndex(100)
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
                }
            } else {
                // Otherwise dismiss the detail view
                onDismiss()
            }
            return .handled
        }
    }

    @ViewBuilder
    private var contentForSelectedTab: some View {
        switch selectedTab {
        case .about:
            AboutTabContent(item: item)
        case .cast:
            MovieCastTabContent(item: item)
        case .similar:
            MovieSimilarContent(item: item)
        case .videos:
            MovieVideosTabContent(item: item)
        }
    }
}

// MARK: - Floating Back Button

private struct MovieFloatingBackButton: View {
    let action: () -> Void

    var body: some View {
        VStack {
            HStack {
                Button(action: action) {
                    HStack(spacing: MovieLayoutMetrics.compactSpacing) {
                        Image(systemName: "chevron.left")
                            .font(.clashDisplay(.semibold, size: 18))
                        Text("Retour")
                            .font(.clashDisplay(.medium, size: 17))
                    }
                    .foregroundColor(.textPrimary)
                    .padding(.horizontal, 20)
                    .padding(.vertical, 12)
                    .background(.ultraThinMaterial, in: Capsule())
                    .overlay(
                        Capsule()
                            .stroke(Color.white.opacity(0.15), lineWidth: 1)
                    )
                }
                .buttonStyle(.plain)

                Spacer()
            }
            .padding(.horizontal, MovieLayoutMetrics.sectionSpacing)
            .padding(.top, 52)  // Extra top padding to avoid macOS traffic light buttons
            .background(
                LinearGradient(
                    colors: [.black.opacity(0.7), .clear],
                    startPoint: .top,
                    endPoint: .bottom
                )
                .allowsHitTesting(false)
            )

            Spacer()
        }
    }
}

// MARK: - Movie Backdrop View

struct MovieBackdropView: View {
    let item: JellyfinItem
    var accentColor: Color = .clear

    var body: some View {

        GeometryReader { proxy in

            ZStack {

                Color.cinemaBlack

                JellyfinImageView.backdrop(item: item, width: 1920)
                    .aspectRatio(contentMode: .fill)
                    .frame(width: proxy.size.width, height: proxy.size.height)
                    .blur(radius: 30)
                    .saturation(0.9)
                    .opacity(0.55)

                // Accent color tint
                accentColor.opacity(0.1)

                // Multi-layered gradient for guaranteed readability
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

                // Radial vignette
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

            .frame(height: proxy.size.height + proxy.safeAreaInsets.top + 50)

            .offset(y: -proxy.safeAreaInsets.top)

        }

        .ignoresSafeArea()

    }

}


// MARK: - Movie Hero Section


struct MovieHeroSection: View {
    let item: JellyfinItem
    @Binding var isHoveringPlay: Bool
    var accentColor: Color = .clear
    var onPlay: () -> Void
    @State private var isOverviewExpanded = false
    @State private var isFavorite: Bool = false
    @State private var favoriteScale: CGFloat = 1.0

    var body: some View {
        // Enforce horizontal layout. .center alignment ensures no huge gap below the text when poster is tall.
        HStack(alignment: .center, spacing: MovieLayoutMetrics.largeSpacing) {
            StickerPosterView(
                item: item,
                width: MovieLayoutMetrics.posterWidth,
                height: MovieLayoutMetrics.posterHeight,
                cornerRadius: MovieLayoutMetrics.cardRadius
            )
            infoColumn
                .padding(.trailing, MovieLayoutMetrics.horizontalPadding)
                .frame(maxWidth: .infinity, alignment: .leading)
        }
        .padding(.leading, MovieLayoutMetrics.horizontalPadding)
        .onAppear {
            isFavorite = item.userData?.isFavorite ?? false
        }
    }

    private var infoColumn: some View {
        VStack(alignment: .leading, spacing: MovieLayoutMetrics.itemSpacing) {
            // Metadata badges
            MovieMetadataBadges(item: item, accentColor: accentColor)

            // Title - 1.5x size
            Text(item.name)
                .font(.clashDisplay(.bold, size: MovieLayoutMetrics.titleSize))
                .foregroundColor(.textPrimary)
                .fixedSize(horizontal: false, vertical: true)

            // Tagline - 1.5x size
            if let tagline = item.tagline {
                Text(tagline)
                    .font(.clashDisplay(.medium, size: MovieLayoutMetrics.taglineSize))
                    .foregroundColor(.textSecondary)
                    .italic()
            }

            // Description with expand/collapse - 1.5x size
            if let overview = item.overview {
                overviewSection(overview)
            }

            // Action buttons
            actionButtons
                .padding(.top, MovieLayoutMetrics.compactSpacing)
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
                .font(.clashDisplay(.regular, size: MovieLayoutMetrics.descriptionSize))
                .foregroundColor(Color.textSecondary)
                .lineLimit(isOverviewExpanded ? nil : 4)
                .lineSpacing(6.0)
                .animation(.easeInOut(duration: 0.2), value: isOverviewExpanded)
            if overview.count > 180 {
                Button(isOverviewExpanded ? "Réduire" : "Lire la suite") {
                    withAnimation(.easeInOut(duration: 0.25)) {
                        isOverviewExpanded.toggle()
                    }
                }
                .font(.clashDisplay(.medium, size: MovieLayoutMetrics.readMoreSize))
                .foregroundColor(Color.appAccent)
                .buttonStyle(.plain)
            }
        }
        .frame(maxWidth: 1000.0, alignment: .leading)
    }

    private var actionButtons: some View {
        HStack(spacing: MovieLayoutMetrics.itemSpacing) {
            // Big Play button with glow
            Button(action: onPlay) {
                HStack(spacing: 12) {
                    Image(systemName: "play.fill")
                        .font(.clashDisplay(.regular, size: 20))
                    Text("Regarder")
                        .font(.clashDisplay(.bold, size: MovieLayoutMetrics.buttonTextSize))
                }
                .foregroundColor(Color(red: 0.11, green: 0.11, blue: 0.12))
                .padding(.horizontal, 44)
                .padding(.vertical, 20)
                .background(Color.appAccent, in: Capsule())
                .shadow(
                    color: isHoveringPlay
                        ? Color.appAccent.opacity(0.6) : Color.appAccent.opacity(0.3),
                    radius: isHoveringPlay ? 25 : 12
                )
            }
            .buttonStyle(.plain)
            .scaleEffect(isHoveringPlay ? 1.05 : 1.0)
            .animation(.spring(response: 0.3), value: isHoveringPlay)
            .onHover { isHoveringPlay = $0 }

            // Trailer button
            MovieSecondaryButton(icon: "film", title: "Bande-annonce", action: {})

            // Favorite
            MovieIconButton(
                icon: isFavorite ? "heart.fill" : "heart",
                isActive: isFavorite,
                activeColor: Color.appAccent,
                action: {
                    toggleFavorite()
                }

            )
            .scaleEffect(favoriteScale)


            // Add to list

            MovieIconButton(icon: "plus", action: {})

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
                // Revert on failure
                await MainActor.run {
                    withAnimation { isFavorite = !newValue }
                }
            }
        }
    }

}


// MARK: - Reusable Button Components


private struct MovieSecondaryButton: View {

    let icon: String

    let title: String
    let action: () -> Void
    @State private var isHovered = false

    var body: some View {
        Button(action: action) {
            HStack(spacing: 10) {
                Image(systemName: icon)
                Text(title)
            }
            .font(.clashDisplay(.medium, size: 16))
            .foregroundColor(.textPrimary)
            .padding(.horizontal, 24)
            .padding(.vertical, 16)
            .background(.ultraThinMaterial, in: Capsule())
            .overlay(
                Capsule()
                    .stroke(Color.white.opacity(isHovered ? 0.3 : 0.15), lineWidth: 1)
            )
        }
        .buttonStyle(.plain)
        .scaleEffect(isHovered ? 1.03 : 1.0)
        .animation(.spring(response: 0.3), value: isHovered)
        .onHover { isHovered = $0 }
    }
}

private struct MovieIconButton: View {
    let icon: String
    var isActive: Bool = false
    var activeColor: Color = .clear
    let action: () -> Void
    @State private var isHovered = false

    var body: some View {
        Button(action: action) {
            Image(systemName: icon)
                .font(.clashDisplay(.medium, size: 20))
                .foregroundColor(isActive ? activeColor : .textPrimary)
                .frame(width: 56, height: 56)
                .background(.ultraThinMaterial, in: Circle())
                .overlay(
                    Circle()
                        .stroke(Color.white.opacity(isHovered ? 0.3 : 0.15), lineWidth: 1)
                )
        }
        .buttonStyle(.plain)
        .scaleEffect(isHovered ? 1.05 : 1.0)
        .animation(.spring(response: 0.3), value: isHovered)
        .onHover { isHovered = $0 }
    }
}

// MARK: - Movie Metadata Badges

struct MovieMetadataBadges: View {
    let item: JellyfinItem
    var accentColor: Color = .clear

    var body: some View {
        HStack(spacing: 14) {
            // Rating with star
            if let rating = item.communityRating {
                HStack(spacing: 6) {
                    Image(systemName: "star.fill")
                        .foregroundColor(Color.appAccent)
                    Text(String(format: "%.1f", rating))
                        .fontWeight(.bold)
                }
                .font(.clashDisplay(.regular, size: 16))
                .foregroundColor(.textPrimary)
                .padding(.horizontal, 16)
                .padding(.vertical, 10)
                .background(.ultraThinMaterial, in: Capsule())
            }

            // Year
            if let year = item.productionYear {
                MetadataBadge(text: String(year))
            }

            // Duration
            if let duration = item.formattedDuration {
                MetadataBadge(text: duration)
            }

            // Rating (PG-13, etc)
            if let rating = item.officialRating {
                MetadataBadge(text: rating)
            }

            // Genres
            if let genres = item.genres {
                ForEach(genres.prefix(2), id: \.self) { genre in
                    MetadataBadge(text: genre)
                }
            }
        }
    }
}

struct MetadataBadge: View {
    let text: String

    var body: some View {
        Text(text)
            .font(.clashDisplay(.medium, size: 15))
            .foregroundColor(.textSecondary)
            .padding(.horizontal, 16)
            .padding(.vertical, 10)
            .background(Color.glassSurface.opacity(0.5), in: Capsule())
            .overlay(
                Capsule()
                    .stroke(Color.white.opacity(0.1), lineWidth: 1)
            )
    }
}

// MARK: - Movie Tab Bar

struct MovieTabBar: View {
    @Binding var selectedTab: MovieDetailTab

    var body: some View {
        VStack(spacing: 0) {
            HStack(spacing: 0) {
                ForEach(MovieDetailTab.allCases, id: \.self) { tab in
                    MovieTabButton(
                        tab: tab,
                        isSelected: selectedTab == tab,
                        action: {
                            withAnimation(.snappy) { selectedTab = tab }
                        }
                    )
                }
                Spacer()
            }

            // Separator line
            Rectangle()
                .fill(Color.white.opacity(0.1))
                .frame(height: 1)
        }
    }
}

private struct MovieTabButton: View {
    let tab: MovieDetailTab
    let isSelected: Bool
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            VStack(spacing: MovieLayoutMetrics.compactSpacing) {
                Text(tab.rawValue)
                    .font(.clashDisplay(isSelected ? .semibold : .medium, size: 16))
                    .foregroundColor(isSelected ? .textPrimary : .textSecondary)

                Rectangle()
                    .fill(isSelected ? Color.appAccent : Color.clear)
                    .frame(height: 2)
            }
        }
        .buttonStyle(.plain)
        .padding(.horizontal, 28)
    }
}

// MARK: - About Tab Content

struct AboutTabContent: View {
    let item: JellyfinItem
    @State private var mediaSource: MediaSource?
    @State private var isLoadingMedia = true
    @State private var selectedAudioIndex: Int?
    @State private var selectedSubtitleIndex: Int? = -1

    var body: some View {
        HStack(alignment: .top, spacing: 32) {

            // GAUCHE — Informations techniques (pistes, conteneur, débit)
            VStack(alignment: .leading, spacing: 16) {
                Label("Informations techniques", systemImage: "film")
                    .font(.clashDisplay(.bold, size: 16))
                    .foregroundColor(.textPrimary)
                    .padding(.bottom, 2)

                if let source = mediaSource {
                    mediaInfoView(source)
                } else if isLoadingMedia {
                    HStack(spacing: 8) {
                        ProgressView().tint(.appAccent).scaleEffect(0.7)
                        Text("Analyse des flux en cours…")
                            .font(.clashDisplay(.regular, size: 13))
                            .foregroundColor(.textTertiary)
                    }
                    .padding(.vertical, 8)
                } else {
                    Text("Aucune information technique disponible.")
                        .font(.clashDisplay(.regular, size: 13))
                        .foregroundColor(.textTertiary)
                        .padding(.vertical, 8)
                }
            }
            .frame(maxWidth: .infinity, alignment: .leading)

            // DROITE — Informations sur l'œuvre (genres, classification, note…)
            VStack(alignment: .leading, spacing: 16) {
                Label("Informations sur l'œuvre", systemImage: "info.circle")
                    .font(.clashDisplay(.bold, size: 16))
                    .foregroundColor(.textPrimary)
                    .padding(.bottom, 2)

                VStack(alignment: .leading, spacing: 0) {
                    if let genres = item.genres, !genres.isEmpty {
                        compactInfoRow(label: "Genres", value: genres.joined(separator: ", "))
                    }

                    if let rating = item.officialRating {
                        compactInfoRow(label: "Classification", value: rating)
                    }

                    if let year = item.productionYear {
                        compactInfoRow(label: "Année", value: String(year))
                    }

                    if let duration = item.formattedDuration {
                        compactInfoRow(label: "Durée", value: duration)
                    }

                    if let communityRating = item.communityRating {
                        compactInfoRow(
                            label: "Note", value: String(format: "%.1f / 10", communityRating))
                    }
                }
            }
            .frame(maxWidth: .infinity, alignment: .leading)
        }
        .padding(.horizontal, MovieLayoutMetrics.horizontalPadding)
        .task { await loadMediaInfo() }
    }

    // MARK: - Media Info View
    @ViewBuilder
    private func mediaInfoView(_ source: MediaSource) -> some View {
        // Video & file info
        VStack(spacing: 0) {
            if let video = source.videoStreams.first {
                techInfoRow(
                    icon: "play.rectangle.fill",
                    label: "Vidéo",
                    value: [
                        video.resolutionLabel,
                        video.codec?.uppercased(),
                        video.formattedBitrate,
                        video.averageFrameRate.map { "\(Int($0)) fps" },
                        video.videoRange
                    ].compactMap { $0 }.joined(separator: " · ")
                )
            }
            if let container = source.container {
                techInfoRow(
                    icon: "doc.fill",
                    label: "Format",
                    value: container.uppercased() + (source.formattedSize.map { " · \($0)" } ?? "")
                )
            }
        }
        .background(Color.glassSurface.opacity(0.3), in: RoundedRectangle(cornerRadius: 12))
        .overlay(
            RoundedRectangle(cornerRadius: 12)
                .stroke(Color.white.opacity(0.06), lineWidth: 1)
        )

        // Audio tracks
        if !source.audioStreams.isEmpty {
            trackSection(
                title: "Pistes audio",
                icon: "speaker.wave.3.fill",
                tracks: source.audioStreams,
                selected: $selectedAudioIndex,
                trackIcon: "speaker.wave.2.fill"
            )
        }

        // Subtitle tracks
        if !source.subtitleStreams.isEmpty {
            VStack(alignment: .leading, spacing: 10) {
                Label("Sous-titres", systemImage: "captions.bubble.fill")
                    .font(.clashDisplay(.bold, size: 15))
                    .foregroundColor(.textPrimary)

                streamButton(
                    title: "Désactivé",
                    subtitle: nil,
                    isSelected: selectedSubtitleIndex == -1,
                    icon: "xmark.circle"
                ) {
                    withAnimation(.spring(response: 0.3)) { selectedSubtitleIndex = -1 }
                }

                ForEach(source.subtitleStreams) { track in
                    let title = track.displayTitle ?? track.language ?? "Piste \(track.index)"
                    let sub = [
                        track.codec?.uppercased(),
                        track.isForced == true ? "Forcé" : nil,
                        track.isExternal == true ? "Externe" : nil
                    ].compactMap { $0 }.joined(separator: " · ")

                    streamButton(
                        title: title,
                        subtitle: sub.isEmpty ? nil : sub,
                        isSelected: selectedSubtitleIndex == track.index,
                        icon: "text.bubble"
                    ) {
                        withAnimation(.spring(response: 0.3)) { selectedSubtitleIndex = track.index }
                    }
                }
            }
        }
    }

    // MARK: - Helpers
    private func techInfoRow(icon: String, label: String, value: String) -> some View {
        VStack(spacing: 0) {
            HStack(spacing: 12) {
                Image(systemName: icon)
                    .font(.system(size: 13))
                    .foregroundColor(.appAccent)
                    .frame(width: 18)
                Text(label)
                    .font(.clashDisplay(.medium, size: 13))
                    .foregroundColor(.textTertiary)
                    .frame(width: 55, alignment: .leading)
                Text(value)
                    .font(.clashDisplay(.medium, size: 13))
                    .foregroundColor(.textPrimary)
                    .lineLimit(1)
                Spacer()
            }
            .padding(.horizontal, 14)
            .padding(.vertical, 11)
            Rectangle().fill(Color.white.opacity(0.04)).frame(height: 1)
        }
    }

    private func trackSection(title: String, icon: String, tracks: [MediaStream], selected: Binding<Int?>, trackIcon: String) -> some View {
        VStack(alignment: .leading, spacing: 10) {
            Label(title, systemImage: icon)
                .font(.clashDisplay(.bold, size: 15))
                .foregroundColor(.textPrimary)

            ForEach(tracks) { track in
                let displayTitle = track.displayTitle ?? track.language ?? "Piste \(track.index)"
                let sub = [track.codec?.uppercased(), track.channelLabel]
                    .compactMap { $0 }.joined(separator: " · ")

                streamButton(
                    title: displayTitle,
                    subtitle: sub.isEmpty ? nil : sub,
                    isSelected: selected.wrappedValue == track.index,
                    icon: trackIcon
                ) {
                    withAnimation(.spring(response: 0.3)) { selected.wrappedValue = track.index }
                }
            }
        }
    }

    private func streamButton(title: String, subtitle: String?, isSelected: Bool, icon: String, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            HStack(spacing: 10.0) {
                Image(systemName: icon)
                    .font(.system(size: 12.0))
                    .foregroundColor(isSelected ? Color.appAccent : Color.textTertiary)
                    .frame(width: 18.0)
                VStack(alignment: .leading, spacing: 2.0) {
                    Text(title)
                        .font(Font.clashDisplay(ClashDisplayWeight.medium, size: 13.0))
                        .foregroundColor(isSelected ? Color.textPrimary : Color.textSecondary)
                    if let sub = subtitle, !sub.isEmpty {
                        Text(sub)
                            .font(Font.clashDisplay(ClashDisplayWeight.regular, size: 11.0))
                            .foregroundColor(Color.textTertiary)
                    }
                }
                Spacer()
                if isSelected {
                    Image(systemName: "checkmark.circle.fill")
                        .font(.system(size: 16.0))
                        .foregroundColor(Color.appAccent)
                        .transition(.scale.combined(with: .opacity))
                }
            }
            .padding(.horizontal, 12.0)
            .padding(.vertical, 9.0)
            .background(
                RoundedRectangle(cornerRadius: 10.0)
                    .fill(isSelected ? Color.appAccent.opacity(0.1) : Color.glassSurface.opacity(0.3))
            )
            .overlay(
                RoundedRectangle(cornerRadius: 10.0)
                    .stroke(isSelected ? Color.appAccent.opacity(0.3) : Color.white.opacity(0.04), lineWidth: 1.0)
            )
        }
        .buttonStyle(.plain)
    }

    private func compactInfoRow(label: String, value: String) -> some View {
        VStack(spacing: 0) {
            HStack(alignment: .top) {
                Text(label)
                    .font(Font.clashDisplay(ClashDisplayWeight.medium, size: 14.0))
                    .foregroundColor(Color.textTertiary)
                    .frame(width: 120.0, alignment: .leading)

                Text(value)
                    .font(Font.clashDisplay(ClashDisplayWeight.medium, size: 15.0))
                    .foregroundColor(Color.textPrimary)
                    .frame(maxWidth: .infinity, alignment: .leading)
            }
            .padding(.vertical, 14.0)

            Rectangle()
                .fill(Color.white.opacity(0.06))
                .frame(height: 1.0)
        }
    }

    // MARK: - Data
    private func loadMediaInfo() async {
        do {
            let info = try await JellyfinAPI.shared.getPlaybackInfo(itemId: item.id)
            await MainActor.run {
                mediaSource = info.mediaSources.first
                if let defaultAudio = mediaSource?.audioStreams.first(where: { $0.isDefault == true }) {
                    selectedAudioIndex = defaultAudio.index
                } else if let first = mediaSource?.audioStreams.first {
                    selectedAudioIndex = first.index
                }
                if let defaultSub = mediaSource?.subtitleStreams.first(where: { $0.isDefault == true }) {
                    selectedSubtitleIndex = defaultSub.index
                }
                isLoadingMedia = false
            }
        } catch {
            await MainActor.run { isLoadingMedia = false }
            Logger.error("Failed to load media info: \(error)")
        }
    }

}


struct MovieInfoRow: View {

    let label: String

    let value: String


    var body: some View {

        VStack(alignment: .leading, spacing: 8) {
            Text(label)
                .font(.clashDisplay(.medium, size: 14))
                .foregroundColor(.textTertiary)

            Text(value)
                .font(.clashDisplay(.medium, size: 18))
                .foregroundColor(.textPrimary)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }
}

// MARK: - Movie Cast Tab Content

struct MovieCastTabContent: View {
    let item: JellyfinItem

    var body: some View {
        VStack(alignment: .leading, spacing: MovieLayoutMetrics.sectionSpacing) {
            Text("Casting principal")
                .font(.clashDisplay(.bold, size: MovieLayoutMetrics.sectionTitleSize))
                .foregroundColor(.textPrimary)
                .padding(.horizontal, MovieLayoutMetrics.horizontalPadding)

            if let people = item.people, !people.isEmpty {
                let actors = people.filter { $0.type == "Actor" }

                LazyVGrid(
                    columns: Array(
                        repeating: GridItem(.flexible(), spacing: MovieLayoutMetrics.itemSpacing),
                        count: MovieLayoutMetrics.castColumns
                    ),
                    spacing: MovieLayoutMetrics.sectionSpacing
                ) {
                    ForEach(actors.prefix(16)) { person in
                        MovieCastMemberCard(person: person)
                    }
                }
                .padding(.horizontal, MovieLayoutMetrics.horizontalPadding)
            } else {
                Text("Information de casting non disponible")
                    .foregroundColor(.textSecondary)
                    .font(.clashDisplay(.regular, size: 16))
                    .padding(.horizontal, MovieLayoutMetrics.horizontalPadding)
            }
        }
    }
}

struct MovieCastMemberCard: View {
    let person: Person
    @State private var isHovered = false

    var body: some View {
        VStack(spacing: 12) {
            // Photo circle
            personPhoto
                .frame(
                    width: MovieLayoutMetrics.castPhotoSize,
                    height: MovieLayoutMetrics.castPhotoSize
                )
                .clipShape(Circle())
                .overlay(
                    Circle()
                        .stroke(Color.white.opacity(isHovered ? 0.3 : 0.1), lineWidth: 2)
                )
                .shadow(
                    color: isHovered ? Color.appAccent.opacity(0.3) : .clear,
                    radius: 12
                )

            // Name
            Text(person.name)
                .font(.clashDisplay(.semibold, size: 14))
                .foregroundColor(.textPrimary)
                .lineLimit(1)

            // Character
            if let role = person.role {
                Text(role)
                    .font(.clashDisplay(.regular, size: 12))
                    .foregroundColor(.textTertiary)
                    .lineLimit(1)
            }
        }
        .scaleEffect(isHovered ? 1.05 : 1.0)
        .animation(.spring(response: 0.3), value: isHovered)
        .onHover { isHovered = $0 }
    }

    @ViewBuilder
    private var personPhoto: some View {
        if let tag = person.primaryImageTag {
            KFImage(
                JellyfinAPI.shared.getImageURL(
                    itemId: person.id,
                    type: .primary,
                    tag: tag,
                    maxWidth: 200
                )
            )
            .placeholder { personPlaceholder }
            .fade(duration: 0.25)
            .cacheOriginalImage()
            .resizable()
            .scaledToFill()
        } else {
            personPlaceholder
        }
    }

    private var personPlaceholder: some View {
        Circle()
            .fill(Color.glassSurface)
            .overlay(
                Image(systemName: "person.fill")
                    .font(.clashDisplay(.regular, size: 32))
                    .foregroundColor(.textTertiary)
            )
    }
}

// MARK: - Movie Similar Content

struct MovieSimilarContent: View {
    let item: JellyfinItem
    @State private var similarItems: [JellyfinItem] = []
    @State private var isLoading = true

    private var userId: String {
        Session.userId
    }

    var body: some View {
        VStack(alignment: .leading, spacing: MovieLayoutMetrics.sectionSpacing) {
            Text("Films similaires")
                .font(.clashDisplay(.bold, size: MovieLayoutMetrics.sectionTitleSize))
                .foregroundColor(.textPrimary)
                .padding(.horizontal, MovieLayoutMetrics.horizontalPadding)

            if isLoading {
                ProgressView()
                    .frame(maxWidth: .infinity, minHeight: 200)
            } else if similarItems.isEmpty {
                Text("Aucun film similaire trouvé")
                    .foregroundColor(.textSecondary)
                    .font(.clashDisplay(.regular, size: 16))
                    .padding(.horizontal, MovieLayoutMetrics.horizontalPadding)
            } else {
                ScrollView(.horizontal, showsIndicators: false) {
                    HStack(spacing: MovieLayoutMetrics.itemSpacing) {
                        ForEach(similarItems) { similar in
                            MovieSimilarCard(item: similar)
                        }
                    }
                    .padding(.horizontal, MovieLayoutMetrics.horizontalPadding)
                    .padding(.vertical, 4)
                }
            }
        }
        .task {
            await loadSimilar()
        }
    }

    private func loadSimilar() async {
        do {
            similarItems = try await JellyfinAPI.shared.getSimilarItems(
                itemId: item.id,
                userId: userId,
                limit: 12
            )
        } catch {
            Logger.error("Failed to load similar movies: \(error)")
        }
        isLoading = false
    }
}

struct MovieSimilarCard: View {
    let item: JellyfinItem
    @State private var isHovered = false

    private static let cardWidth: CGFloat = 180
    private static let cardHeight: CGFloat = 270

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            // Poster
            JellyfinImageView.poster(item: item, width: 280)
                .frame(width: Self.cardWidth, height: Self.cardHeight)
                .clipShape(RoundedRectangle(cornerRadius: MovieLayoutMetrics.smallCardRadius))
                .overlay(
                    RoundedRectangle(cornerRadius: MovieLayoutMetrics.smallCardRadius)
                        .stroke(Color.white.opacity(isHovered ? 0.25 : 0.1), lineWidth: 1)
                )
                .shadow(
                    color: isHovered ? Color.appAccent.opacity(0.3) : .black.opacity(0.3),
                    radius: isHovered ? 18 : 10,
                    y: 6
                )

            // Title
            Text(item.name)
                .font(.clashDisplay(.semibold, size: 15))
                .foregroundColor(.textPrimary)
                .lineLimit(1)

            // Year + Rating
            HStack(spacing: 10) {
                if let year = item.productionYear {
                    Text(String(year))
                }
                if let rating = item.communityRating {
                    HStack(spacing: 4) {
                        Image(systemName: "star.fill")
                            .foregroundColor(.appAccent)
                        Text(String(format: "%.1f", rating))
                    }
                }
            }
            .font(.clashDisplay(.regular, size: 13))
            .foregroundColor(.textTertiary)
        }
        .frame(width: Self.cardWidth)
        .scaleEffect(isHovered ? 1.03 : 1.0)
        .animation(.spring(response: 0.3), value: isHovered)
        .onHover { isHovered = $0 }
    }
}

// MARK: - Movie Videos Tab Content

struct MovieVideosTabContent: View {
    let item: JellyfinItem
    @State private var trailers: [JellyfinItem] = []
    @State private var isLoading = true

    /// Bandes-annonces distantes (YouTube & co) fournies par Jellyfin
    private var remoteTrailers: [RemoteTrailer] { item.remoteTrailers ?? [] }

    /// Aucune vidéo à afficher, ni locale ni distante
    private var isEmpty: Bool { trailers.isEmpty && remoteTrailers.isEmpty }

    private var userId: String {
        Session.userId
    }

    var body: some View {
        VStack(alignment: .leading, spacing: MovieLayoutMetrics.sectionSpacing) {
            Text("Vidéos & Bande-annonces")
                .font(.clashDisplay(.bold, size: MovieLayoutMetrics.sectionTitleSize))
                .foregroundColor(.textPrimary)
                .padding(.horizontal, MovieLayoutMetrics.horizontalPadding)

            if isLoading {
                ProgressView()
                    .frame(maxWidth: .infinity, minHeight: 200)
            } else if isEmpty {
                Text("Aucune bande-annonce disponible")
                    .foregroundColor(.textSecondary)
                    .font(.clashDisplay(.regular, size: 16))
                    .padding(.horizontal, MovieLayoutMetrics.horizontalPadding)
            } else {
                ScrollView(.horizontal, showsIndicators: false) {
                    HStack(spacing: MovieLayoutMetrics.itemSpacing) {
                        ForEach(remoteTrailers) { trailer in
                            RemoteTrailerThumbnail(trailer: trailer)
                        }
                        ForEach(trailers) { trailer in
                            TrailerThumbnail(trailer: trailer)
                        }
                    }
                    .padding(.horizontal, MovieLayoutMetrics.horizontalPadding)
                    .padding(.vertical, 4)
                }
            }
        }
        .task {
            await loadTrailers()
        }
    }

    private func loadTrailers() async {
        do {
            trailers = try await JellyfinAPI.shared.getLocalTrailers(
                itemId: item.id,
                userId: userId
            )
        } catch {
            Logger.error("Failed to load trailers: \(error)")
        }
        isLoading = false
    }
}

/// Vignette d'une bande-annonce distante (`RemoteTrailers` de Jellyfin).
/// L'image vient de img.youtube.com ; le clic ouvre la vidéo dans le navigateur.
struct RemoteTrailerThumbnail: View {
    let trailer: RemoteTrailer

    @Environment(\.openURL) private var openURL
    @State private var isHovered = false

    private static let thumbnailWidth: CGFloat = 380
    private static let thumbnailHeight: CGFloat = 214

    private var thumbnailURL: URL? {
        guard let id = trailer.youtubeId else { return nil }
        return URL(string: "https://img.youtube.com/vi/\(id)/hqdefault.jpg")
    }

    var body: some View {
        Button {
            if let url = URL(string: trailer.url) { openURL(url) }
        } label: {
            VStack(alignment: .leading, spacing: 12) {
                ZStack {
                    if let thumbnailURL {
                        KFImage(thumbnailURL)
                            .placeholder { Color.glassSurface }
                            .fade(duration: 0.25)
                            .cacheOriginalImage()
                            .resizable()
                            .aspectRatio(16 / 9, contentMode: .fill)
                            .frame(width: Self.thumbnailWidth, height: Self.thumbnailHeight)
                    } else {
                        Color.glassSurface
                            .frame(width: Self.thumbnailWidth, height: Self.thumbnailHeight)
                    }

                    Circle()
                        .fill(Color.appAccent)
                        .frame(width: 70, height: 70)
                        .overlay(
                            Image(systemName: "play.fill")
                                .font(.clashDisplay(.regular, size: 28))
                                .foregroundColor(.cinemaBlack)
                                .offset(x: 2)
                        )
                        .shadow(color: Color.appAccent.opacity(0.4), radius: 18)
                        .scaleEffect(isHovered ? 1.1 : 1.0)
                }
                .frame(width: Self.thumbnailWidth, height: Self.thumbnailHeight)
                .clipShape(RoundedRectangle(cornerRadius: MovieLayoutMetrics.smallCardRadius))
                .overlay(
                    RoundedRectangle(cornerRadius: MovieLayoutMetrics.smallCardRadius)
                        .stroke(Color.white.opacity(isHovered ? 0.25 : 0.1), lineWidth: 1)
                )

                Text(trailer.name ?? "Bande-annonce")
                    .font(.clashDisplay(.medium, size: 15))
                    .foregroundColor(.textPrimary)
                    .lineLimit(1)
                    .frame(width: Self.thumbnailWidth, alignment: .leading)
            }
        }
        .buttonStyle(.plain)
        .scaleEffect(isHovered ? 1.02 : 1.0)
        .animation(.spring(response: 0.3), value: isHovered)
        .onHover { isHovered = $0 }
    }
}

struct TrailerThumbnail: View {
    let trailer: JellyfinItem
    @State private var isHovered = false

    private static let thumbnailWidth: CGFloat = 380
    private static let thumbnailHeight: CGFloat = 214

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            ZStack {
                // Trailer thumbnail
                JellyfinImageView.thumbnail(item: trailer, width: 760)
                    .frame(width: Self.thumbnailWidth, height: Self.thumbnailHeight)

                // Play overlay
                Circle()
                    .fill(Color.appAccent)
                    .frame(width: 70, height: 70)
                    .overlay(
                        Image(systemName: "play.fill")
                            .font(.clashDisplay(.regular, size: 28))
                            .foregroundColor(.cinemaBlack)
                            .offset(x: 2)
                    )
                    .shadow(color: Color.appAccent.opacity(0.4), radius: 18)
                    .scaleEffect(isHovered ? 1.1 : 1.0)
            }
            .clipShape(RoundedRectangle(cornerRadius: MovieLayoutMetrics.smallCardRadius))
            .overlay(
                RoundedRectangle(cornerRadius: MovieLayoutMetrics.smallCardRadius)
                    .stroke(Color.white.opacity(isHovered ? 0.25 : 0.1), lineWidth: 1)
            )

            Text(trailer.name)
                .font(.clashDisplay(.medium, size: 15))
                .foregroundColor(.textPrimary)
                .lineLimit(1)
        }
        .scaleEffect(isHovered ? 1.02 : 1.0)
        .animation(.spring(response: 0.3), value: isHovered)
        .onHover { isHovered = $0 }
    }
}

// MARK: - Preview

#Preview("Movie Detail View") {
    MovieDetailView(
        item: JellyfinItem(
            id: "dune2",
            name: "Dune: Part Two",
            type: "Movie",
            collectionType: nil,
            runTimeTicks: 99_600_000_000,
            imageTags: nil,
            backdropImageTags: nil,
            parentIndexNumber: nil,
            indexNumber: nil,
            parentId: nil,
            productionYear: 2024,
            overview:
                "Paul Atreides s'unit à Chani et aux Fremen pour mener la révolte contre ceux qui ont détruit sa famille.",
            premiereDate: "2024-02-28T00:00:00.0000000Z",
            userData: nil,
            seriesName: nil,
            seriesId: nil,
            seasonId: nil,
            genres: ["Action", "Aventure", "Sci-Fi"],
            people: nil,
            officialRating: "PG-13",
            communityRating: 8.8,
            criticRating: nil,
            tagline: "Un voyage épique au-delà des étoiles",
            status: nil,
            endDate: nil,
            remoteTrailers: nil,
            parentBackdropImageTags: nil,
            seriesPrimaryImageTag: nil,
            parentThumbImageTag: nil,
            parentThumbItemId: nil,
            parentLogoImageTag: nil,
            parentLogoItemId: nil
        )
    )
    .frame(width: 1600, height: 1000)
}
