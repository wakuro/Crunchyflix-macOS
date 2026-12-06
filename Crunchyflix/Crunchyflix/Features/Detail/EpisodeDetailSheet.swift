//
//  EpisodeDetailSheet.swift
//  Crunchyflix
//
//  Fiche d'épisode — mise en page deux colonnes pensée pour un écran large.
//
//  L'ancienne version empilait tout en une seule colonne haute de 80 % de
//  l'écran : la vignette occupait le premier tiers, et le synopsis, la fiche
//  technique et les pistes se découvraient au défilement. Sur un écran
//  d'ordinateur on lit large, pas long — la mise en page sépare donc
//  l'identité de l'épisode (à gauche, avec l'action principale toujours
//  visible) de ses détails (à droite, seule zone qui défile).
//

import SwiftUI

// MARK: - Episode Detail Sheet

struct EpisodeDetailSheet: View {
    let episode: JellyfinItem
    var onDismiss: (() -> Void)?
    var onPlay: ((Int?, Int?) -> Void)?

    @State private var mediaSource: MediaSource?
    @State private var isLoadingMedia = true
    @State private var selectedAudioIndex: Int?
    @State private var selectedSubtitleIndex: Int? = -1
    @State private var appearAnimation = false
    @State private var isHoveringPlay = false
    @State private var isHoveringClose = false

    // MARK: - Dimensions

    /// La fiche est bornée : au-delà, les lignes de texte deviennent trop
    /// longues pour être lues confortablement, et la vignette s'étire.
    private var sheetWidth: CGFloat {
        let available = NSScreen.main?.visibleFrame.width ?? 1440
        return min(1080, max(880, available * 0.78))
    }

    private var sheetHeight: CGFloat {
        let available = NSScreen.main?.visibleFrame.height ?? 900
        return min(660, max(560, available * 0.8))
    }

    private let leftColumnWidth: CGFloat = 420

    var body: some View {
        ZStack(alignment: .topTrailing) {
            backdropLayer

            HStack(spacing: 0) {
                identityColumn
                    .frame(width: leftColumnWidth)

                separator

                detailsColumn
                    .frame(maxWidth: .infinity)
            }
            .background {
                if ThemeManager.shared.currentSkin == .obsidian { ObsidianGlassBackground() }
                else { Rectangle().fill(.ultraThinMaterial).background(Color.glassSurface.opacity(0.6)) }
            }
            .clipShape(RoundedRectangle(cornerRadius: 20))
            .overlay(
                RoundedRectangle(cornerRadius: 20)
                    .stroke(
                        LinearGradient(
                            colors: [.white.opacity(0.22), .white.opacity(0.06)],
                            startPoint: .topLeading,
                            endPoint: .bottomTrailing
                        ),
                        lineWidth: 1
                    )
            )
            .shadow(color: .black.opacity(0.55), radius: 44, y: 22)
            .scaleEffect(appearAnimation ? 1.0 : 0.97)
            .opacity(appearAnimation ? 1.0 : 0)

            closeButton
                .padding(14)
        }
        .frame(width: sheetWidth, height: sheetHeight)
        .task { await loadMediaInfo() }
        .onAppear {
            withAnimation(.spring(response: 0.42, dampingFraction: 0.8)) {
                appearAnimation = true
            }
        }
    }

    // MARK: - Backdrop

    private var backdropLayer: some View {
        ZStack {
            JellyfinImageView.episodeThumbnail(item: episode, width: 1200)
                .aspectRatio(contentMode: .fill)
                .frame(maxWidth: .infinity, maxHeight: .infinity)
                .blur(radius: 80)
                .saturation(0.7)
                .opacity(0.3)

            RadialGradient(
                colors: [
                    Color.cinemaBlack.opacity(0.85),
                    Color.cinemaBlack.opacity(0.95),
                ],
                center: .center,
                startRadius: 100,
                endRadius: 500
            )
        }
        .ignoresSafeArea()
    }

    private var separator: some View {
        Rectangle()
            .fill(Color.white.opacity(0.08))
            .frame(width: 1)
    }

    // MARK: - Colonne gauche : identité de l'épisode

    private var identityColumn: some View {
        VStack(alignment: .leading, spacing: 0) {
            thumbnail

            VStack(alignment: .leading, spacing: 14) {
                titleBlock
                factsGrid
            }
            .padding(.horizontal, 22)
            .padding(.top, 18)

            Spacer(minLength: 16)

            playButton
                .padding(.horizontal, 22)
                .padding(.bottom, 22)
        }
    }

    private var thumbnail: some View {
        ZStack(alignment: .bottom) {
            JellyfinImageView.episodeThumbnail(item: episode, width: 900)
                .aspectRatio(16 / 9, contentMode: .fill)
                .frame(width: leftColumnWidth, height: leftColumnWidth * 9 / 16)
                .clipped()

            LinearGradient(
                stops: [
                    .init(color: .clear, location: 0.45),
                    .init(color: Color.cinemaBlack.opacity(0.75), location: 1.0),
                ],
                startPoint: .top,
                endPoint: .bottom
            )

            // Reprise de lecture : la barre dit d'un coup d'œil où on en est.
            if episode.progressValue > 0 {
                VStack(spacing: 0) {
                    Spacer()
                    GeometryReader { geo in
                        ZStack(alignment: .leading) {
                            Rectangle()
                                .fill(Color.white.opacity(0.25))
                            Rectangle()
                                .fill(Color.appAccent)
                                .frame(width: geo.size.width * episode.progressValue)
                        }
                    }
                    .frame(height: 3)
                }
            }

            // Badge saison/épisode, aligné en bas à gauche : le coin haut droit
            // est occupé par la fermeture, où le badge de résolution se faisait
            // recouvrir.
            HStack {
                if let season = episode.parentIndexNumber, let ep = episode.indexNumber {
                    Text("Saison \(season) · Épisode \(ep)")
                        .font(.clashDisplay(.bold, size: 11))
                        .foregroundColor(.white)
                        .padding(.horizontal, 10)
                        .padding(.vertical, 6)
                        .background(.ultraThinMaterial)
                        .background(Color.appAccent.opacity(0.45))
                        .clipShape(Capsule())
                        .overlay(Capsule().stroke(Color.white.opacity(0.25), lineWidth: 1))
                }

                Spacer()

                if episode.userData?.played == true {
                    Label("Vu", systemImage: "checkmark.circle.fill")
                        .font(.clashDisplay(.semibold, size: 11))
                        .foregroundColor(.white)
                        .padding(.horizontal, 10)
                        .padding(.vertical, 6)
                        .background(.ultraThinMaterial)
                        .background(Color.cinemaBlack.opacity(0.55))
                        .clipShape(Capsule())
                        .overlay(Capsule().stroke(Color.white.opacity(0.2), lineWidth: 1))
                }
            }
            .padding(12)
            .padding(.bottom, episode.progressValue > 0 ? 4 : 0)
        }
        .clipShape(
            UnevenRoundedRectangle(
                topLeadingRadius: 20,
                bottomLeadingRadius: 0,
                bottomTrailingRadius: 0,
                topTrailingRadius: 0
            ))
    }

    private var titleBlock: some View {
        VStack(alignment: .leading, spacing: 6) {
            if let seriesName = episode.seriesName {
                Text(seriesName)
                    .font(.clashDisplay(.medium, size: 12))
                    .foregroundColor(.appAccent)
                    .lineLimit(1)
            }

            Text(episode.name)
                .font(.clashDisplay(.bold, size: 24))
                .foregroundColor(.textPrimary)
                .lineLimit(2)
                .fixedSize(horizontal: false, vertical: true)
        }
    }

    /// Durée, diffusion, note, classification : les repères que l'on cherche
    /// en premier sur une fiche, désormais côte à côte plutôt que dispersés.
    private var factsGrid: some View {
        VStack(alignment: .leading, spacing: 8) {
            if let duration = durationText {
                factRow(icon: "clock", label: "Durée", value: duration)
            }

            if let air = episode.formattedPremiereDate {
                factRow(icon: "calendar", label: "Diffusion", value: air)
            }

            if let rating = episode.communityRating {
                factRow(
                    icon: "star.fill",
                    label: "Note",
                    value: String(format: "%.1f / 10", rating),
                    tint: .yellow)
            }

            if let official = episode.officialRating, !official.isEmpty {
                factRow(icon: "shield", label: "Classification", value: official)
            }

            if let resume = resumeText {
                factRow(
                    icon: "arrow.clockwise", label: "Reprise", value: resume, tint: .appAccent)
            }
        }
    }

    private func factRow(
        icon: String,
        label: String,
        value: String,
        tint: Color? = nil
    ) -> some View {
        HStack(spacing: 10) {
            Image(systemName: icon)
                .font(.system(size: 11))
                .foregroundColor(tint ?? .textTertiary)
                .frame(width: 14)

            Text(label)
                .font(.clashDisplay(.regular, size: 12))
                .foregroundColor(.textTertiary)
                .frame(width: 92, alignment: .leading)

            Text(value)
                .font(.clashDisplay(.medium, size: 12))
                .foregroundColor(.textPrimary)
                .lineLimit(1)

            Spacer(minLength: 0)
        }
    }

    private var durationText: String? {
        guard let minutes = episode.runtimeMinutes else { return nil }
        if minutes >= 60 {
            let h = minutes / 60
            let m = minutes % 60
            return m == 0 ? "\(h) h" : "\(h) h \(m) min"
        }
        return "\(minutes) min"
    }

    private var resumeText: String? {
        guard episode.progressValue > 0, episode.userData?.played != true,
            let position = episode.userData?.formattedPosition
        else { return nil }
        return "à \(position) (\(Int(episode.progressValue * 100)) %)"
    }

    private var playButton: some View {
        Button(action: {
            onPlay?(selectedAudioIndex, selectedSubtitleIndex)
            onDismiss?()
        }) {
            HStack(spacing: 9) {
                Image(systemName: "play.fill")
                    .font(.system(size: 15, weight: .bold))
                Text(resumeText == nil ? "Lecture" : "Reprendre")
                    .font(.clashDisplay(.bold, size: 15))
            }
            .foregroundColor(Color(red: 0.11, green: 0.11, blue: 0.12))
            .frame(maxWidth: .infinity)
            .padding(.vertical, 14)
            .background(Color.appAccent)
            .clipShape(RoundedRectangle(cornerRadius: 11))
            .shadow(
                color: Color.appAccent.opacity(isHoveringPlay ? 0.5 : 0.25),
                radius: isHoveringPlay ? 18 : 10,
                y: 3
            )
            .scaleEffect(isHoveringPlay ? 1.015 : 1.0)
        }
        .buttonStyle(.plain)
        .onHover { isHoveringPlay = $0 }
        .animation(.spring(response: 0.3, dampingFraction: 0.7), value: isHoveringPlay)
    }

    // MARK: - Colonne droite : détails

    private var detailsColumn: some View {
        ScrollView(.vertical, showsIndicators: true) {
            VStack(alignment: .leading, spacing: 22) {
                synopsisSection

                if let source = mediaSource {
                    technicalSection(source)

                    if !source.audioStreams.isEmpty {
                        tracksSection(
                            title: "Pistes audio",
                            icon: "speaker.wave.3.fill",
                            rows: source.audioStreams.map { stream in
                                trackRow(
                                    stream: stream,
                                    isSelected: selectedAudioIndex == stream.index,
                                    icon: "speaker.wave.2.fill"
                                ) { selectedAudioIndex = stream.index }
                            }
                        )
                    }

                    subtitleSection(source.subtitleStreams)
                } else if isLoadingMedia {
                    loadingPlaceholder
                } else {
                    unavailableMediaInfo
                }
            }
            .padding(.horizontal, 26)
            .padding(.top, 52)
            .padding(.bottom, 26)
        }
    }

    private var synopsisSection: some View {
        VStack(alignment: .leading, spacing: 9) {
            sectionHeader(icon: "text.alignleft", title: "Synopsis")

            if let overview = episode.overview?.trimmingCharacters(in: .whitespacesAndNewlines),
                !overview.isEmpty
            {
                Text(overview)
                    .font(.clashDisplay(.regular, size: 13))
                    .foregroundColor(.textSecondary)
                    .lineSpacing(5)
                    .fixedSize(horizontal: false, vertical: true)
            } else {
                // Dire que la donnée manque, plutôt que de masquer la section :
                // sinon l'absence de synopsis ressemble à un défaut de l'app.
                Text("Aucun synopsis n'accompagne cet épisode dans la médiathèque.")
                    .font(.clashDisplay(.regular, size: 12))
                    .foregroundColor(.textTertiary)
                    .italic()
            }
        }
    }

    private func technicalSection(_ source: MediaSource) -> some View {
        VStack(alignment: .leading, spacing: 9) {
            sectionHeader(icon: "info.circle.fill", title: "Informations techniques")

            VStack(spacing: 6) {
                if let video = source.videoStreams.first {
                    infoRow(
                        icon: "play.rectangle.fill",
                        title: "Vidéo",
                        value: [
                            video.resolutionLabel,
                            video.codec?.uppercased(),
                            video.formattedBitrate,
                        ].compactMap { $0 }.joined(separator: " · ")
                    )
                }

                if let container = source.container {
                    infoRow(
                        icon: "doc.fill",
                        title: "Format",
                        value: container.uppercased()
                            + (source.formattedSize.map { " · \($0)" } ?? "")
                    )
                }
            }
        }
    }

    private func subtitleSection(_ tracks: [MediaStream]) -> some View {
        VStack(alignment: .leading, spacing: 9) {
            sectionHeader(icon: "captions.bubble.fill", title: "Sous-titres")

            VStack(spacing: 5) {
                trackRow(
                    title: "Désactivés",
                    subtitle: nil,
                    isSelected: selectedSubtitleIndex == -1,
                    icon: "xmark.circle"
                ) { selectedSubtitleIndex = -1 }

                ForEach(tracks) { track in
                    trackRow(
                        stream: track,
                        isSelected: selectedSubtitleIndex == track.index,
                        icon: "text.bubble.fill"
                    ) { selectedSubtitleIndex = track.index }
                }
            }
        }
    }

    private func tracksSection(
        title: String,
        icon: String,
        rows: [some View]
    ) -> some View {
        VStack(alignment: .leading, spacing: 9) {
            sectionHeader(icon: icon, title: title)

            VStack(spacing: 5) {
                ForEach(Array(rows.enumerated()), id: \.offset) { _, row in
                    row
                }
            }
        }
    }

    private func sectionHeader(icon: String, title: String) -> some View {
        HStack(spacing: 6) {
            Image(systemName: icon)
                .font(.system(size: 11))
                .foregroundColor(.appAccent)
            Text(title)
                .font(.clashDisplay(.semibold, size: 13))
                .foregroundColor(.textPrimary)
        }
    }

    private func infoRow(icon: String, title: String, value: String) -> some View {
        HStack(spacing: 10) {
            Image(systemName: icon)
                .font(.system(size: 12))
                .foregroundColor(.appAccent)
                .frame(width: 16)

            Text(title)
                .font(.clashDisplay(.regular, size: 11))
                .foregroundColor(.textTertiary)
                .frame(width: 60, alignment: .leading)

            Text(value)
                .font(.clashDisplay(.medium, size: 12))
                .foregroundColor(.textPrimary)
                .lineLimit(1)

            Spacer(minLength: 0)
        }
        .padding(.horizontal, 11)
        .padding(.vertical, 9)
        .background(Color.white.opacity(0.03))
        .clipShape(RoundedRectangle(cornerRadius: 8))
        .overlay(
            RoundedRectangle(cornerRadius: 8)
                .stroke(Color.white.opacity(0.06), lineWidth: 1)
        )
    }

    // MARK: - Lignes de piste

    private func trackRow(
        stream: MediaStream,
        isSelected: Bool,
        icon: String,
        action: @escaping () -> Void
    ) -> some View {
        let title = stream.displayTitle ?? stream.title ?? stream.language ?? "Piste \(stream.index)"
        let subtitle: String? = {
            if stream.isAudio {
                return [stream.codec?.uppercased(), stream.channelLabel]
                    .compactMap { $0 }.joined(separator: " · ")
            }
            if stream.isSubtitle {
                return [
                    stream.codec?.uppercased(),
                    stream.isForced == true ? "Forcé" : nil,
                ].compactMap { $0 }.joined(separator: " · ")
            }
            return nil
        }()

        return trackRow(
            title: title,
            subtitle: subtitle,
            isSelected: isSelected,
            icon: icon,
            action: action
        )
    }

    private func trackRow(
        title: String,
        subtitle: String?,
        isSelected: Bool,
        icon: String,
        action: @escaping () -> Void
    ) -> some View {
        Button(action: {
            withAnimation(.spring(response: 0.25, dampingFraction: 0.75)) { action() }
        }) {
            HStack(spacing: 10) {
                Image(systemName: icon)
                    .font(.system(size: 11, weight: .medium))
                    .foregroundColor(isSelected ? .appAccent : .textTertiary)
                    .frame(width: 18)

                VStack(alignment: .leading, spacing: 1) {
                    Text(title)
                        .font(.clashDisplay(.medium, size: 12))
                        .foregroundColor(isSelected ? .textPrimary : .textSecondary)
                        .lineLimit(1)

                    if let sub = subtitle, !sub.isEmpty {
                        Text(sub)
                            .font(.clashDisplay(.regular, size: 10))
                            .foregroundColor(.textTertiary)
                            .lineLimit(1)
                    }
                }

                Spacer(minLength: 0)

                if isSelected {
                    Image(systemName: "checkmark.circle.fill")
                        .font(.system(size: 15))
                        .foregroundColor(.appAccent)
                        .transition(.scale.combined(with: .opacity))
                }
            }
            .padding(.horizontal, 11)
            .padding(.vertical, 9)
            .background(
                RoundedRectangle(cornerRadius: 8)
                    .fill(isSelected ? Color.appAccent.opacity(0.12) : Color.white.opacity(0.03))
            )
            .overlay(
                RoundedRectangle(cornerRadius: 8)
                    .stroke(
                        isSelected ? Color.appAccent.opacity(0.4) : Color.white.opacity(0.06),
                        lineWidth: isSelected ? 1.5 : 1
                    )
            )
        }
        .buttonStyle(.plain)
    }

    // MARK: - États de chargement

    private var loadingPlaceholder: some View {
        VStack(spacing: 12) {
            ProgressView()
                .tint(.appAccent)
            Text("Chargement des pistes…")
                .font(.clashDisplay(.medium, size: 12))
                .foregroundColor(.textSecondary)
        }
        .frame(maxWidth: .infinity)
        .padding(.vertical, 28)
    }

    /// Le chargement a échoué : sans ce cas, la colonne restait vide sans
    /// explication et le bouton Lecture semblait inoffensif.
    private var unavailableMediaInfo: some View {
        HStack(spacing: 9) {
            Image(systemName: "exclamationmark.triangle.fill")
                .font(.system(size: 12))
                .foregroundColor(.orange)
            Text("Impossible de charger les pistes de cet épisode.")
                .font(.clashDisplay(.regular, size: 12))
                .foregroundColor(.textSecondary)
        }
        .padding(11)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(Color.orange.opacity(0.08))
        .clipShape(RoundedRectangle(cornerRadius: 8))
    }

    // MARK: - Fermeture

    private var closeButton: some View {
        Button(action: { onDismiss?() }) {
            Image(systemName: "xmark")
                .font(.system(size: 12, weight: .semibold))
                .foregroundColor(.white)
                .frame(width: 30, height: 30)
                .background(.ultraThinMaterial)
                .background(Color.cinemaBlack.opacity(0.55))
                .clipShape(Circle())
                .overlay(Circle().stroke(Color.white.opacity(0.22), lineWidth: 1))
                .shadow(color: .black.opacity(0.4), radius: 8)
                .scaleEffect(isHoveringClose ? 1.08 : 1.0)
        }
        .buttonStyle(.plain)
        .onHover { isHoveringClose = $0 }
        .animation(.spring(response: 0.3, dampingFraction: 0.7), value: isHoveringClose)
        .accessibilityLabel("Fermer la fiche")
    }

    // MARK: - Data Loading

    private func loadMediaInfo() async {
        do {
            let info = try await JellyfinAPI.shared.getPlaybackInfo(itemId: episode.id)
            await MainActor.run {
                mediaSource = info.mediaSources.first

                if let defaultAudio = mediaSource?.audioStreams.first(where: {
                    $0.isDefault == true
                }) {
                    selectedAudioIndex = defaultAudio.index
                } else if let first = mediaSource?.audioStreams.first {
                    selectedAudioIndex = first.index
                }

                if let defaultSub = mediaSource?.subtitleStreams.first(where: {
                    $0.isDefault == true
                }) {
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
