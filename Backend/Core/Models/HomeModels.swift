//
//  HomeModels.swift
//  Crunchyflix
//
//  Models for Home Feature and Jellyfin Items
//

import Foundation

// Ces modèles sont des structures immuables de valeurs Sendable : le déclarer
// explicitement supprime la quasi-totalité des avertissements de concurrence,
// puisqu'ils traversent en permanence la frontière entre l'actor JellyfinAPI et
// les vues @MainActor (ARC-03).

// MARK: - User Views Response
public struct UserViewsResponse: Codable, Sendable {
    public let items: [JellyfinItem]
    public let totalRecordCount: Int

    enum CodingKeys: String, CodingKey {
        case items = "Items"
        case totalRecordCount = "TotalRecordCount"
    }
}

// MARK: - Items Response
public struct ItemsResponse: Codable, Sendable {
    public let items: [JellyfinItem]
    public let totalRecordCount: Int

    enum CodingKeys: String, CodingKey {
        case items = "Items"
        case totalRecordCount = "TotalRecordCount"
    }
}

// MARK: - User Data (Progression de lecture)
public struct UserData: Codable, Hashable, Sendable {
    public let playbackPositionTicks: Int?
    public let playedPercentage: Double?
    public let played: Bool?
    public let isFavorite: Bool?
    public let lastPlayedDate: String?
    public let unplayedItemCount: Int?  // Nombre d'épisodes non vus (pour les séries)

    enum CodingKeys: String, CodingKey {
        case playbackPositionTicks = "PlaybackPositionTicks"
        case playedPercentage = "PlayedPercentage"
        case played = "Played"
        case isFavorite = "IsFavorite"
        case lastPlayedDate = "LastPlayedDate"
        case unplayedItemCount = "UnplayedItemCount"
    }

    /// Progression formatée (ex: "45:23" ou "1:23:45")
    var formattedPosition: String? {
        guard let ticks = playbackPositionTicks, ticks > 0 else { return nil }
        let totalSeconds = ticks / 10_000_000
        let hours = totalSeconds / 3600
        let minutes = (totalSeconds % 3600) / 60
        let seconds = totalSeconds % 60

        if hours > 0 {
            return String(format: "%d:%02d:%02d", hours, minutes, seconds)
        } else {
            return String(format: "%d:%02d", minutes, seconds)
        }
    }
}

// MARK: - Jellyfin Item
public struct JellyfinItem: Codable, Identifiable, Hashable, Sendable {
    public let id: String
    public let name: String
    public let type: String
    public let collectionType: String?  // movies, tvshows, music, etc.
    public let runTimeTicks: Int?
    public let imageTags: ImageTags?
    public let backdropImageTags: [String]?
    public let parentIndexNumber: Int?  // Season number
    public let indexNumber: Int?  // Episode number
    public let parentId: String?
    public let productionYear: Int?
    public let overview: String?

    /// Date de diffusion, telle que renvoyée par Jellyfin (ISO 8601).
    ///
    /// Le champ n'était ni décodé ni demandé : la fiche d'un épisode ne pouvait
    /// donc pas afficher son jour de sortie.
    public let premiereDate: String?

    // Données utilisateur (progression, favoris)
    public let userData: UserData?

    // Infos série pour les épisodes
    public let seriesName: String?
    public let seriesId: String?
    public let seasonId: String?  // Direct season ID (for Continue Watching items)

    // Champs DÉTAILS (Peuvent être nil si non demandés)
    public let genres: [String]?
    public let people: [Person]?
    public let officialRating: String?
    public let communityRating: Double?
    public let criticRating: Double?
    public let tagline: String?

    // Status Series (ex: "Continuing", "Ended")
    public let status: String?
    public let endDate: String?

    // Trailers (YouTube links)
    public let remoteTrailers: [RemoteTrailer]?

    // Images parentes (pour épisodes)
    public let parentBackdropImageTags: [String]?  // Pluriel -> Array
    public let seriesPrimaryImageTag: String?  // Singulier -> String
    public let parentThumbImageTag: String?  // Singulier -> String
    public let parentThumbItemId: String?

    var formattedDuration: String? {
        guard let ticks = runTimeTicks else { return nil }
        let seconds = ticks / 10_000_000
        let minutes = (seconds % 3600) / 60
        let hours = seconds / 3600

        if hours > 0 {
            return "\(hours)h \(minutes)m"
        } else {
            return "\(minutes)m"
        }
    }

    enum CodingKeys: String, CodingKey {
        case id = "Id"
        case name = "Name"
        case type = "Type"
        case collectionType = "CollectionType"
        case runTimeTicks = "RunTimeTicks"
        case imageTags = "ImageTags"
        case backdropImageTags = "BackdropImageTags"
        case parentIndexNumber = "ParentIndexNumber"
        case indexNumber = "IndexNumber"
        case parentId = "ParentId"
        case productionYear = "ProductionYear"
        case overview = "Overview"
        case premiereDate = "PremiereDate"
        case userData = "UserData"
        case seriesName = "SeriesName"
        case seriesId = "SeriesId"
        case seasonId = "SeasonId"
        // Coding keys Details
        case genres = "Genres"
        case people = "People"
        case officialRating = "OfficialRating"
        case communityRating = "CommunityRating"
        case criticRating = "CriticRating"
        case tagline = "Tagline"
        case parentBackdropImageTags = "ParentBackdropImageTags"
        case seriesPrimaryImageTag = "SeriesPrimaryImageTag"
        case parentThumbImageTag = "ParentThumbImageTag"
        case parentThumbItemId = "ParentThumbItemId"
        case parentLogoImageTag = "ParentLogoImageTag"
        case parentLogoItemId = "ParentLogoItemId"
        case status = "Status"
        case endDate = "EndDate"
        case remoteTrailers = "RemoteTrailers"
    }

    // Properties
    public let parentLogoImageTag: String?  // Singulier -> String
    public let parentLogoItemId: String?
}

// MARK: - Remote Trailer (YouTube links)
public struct RemoteTrailer: Codable, Identifiable, Hashable, Sendable {
    public let name: String?
    public let url: String

    public var id: String { url }

    /// Extract YouTube video ID from URL
    public var youtubeId: String? {
        // Handle various YouTube URL formats
        // https://www.youtube.com/watch?v=VIDEO_ID
        // https://youtu.be/VIDEO_ID
        // https://www.youtube.com/embed/VIDEO_ID

        if url.contains("youtu.be/") {
            return url.components(separatedBy: "youtu.be/").last?.components(separatedBy: "?").first
        }

        if url.contains("youtube.com/watch") {
            let components = URLComponents(string: url)
            return components?.queryItems?.first(where: { $0.name == "v" })?.value
        }

        if url.contains("youtube.com/embed/") {
            return url.components(separatedBy: "/embed/").last?.components(separatedBy: "?").first
        }

        return nil
    }

    /// Check if this is a YouTube trailer
    var isYouTube: Bool {
        url.contains("youtube.com") || url.contains("youtu.be")
    }

    enum CodingKeys: String, CodingKey {
        case name = "Name"
        case url = "Url"
    }
}

// MARK: - Image Tags
public struct ImageTags: Codable, Hashable, Sendable {
    public let primary: String?
    public let logo: String?
    public let thumb: String?

    enum CodingKeys: String, CodingKey {
        case primary = "Primary"
        case logo = "Logo"
        case thumb = "Thumb"
    }
}

// MARK: - Item Type Helpers
extension JellyfinItem {
    var isFolder: Bool {
        return type == "CollectionFolder" || type == "UserView" || type == "Series"
            || type == "Season"
    }

    var isVideo: Bool {
        return type == "Movie" || type == "Episode"
    }

    var isEpisode: Bool {
        return type == "Episode"
    }

    /// Indique si l'item est en cours de lecture (commencé mais pas terminé)
    var isInProgress: Bool {
        guard let percentage = userData?.playedPercentage else { return false }
        return percentage > 5 && percentage < 90
    }

    /// Progression en pourcentage (0.0 à 1.0)
    var progressValue: Double {
        guard let percentage = userData?.playedPercentage else { return 0 }
        return percentage / 100.0
    }

    /// Formatage épisode (ex: "S1:E5")
    var formattedEpisode: String? {
        guard let season = parentIndexNumber, let episode = indexNumber else { return nil }
        return "S\(season):E\(episode)"
    }

    /// Date de diffusion.
    ///
    /// Jellyfin renvoie un ISO 8601 à sept décimales de seconde
    /// (`2026-03-12T00:00:00.0000000Z`), que `ISO8601DateFormatter` refuse même
    /// avec `.withFractionalSeconds`. Seul le jour nous intéresse : on lit
    /// directement le `yyyy-MM-dd` de tête.
    var premiereDateValue: Date? {
        guard let raw = premiereDate, raw.count >= 10 else { return nil }
        let formatter = DateFormatter()
        formatter.calendar = Calendar(identifier: .gregorian)
        formatter.locale = Locale(identifier: "en_US_POSIX")
        formatter.timeZone = TimeZone(secondsFromGMT: 0)
        formatter.dateFormat = "yyyy-MM-dd"
        return formatter.date(from: String(raw.prefix(10)))
    }

    /// Date de diffusion lisible (ex : « 12 mars 2026 »).
    var formattedPremiereDate: String? {
        guard let date = premiereDateValue else { return nil }
        let formatter = DateFormatter()
        formatter.locale = Locale(identifier: "fr_FR")
        formatter.timeZone = TimeZone(secondsFromGMT: 0)
        formatter.dateFormat = "d MMMM yyyy"
        return formatter.string(from: date)
    }

    /// Durée exacte en minutes, pour les fiches qui affichent « 24 min ».
    var runtimeMinutes: Int? {
        guard let ticks = runTimeTicks, ticks > 0 else { return nil }
        return max(1, Int((Double(ticks) / 10_000_000 / 60).rounded()))
    }

    // MARK: - Image Helpers

    /// Retourne l'ID à utiliser pour obtenir un backdrop haute qualité
    /// Pour les épisodes: utilise seriesId car les épisodes n'ont souvent pas de backdrop propre
    var bestBackdropItemId: String {
        // Pour les épisodes, utiliser le backdrop de la série
        if isEpisode, let sid = seriesId {
            return sid
        }
        return id
    }

    var hasBackdrop: Bool {
        if let tags = backdropImageTags, !tags.isEmpty {
            return true
        }
        if let parentTags = parentBackdropImageTags, !parentTags.isEmpty {
            return true
        }
        return false
    }

    /// Retourne l'ID à utiliser pour le logo
    /// Priorité: Logo propre > Logo parent > ID propre
    var bestLogoItemId: String {
        if imageTags?.logo != nil { return id }
        if parentLogoImageTag != nil {
            if let pid = parentLogoItemId { return pid }
            if let sid = seriesId { return sid }
            if let pid = parentId { return pid }
        }
        return id
    }
    /// Retourne le tag pour le logo
    var bestLogoImageTag: String? {
        if let t = imageTags?.logo { return t }
        return parentLogoImageTag
    }

    /// Retourne l'ID de la série pour l'affichage 'Poster'
    /// Utiliser ceci quand on veut afficher l'item dans une grille de posters (Série)
    /// même si c'est techniquement un épisode.
    var seriesPosterItemId: String {
        if isEpisode, let sid = seriesId {
            return sid
        }
        return id
    }

    /// Retourne l'ID à utiliser pour obtenir une affiche/primary
    /// Pour les épisodes: utilise seriesId si l'épisode n'a pas d'image propre
    var bestPrimaryItemId: String {
        // Si l'item a sa propre image Primary
        if imageTags?.primary != nil {
            return id
        }
        // Sinon, pour les épisodes, utiliser l'image de la série
        if isEpisode, let sid = seriesId {
            return sid
        }
        return id
    }

    /// Retourne l'ID à utiliser pour obtenir une miniature (thumb)
    /// Pour les épisodes: souvent parentThumbItemId pointe vers la bonne miniature
    var bestThumbItemId: String {
        if let thumbId = parentThumbItemId {
            return thumbId
        }
        if isEpisode, let sid = seriesId {
            return sid
        }
        return id
    }
}

// MARK: - People (Acteurs/Réalisateurs)
public struct Person: Codable, Identifiable, Hashable, Sendable {
    public let id: String
    public let name: String
    public let role: String?
    public let type: String?
    public let primaryImageTag: String?

    enum CodingKeys: String, CodingKey {
        case id = "Id"
        case name = "Name"
        case role = "Role"
        case type = "Type"
        case primaryImageTag = "PrimaryImageTag"
    }

    // Helper pour image
    var imageTag: String? { primaryImageTag }
}

// MARK: - Season
public struct Season: Codable, Identifiable, Hashable, Sendable {
    public let id: String
    public let name: String
    public let indexNumber: Int?
    public let imageTags: ImageTags?

    enum CodingKeys: String, CodingKey {
        case id = "Id"
        case name = "Name"
        case indexNumber = "IndexNumber"
        case imageTags = "ImageTags"
    }
}

// MARK: - Episode
// utilise JellyfinItem mais on peut avoir des champs spécifiques si besoin
// Pour l'instant JellyfinItem suffit car il a déjà parentIndexNumber, indexNumber etc.

// MARK: - Media Stream (Video/Audio/Subtitle tracks)
public struct MediaStream: Codable, Identifiable, Hashable, Sendable {
    public let index: Int
    public let type: String              // "Video", "Audio", "Subtitle"
    public let codec: String?
    public let language: String?
    public let displayTitle: String?
    public let title: String?
    public let isDefault: Bool?
    public let isForced: Bool?
    public let isExternal: Bool?

    // Video-specific
    public let width: Int?
    public let height: Int?
    public let bitRate: Int?
    public let averageFrameRate: Double?
    public let videoRange: String?       // "SDR", "HDR", "HDR10", "Dolby Vision"
    public let videoRangeType: String?

    // Audio-specific
    public let channels: Int?
    public let channelLayout: String?
    public let sampleRate: Int?

    public var id: Int { index }

    enum CodingKeys: String, CodingKey {
        case index = "Index"
        case type = "Type"
        case codec = "Codec"
        case language = "Language"
        case displayTitle = "DisplayTitle"
        case title = "Title"
        case isDefault = "IsDefault"
        case isForced = "IsForced"
        case isExternal = "IsExternal"
        case width = "Width"
        case height = "Height"
        case bitRate = "BitRate"
        case averageFrameRate = "AverageFrameRate"
        case videoRange = "VideoRange"
        case videoRangeType = "VideoRangeType"
        case channels = "Channels"
        case channelLayout = "ChannelLayout"
        case sampleRate = "SampleRate"
    }

    public var isVideo: Bool { type == "Video" }
    public var isAudio: Bool { type == "Audio" }
    public var isSubtitle: Bool { type == "Subtitle" }

    /// Définition lisible (« 1080p », « 4K »…).
    ///
    /// La classe se déduit d'abord de la **largeur**. L'ancienne version ne
    /// regardait que la hauteur, or la hauteur dépend du format de l'image :
    /// un film 1920×804 (2.40:1) mesure 804 px de haut et tombait dans la
    /// tranche `720..<1080`, donc étiqueté « 720p » alors qu'il est en 1080p.
    /// Comme le cinémascope et les anime en 2.35:1 sont majoritaires, presque
    /// toutes les fiches finissaient par afficher « 720p ».
    ///
    /// La largeur, elle, ne bouge pas : 1280 en 720p, 1920 en 1080p, 3840 en 4K.
    /// La hauteur reste consultée en repli, pour les rares flux sans largeur et
    /// pour le contenu vertical.
    public var resolutionLabel: String? {
        let w = width ?? 0
        let h = height ?? 0
        guard w > 0 || h > 0 else { return nil }

        if w >= 7000 || h >= 4000 { return "8K" }
        if w >= 3400 || h >= 1900 { return "4K" }
        if w >= 2500 || h >= 1400 { return "1440p" }
        if w >= 1800 || h >= 1000 { return "1080p" }
        if w >= 1200 || h >= 700 { return "720p" }
        if w >= 900 || h >= 550 { return "576p" }
        if w >= 600 || h >= 380 { return "480p" }
        return "SD"
    }

    /// Human-readable audio channel layout (e.g. "Stéréo", "5.1", "7.1")
    public var channelLabel: String? {
        guard let ch = channels else { return nil }
        switch ch {
        case 1: return "Mono"
        case 2: return "Stéréo"
        case 6: return "5.1"
        case 8: return "7.1"
        default: return "\(ch) ch"
        }
    }

    /// Formatted bitrate (e.g. "15.2 Mbps")
    public var formattedBitrate: String? {
        guard let br = bitRate else { return nil }
        let mbps = Double(br) / 1_000_000
        if mbps >= 1 {
            return String(format: "%.1f Mbps", mbps)
        } else {
            return "\(br / 1000) Kbps"
        }
    }
}

// MARK: - Media Source (Playback)
public struct MediaSource: Codable, Identifiable, Sendable {
    public let id: String
    public let name: String?
    public let container: String?
    public let size: Int64?
    public let bitrate: Int?
    public let path: String?
    public let supportsDirectStream: Bool
    public let supportsTranscoding: Bool
    public let mediaStreams: [MediaStream]?

    enum CodingKeys: String, CodingKey {
        case id = "Id"
        case name = "Name"
        case container = "Container"
        case size = "Size"
        case bitrate = "Bitrate"
        case path = "Path"
        case supportsDirectStream = "SupportsDirectStream"
        case supportsTranscoding = "SupportsTranscoding"
        case mediaStreams = "MediaStreams"
    }

    /// Video streams
    var videoStreams: [MediaStream] { mediaStreams?.filter { $0.isVideo } ?? [] }
    /// Audio streams
    var audioStreams: [MediaStream] { mediaStreams?.filter { $0.isAudio } ?? [] }
    /// Subtitle streams
    var subtitleStreams: [MediaStream] { mediaStreams?.filter { $0.isSubtitle } ?? [] }

    /// Formatted file size (e.g. "4.2 Go")
    var formattedSize: String? {
        guard let s = size else { return nil }
        let gb = Double(s) / 1_073_741_824
        if gb >= 1 {
            return String(format: "%.1f Go", gb)
        } else {
            let mb = Double(s) / 1_048_576
            return String(format: "%.0f Mo", mb)
        }
    }
}

public struct PlaybackInfoResponse: Codable, Sendable {
    public let mediaSources: [MediaSource]

    enum CodingKeys: String, CodingKey {
        case mediaSources = "MediaSources"
    }
}

// MARK: - Library Section
public struct LibrarySection: Identifiable, Sendable {
    public let id: String
    public let title: String
    public let items: [JellyfinItem]
}

// MARK: - Media Stream Selector (Auto-Quality Selection)

public struct MediaStreamSelector {

    static func getBestAudioStreamIndex(from source: MediaSource?, preferredLanguage: String?) -> Int? {
        guard let source = source else { return nil }

        let audioStreams = source.audioStreams
        if audioStreams.isEmpty { return nil }

        guard let preferredLanguage = preferredLanguage, !preferredLanguage.isEmpty else {
            return audioStreams.first(where: { $0.isDefault == true })?.index ?? audioStreams.first?.index
        }

        let matchingStreams = audioStreams.filter { stream in
            guard let lang = stream.language else { return false }
            return lang.lowercased() == preferredLanguage.lowercased()
        }

        if matchingStreams.isEmpty {
            return audioStreams.first(where: { $0.isDefault == true })?.index ?? audioStreams.first?.index
        }

        let sortedStreams = matchingStreams.sorted { s1, s2 in
            let ch1 = s1.channels ?? 0
            let ch2 = s2.channels ?? 0
            if ch1 != ch2 { return ch1 > ch2 }

            let br1 = s1.bitRate ?? 0
            let br2 = s2.bitRate ?? 0
            if br1 != br2 { return br1 > br2 }

            return (s1.isDefault == true) && (s2.isDefault != true)
        }

        return sortedStreams.first?.index
    }

    static func getBestSubtitleStreamIndex(from source: MediaSource?, preferredLanguage: String?) -> Int? {
        guard let source = source else { return nil }
        let subStreams = source.subtitleStreams

        if preferredLanguage == "none" || preferredLanguage == "-1" {
            return -1
        }

        guard let preferredLanguage = preferredLanguage, !preferredLanguage.isEmpty else {
            return subStreams.first(where: { $0.isDefault == true })?.index ?? -1
        }

        let matchingStreams = subStreams.filter { stream in
            guard let lang = stream.language else { return false }
            return lang.lowercased() == preferredLanguage.lowercased()
        }

        if matchingStreams.isEmpty {
            return subStreams.first(where: { $0.isDefault == true })?.index ?? -1
        }

        let sortedStreams = matchingStreams.sorted { s1, s2 in
            if s1.isDefault == true && s2.isDefault != true { return true }
            if s2.isDefault == true && s1.isDefault != true { return false }
            if s1.isForced == true && s2.isForced != true { return true }
            if s2.isForced == true && s1.isForced != true { return false }
            return false
        }

        return sortedStreams.first?.index
    }
}

// MARK: - Playback Preferences Manager

public final class PlaybackPreferences: @unchecked Sendable {
    public static let shared = PlaybackPreferences()

    private let defaults = Foundation.UserDefaults.standard

    private init() {}

    /// Langue audio préférée
    public var audioLanguage: String? {
        get { defaults.string(forKey: "crunchyflix.preferredAudioLanguage") }
        set { defaults.set(newValue, forKey: "crunchyflix.preferredAudioLanguage") }
    }

    /// Langue des sous-titres
    public var subtitleLanguage: String? {
        get { defaults.string(forKey: "crunchyflix.preferredSubtitleLanguage") }
        set { defaults.set(newValue, forKey: "crunchyflix.preferredSubtitleLanguage") }
    }
}
