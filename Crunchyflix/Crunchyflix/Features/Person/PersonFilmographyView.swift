//
//  PersonFilmographyView.swift
//  Crunchyflix
//
//  Vue affichant tous les films/séries d'un acteur spécifique
//

import Kingfisher
import SwiftUI

struct PersonFilmographyView: View {

    let person: Person
    var onDismiss: () -> Void
    var onItemSelected: ((JellyfinItem) -> Void)?

    @State private var items: [JellyfinItem] = []
    @State private var isLoading = true
    @State private var errorMessage: String?

    private var userId: String {
        Session.userId
    }

    var body: some View {
        ZStack {
            // Background
            CinemaBackgroundView()

            VStack(alignment: .leading, spacing: 0) {
                // Header
                headerView

                // Content
                if isLoading {
                    loadingView
                } else if let error = errorMessage {
                    errorView(error)
                } else if items.isEmpty {
                    emptyView
                } else {
                    contentGrid
                }
            }
        }
        .task {
            await loadFilmography()
        }
        .focusable()
        .focusEffectDisabled()
        .onKeyPress(.escape) {
            onDismiss()
            return .handled
        }
    }

    // MARK: - Header

    private var headerView: some View {
        HStack(spacing: 20) {
            // Back button
            Button(action: onDismiss) {
                HStack(spacing: 8) {
                    Image(systemName: "chevron.left")
                    Text("Retour")
                }
                .font(.clashDisplay(.medium, size: 16))
                .foregroundColor(.textSecondary)
            }
            .buttonStyle(.plain)

            Spacer()

            // Person info
            HStack(spacing: 16) {
                // Photo
                // Kingfisher, comme partout ailleurs : cache mémoire + disque,
                // décodage hors thread principal (UI-08)
                KFImage(
                    JellyfinAPI.shared.getImageURL(
                        itemId: person.id,
                        type: .primary,
                        tag: person.primaryImageTag,
                        maxWidth: 100
                    )
                )
                .placeholder {
                    Circle()
                        .fill(Color.glassSurface)
                        .overlay(
                            Image(systemName: "person.fill")
                                .font(.clashDisplay(.regular, size: 20))
                                .foregroundColor(.textTertiary)
                        )
                }
                .fade(duration: 0.25)
                .cacheOriginalImage()
                .resizable()
                .scaledToFill()
                .frame(width: 50, height: 50)
                .clipShape(Circle())

                VStack(alignment: .leading, spacing: 4) {
                    Text(person.name)
                        .font(.clashDisplay(.bold, size: 24))
                        .foregroundColor(.textPrimary)

                    Text(
                        "\(items.count) film\(items.count > 1 ? "s" : "") / série\(items.count > 1 ? "s" : "")"
                    )
                    .font(.clashDisplay(.regular, size: 14))
                    .foregroundColor(.textSecondary)
                }
            }

            Spacer()
        }
        .padding(.horizontal, 40)
        .padding(.vertical, 20)
        .background(Color.black.opacity(0.3))
    }

    // MARK: - Loading

    private var loadingView: some View {
        VStack {
            Spacer()
            ProgressView()
                .progressViewStyle(CircularProgressViewStyle(tint: .white))
                .scaleEffect(1.5)
            Text("Chargement de la filmographie...")
                .font(.clashDisplay(.regular, size: 14))
                .foregroundColor(.textSecondary)
                .padding(.top, 16)
            Spacer()
        }
        .frame(maxWidth: .infinity)
    }

    // MARK: - Error

    private func errorView(_ message: String) -> some View {
        VStack(spacing: 16) {
            Spacer()
            Image(systemName: "exclamationmark.triangle")
                .font(.clashDisplay(.regular, size: 48))
                .foregroundColor(.orange)
            Text(message)
                .font(.clashDisplay(.regular, size: 16))
                .foregroundColor(.textSecondary)
            Button("Réessayer") {
                Task { await loadFilmography() }
            }
            .buttonStyle(.cinemaPrimary)
            Spacer()
        }
        .frame(maxWidth: .infinity)
    }

    // MARK: - Empty

    private var emptyView: some View {
        VStack(spacing: 16) {
            Spacer()
            Image(systemName: "film")
                .font(.clashDisplay(.regular, size: 48))
                .foregroundColor(.textTertiary)
            Text("Aucun film ou série trouvé")
                .font(.clashDisplay(.medium, size: 18))
                .foregroundColor(.textSecondary)
            Spacer()
        }
        .frame(maxWidth: .infinity)
    }

    // MARK: - Content Grid

    private var contentGrid: some View {
        ScrollView {
            LazyVGrid(
                columns: [GridItem(.adaptive(minimum: 160, maximum: 200), spacing: 24)],
                spacing: 30
            ) {
                ForEach(items) { item in
                    Button(action: { onItemSelected?(item) }) {
                        StandardMediaCard(item: item, style: .standard)
                    }
                    .buttonStyle(.plain)
                }
            }
            .padding(40)
        }
    }

    // MARK: - Data Loading

    private func loadFilmography() async {
        isLoading = true
        errorMessage = nil

        do {
            items = try await JellyfinAPI.shared.getItemsByPerson(
                personId: person.id,
                userId: userId,
                limit: 100
            )
        } catch {
            errorMessage = "Impossible de charger la filmographie"
            Logger.error("PersonFilmography Error: \(error)")
        }

        isLoading = false
    }
}
