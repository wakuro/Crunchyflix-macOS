//
//  Logger.swift
//  Crunchyflix
//
//  Conditional logging utility for debug and production builds
//

import Foundation

/// Centralized logging utility with conditional compilation
/// Only outputs logs in DEBUG builds to avoid performance impact in production
/// Marked nonisolated so Logger can be called safely from any actor context (Swift 6 ready)
enum Logger: Sendable {

    // MARK: - Log Levels

    /// Debug log - only prints in DEBUG builds
    /// Use for development-time information
    nonisolated static func debug(
        _ message: @autoclosure () -> String, file: String = #fileID, function: String = #function
    ) {
        #if DEBUG
            let filename = file.components(separatedBy: "/").last ?? file
            print("[\(filename)] \(redact(message()))")
        #endif
    }

    /// Info log - general information
    nonisolated static func info(_ message: @autoclosure () -> String, file: String = #fileID) {
        #if DEBUG
            let filename = file.components(separatedBy: "/").last ?? file
            print("ℹ️ [\(filename)] \(redact(message()))")
        #endif
    }

    /// Warning log - potential issues
    nonisolated static func warning(_ message: @autoclosure () -> String, file: String = #fileID) {
        #if DEBUG
            let filename = file.components(separatedBy: "/").last ?? file
            print("⚠️ [\(filename)] \(redact(message()))")
        #endif
    }

    /// Error log - errors that need attention
    /// In production, could be connected to crash reporting service
    nonisolated static func error(_ message: @autoclosure () -> String, file: String = #fileID) {
        #if DEBUG
            let filename = file.components(separatedBy: "/").last ?? file
            print("❌ [\(filename)] \(redact(message()))")
        #endif
        // TODO: In production, send to crash reporting service (e.g., Sentry, Crashlytics)
    }

    /// Success log - successful operations
    nonisolated static func success(_ message: @autoclosure () -> String, file: String = #fileID) {
        #if DEBUG
            let filename = file.components(separatedBy: "/").last ?? file
            print("✅ [\(filename)] \(redact(message()))")
        #endif
    }

    /// Network log - API calls and responses
    nonisolated static func network(_ message: @autoclosure () -> String, file: String = #fileID) {
        #if DEBUG
            let filename = file.components(separatedBy: "/").last ?? file
            print("🌐 [\(filename)] \(redact(message()))")
        #endif
    }

    /// Player log - video player related logs
    nonisolated static func player(_ message: @autoclosure () -> String, file: String = #fileID) {
        #if DEBUG
            let filename = file.components(separatedBy: "/").last ?? file
            print("▶️ [\(filename)] \(redact(message()))")
        #endif
    }

    /// Image log - image loading related logs
    nonisolated static func image(_ message: @autoclosure () -> String, file: String = #fileID) {
        #if DEBUG
            let filename = file.components(separatedBy: "/").last ?? file
            print("🖼️ [\(filename)] \(redact(message()))")
        #endif
    }

    // MARK: - Rédaction

    /// Motifs de secrets à masquer avant impression : jeton en query string,
    /// en-tête d'autorisation Jellyfin, mot de passe dans un corps JSON (SEC-03).
    private static let secretPatterns: [NSRegularExpression] = {
        // Chaque motif expose exactement deux groupes de capture, pour que le
        // gabarit de remplacement "$1***$2" reste valide.
        let sources = [
            #"(?i)(api_key=)[^&\s"']*()"#,
            #"(?i)(X-Emby-Token:\s*)\S*()"#,
            #"(?i)(Token=")[^"]*(")"#,
            #"(?i)("Pw"\s*:\s*")[^"]*(")"#,
            #"(?i)(access_token=)[^&\s"']*()"#,
        ]
        return sources.compactMap { try? NSRegularExpression(pattern: $0) }
    }()

    /// Remplace tout secret reconnaissable par `***`.
    /// Appliqué à chaque message, y compris en DEBUG : une capture d'écran de
    /// console partagée ne doit jamais suffire à voler une session.
    nonisolated static func redact(_ message: String) -> String {
        var output = message
        for regex in secretPatterns {
            let range = NSRange(output.startIndex..., in: output)
            output = regex.stringByReplacingMatches(
                in: output, range: range, withTemplate: "$1***$2")
        }
        return output
    }
}
