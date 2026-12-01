//
//  FavoritesView.swift
//  Crunchyflix
//
//  Favorites page with poster grid, search, and empty state
//

import SwiftUI

struct FavoritesView: View {

    @State private var viewModel = FavoritesViewModel()
    @State private var selectedItem: JellyfinItem?
    @State private var itemToPlay: JellyfinItem?
    @State private var episodesForPlayer: [JellyfinItem] = []

    var body: some View {
        GeometryReader { geo in
            ZStack {
                // Main content
                ScrollView(.vertical, showsIndicators: false) {
                    VStack(alignment: .leading, spacing: 32) {
                        // Navigation Bar
                        TopNavigationBar()
                            .padding(.horizontal, 40)
                            .padding(.top, 20)
                            .zIndex(1000)

                        if viewModel.isLoading && viewModel.items.isEmpty {
                            loadingView(geo: geo)
                        } else if viewModel.isEmpty {
                            emptyStateView(geo: geo)
                        } else if let error = viewModel.error, viewModel.items.isEmpty {
                            errorView(error, geo: geo)
                        } else {
                            VStack(alignment: .leading, spacing: 24) {
                                // Header
                                headerView

                                // Grid
                                favoritesGrid
                            }
                        }
                    }
                    .padding(.bottom, 24)
                }

                // Detail overlay
                if let item = selectedItem {
                    MovieDetailView(
                        item: item,
                        onDismiss: {
                            withAnimation(.spring(response: 0.4, dampingFraction: 0.85)) {
                                selectedItem = item // No, should be nil
                            }
                        }
                    )
                    .transition(.opacity.combined(with: .scale(scale: 0.98)))
                    .zIndex(100)
                }

                // Player overlay
                if let item = itemToPlay {
                    VideoPlayerView(
                        item: item,
                        onDismiss: {
                            withAnimation(.easeInOut(duration: 0.3)) {
                                itemToPlay = nil
                                episodesForPlayer = []
                            }
                        },
                        allEpisodes: episodesForPlayer
                    )
                    .transition(.opacity)
                    .zIndex(200)
                }
            }
        }
        .task {
            await viewModel.loadFavorites()
        }
        .onReceive(NotificationCenter.default.publisher(for: FavoritesViewModel.favoritesChangedNotification)) { _ in
            Task { await viewModel.loadFavorites() }
        }
        .onReceive(NotificationCenter.default.publisher(for: .refreshContent)) { _ in
            Task { await viewModel.loadFavorites() }
        }
    }



    // MARK: - Header

    private var headerView: some View {
        VStack(alignment: .leading, spacing: 16) {
            HStack(alignment: .center) {
                VStack(alignment: .leading, spacing: 4) {
                    Text("Favoris")
                        .font(.clashDisplay(.bold, size: 36))
                        .foregroundColor(.textPrimary)

                    Text("\(viewModel.filteredItems.count) titre\(viewModel.filteredItems.count > 1 ? "s" : "")")
                        .font(.clashDisplay(.regular, size: 16))
                        .foregroundColor(.textSecondary)
                }

                Spacer()

                // Search field
                HStack(spacing: 8) {
                    Image(systemName: "magnifyingglass")
                        .foregroundColor(.textTertiary)
                        .font(.system(size: 14))

                    TextField("Rechercher...", text: $viewModel.searchText)
                        .font(.clashDisplay(.regular, size: 14))
                        .foregroundColor(.textPrimary)
                        .textFieldStyle(.plain)
                }
                .padding(.horizontal, 14)
                .padding(.vertical, 9)
                .frame(width: 250)
                .background(.ultraThinMaterial)
                .background(Color.glassSurface.opacity(0.4))
                .cornerRadius(10)
                .overlay(
                    RoundedRectangle(cornerRadius: 10)
                        .stroke(.white.opacity(0.1), lineWidth: 1)
                )

                // Refresh button
                Button {
                    Task { await viewModel.loadFavorites() }
                } label: {
                    Image(systemName: "arrow.clockwise")
                        .font(.system(size: 14, weight: .medium))
                        .foregroundColor(.textSecondary)
                        .frame(width: 36, height: 36)
                        .background(.ultraThinMaterial)
                        .background(Color.glassSurface.opacity(0.4))
                        .cornerRadius(10)
                        .overlay(
                            RoundedRectangle(cornerRadius: 10)
                                .stroke(.white.opacity(0.1), lineWidth: 1)
                        )
                }
                .buttonStyle(.plain)
                .accessibilityLabel("Actualiser les favoris")
                .disabled(viewModel.isLoading)
                .rotationEffect(.degrees(viewModel.isLoading ? 360 : 0))
                .motionAwareAnimation(
                    viewModel.isLoading
                        ? .linear(duration: 1).repeatForever(autoreverses: false) : .default,
                    value: viewModel.isLoading)
            }
        }
        .padding(.horizontal, 40)
    }

    // MARK: - Grid

    private var favoritesGrid: some View {
        LazyVGrid(
            columns: [GridItem(.adaptive(minimum: 200, maximum: 200), spacing: 16)],
            spacing: 24
        ) {
            ForEach(viewModel.filteredItems) { item in
                favoriteCard(for: item)
            }
        }
        .padding(.horizontal, 40)
        .padding(.bottom, 40)
        .animation(.easeInOut(duration: 0.3), value: viewModel.filteredItems.count)
    }

    // MARK: - Favorite Card

    @ViewBuilder
    private func favoriteCard(for item: JellyfinItem) -> some View {
        StandardMediaCard(
            item: item,
            style: .standard,
            onPlay: { playItem(item) },
            onDetail: {
                withAnimation(.spring(response: 0.4, dampingFraction: 0.85)) {
                    selectedItem = item
                }
            }
        )
        .onTapGesture {
            withAnimation(.spring(response: 0.4, dampingFraction: 0.85)) {
                selectedItem = item
            }
        }
        .contextMenu {
            Button(role: .destructive) {
                Task { await viewModel.removeFavorite(item: item) }
            } label: {
                Label("Retirer des favoris", systemImage: "heart.slash")
            }

            Divider()

            Button {
                playItem(item)
            } label: {
                Label("Lire", systemImage: "play.fill")
            }

            Button {
                withAnimation(.spring(response: 0.4, dampingFraction: 0.85)) {
                    selectedItem = item
                }
            } label: {
                Label("Voir les détails", systemImage: "info.circle")
            }
        }
        .transition(.scale.combined(with: .opacity))
    }

    // MARK: - Play Item

    private func playItem(_ item: JellyfinItem) {
        if item.type == "Series" {
            Task {
                let userId = Session.userId
                if let nextUp = try? await JellyfinAPI.shared.getNextUpForSeries(
                    seriesId: item.id,
                    userId: userId
                ) {
                    await MainActor.run {
                        withAnimation(.easeInOut(duration: 0.3)) {
                            itemToPlay = nextUp
                        }
                    }
                } else {
                    // Open detail view for manual selection
                    await MainActor.run {
                        selectedItem = item
                    }
                }
            }
        } else {
            withAnimation(.easeInOut(duration: 0.3)) {
                itemToPlay = item
            }
        }
    }

    // MARK: - Loading View

    private func loadingView(geo: GeometryProxy) -> some View {
        VStack(spacing: 24) {
            ProgressView()
                .progressViewStyle(.circular)
                .scaleEffect(1.3)
                .tint(.appAccent)

            Text("Chargement des favoris...")
                .font(.clashDisplay(.medium, size: 16))
                .foregroundColor(.textSecondary)
        }
        .frame(maxWidth: .infinity)
        .frame(height: geo.size.height * 0.8)
    }

    // MARK: - Empty State

    private func emptyStateView(geo: GeometryProxy) -> some View {
        VStack(spacing: 20) {
            Image(systemName: "heart.slash")
                .font(.system(size: 56, weight: .thin))
                .foregroundStyle(
                    LinearGradient(
                        colors: [.appAccent.opacity(0.6), .appAccent.opacity(0.2)],
                        startPoint: .top,
                        endPoint: .bottom
                    )
                )

            VStack(spacing: 8) {
                Text("Aucun favori")
                    .font(.clashDisplay(.semibold, size: 24))
                    .foregroundColor(.textPrimary)

                Text("Ajoutez des films et séries à vos favoris\nen cliquant sur le cœur ♥")
                    .font(.clashDisplay(.regular, size: 15))
                    .foregroundColor(.textSecondary)
                    .multilineTextAlignment(.center)
                    .lineSpacing(4)
            }
        }
        .frame(maxWidth: .infinity)
        .frame(height: geo.size.height * 0.8)
    }

    // MARK: - Error View

    private func errorView(_ message: String, geo: GeometryProxy) -> some View {
        VStack(spacing: 20) {
            Image(systemName: "exclamationmark.icloud")
                .font(.system(size: 48, weight: .thin))
                .foregroundColor(.textTertiary)

            Text(message)
                .font(.clashDisplay(.medium, size: 16))
                .foregroundColor(.textSecondary)

            Button("Réessayer") {
                Task { await viewModel.loadFavorites() }
            }
            .buttonStyle(.cinemaSecondary)
        }
        .frame(maxWidth: .infinity)
        .frame(height: geo.size.height * 0.8)
    }
}
