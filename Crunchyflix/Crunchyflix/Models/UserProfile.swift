//
//  UserProfile.swift
//  Crunchyflix
//
//  Jellyfin user profile model for Netflix-style profile selection
//

import Foundation

// MARK: - User Profile (from Jellyfin Public Users)

struct UserProfile: Codable, Identifiable, Hashable {
    let id: String
    let name: String
    let serverId: String?
    let hasPassword: Bool
    let hasConfiguredPassword: Bool
    let hasConfiguredEasyPassword: Bool
    let primaryImageTag: String?

    /// Whether this profile has a custom profile image
    var hasProfileImage: Bool {
        primaryImageTag != nil
    }

    enum CodingKeys: String, CodingKey {
        case id = "Id"
        case name = "Name"
        case serverId = "ServerId"
        case hasPassword = "HasPassword"
        case hasConfiguredPassword = "HasConfiguredPassword"
        case hasConfiguredEasyPassword = "HasConfiguredEasyPassword"
        case primaryImageTag = "PrimaryImageTag"
    }
}

// MARK: - Profile Colors (for avatars without image)

extension UserProfile {
    /// Generate a consistent color based on user ID
    var avatarColor: String {
        let colors = [
            "#E50914",  // Netflix Red
            "#0071EB",  // Blue
            "#46D369",  // Green
            "#B9090B",  // Dark Red
            "#564D4D",  // Gray
            "#E87C03",  // Orange
            "#6B5B95",  // Purple
            "#88B04B",  // Olive
        ]

        // Hachage stable : `hashValue` change à chaque lancement (BUG-09)
        return colors[id.stableHash % colors.count]
    }

    /// Get initials for avatar fallback
    var initials: String {
        let words = name.split(separator: " ")
        if words.count >= 2 {
            let first = words[0].prefix(1)
            let second = words[1].prefix(1)
            return "\(first)\(second)".uppercased()
        }
        return String(name.prefix(2)).uppercased()
    }
}
