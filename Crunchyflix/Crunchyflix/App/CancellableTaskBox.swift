//
//  CancellableTaskBox.swift
//  Crunchyflix
//
//  Petite boîte non isolée pour une tâche annulable (ARC-03).
//
//  Un `deinit` est toujours `nonisolated` : il ne peut pas lire une propriété
//  d'un type `@MainActor`. Passer la tâche par cette boîte évite le
//  `nonisolated(unsafe)` sur la propriété elle-même, qui n'avait aucun effet.
//

import Foundation

final class CancellableTaskBox: @unchecked Sendable {

    private let lock = NSLock()
    private var stored: Task<Void, Never>?

    var task: Task<Void, Never>? {
        get {
            lock.lock()
            defer { lock.unlock() }
            return stored
        }
        set {
            lock.lock()
            let previous = stored
            stored = newValue
            lock.unlock()
            previous?.cancel()
        }
    }

    func cancel() {
        task = nil
    }
}
