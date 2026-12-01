//
//  NetworkMonitor.swift
//  Crunchyflix
//
//  Monitors network connectivity using NWPathMonitor
//  Provides real-time updates on connection status and type
//

import Foundation
import Network

/// Monitors network connectivity status
/// Uses NWPathMonitor for real-time network detection
@MainActor
@Observable
final class NetworkMonitor {

    static let shared = NetworkMonitor()

    // MARK: - Published State

    /// Whether the device has network connectivity
    var isConnected: Bool = true

    /// Whether the connection is expensive (cellular/hotspot)
    var isExpensive: Bool = false

    /// Whether the connection is constrained (Low Data Mode)
    var isConstrained: Bool = false

    /// Current connection type description
    var connectionType: ConnectionType = .unknown

    /// Whether offline mode is manually enabled by user
    var offlineModeEnabled: Bool = false

    /// Effective connectivity (considers both network state and user preference)
    var isEffectivelyOnline: Bool {
        isConnected && !offlineModeEnabled
    }

    // MARK: - Connection Types

    enum ConnectionType: String, Sendable {
        case wifi = "WiFi"
        case cellular = "Cellulaire"
        case wiredEthernet = "Ethernet"
        case unknown = "Inconnu"

        var icon: String {
            switch self {
            case .wifi: return "wifi"
            case .cellular: return "antenna.radiowaves.left.and.right"
            case .wiredEthernet: return "cable.connector"
            case .unknown: return "questionmark.circle"
            }
        }
    }

    // MARK: - Private Properties

    private let monitor = NWPathMonitor()
    private let queue = DispatchQueue(label: "NetworkMonitor", qos: .utility)

    // MARK: - Initialization

    private init() {
        startMonitoring()
    }

    deinit {
        // Cancel monitor directly - NWPathMonitor.cancel() is thread-safe
        monitor.cancel()
    }

    // MARK: - Monitoring

    private func startMonitoring() {
        monitor.pathUpdateHandler = { [weak self] path in
            Task { @MainActor [weak self] in
                self?.updateConnectionStatus(path)
            }
        }
        monitor.start(queue: queue)
        Logger.info("Network monitoring started")
    }

    private nonisolated func stopMonitoring() {
        monitor.cancel()
    }

    private func updateConnectionStatus(_ path: NWPath) {
        let previouslyConnected = isConnected

        isConnected = path.status == .satisfied
        isExpensive = path.isExpensive
        isConstrained = path.isConstrained
        connectionType = determineConnectionType(path)

        // Log changes
        if previouslyConnected != isConnected {
            if isConnected {
                Logger.success("Network connected: \(connectionType.rawValue)")
            } else {
                Logger.warning("Network disconnected")
            }
        }
    }

    private func determineConnectionType(_ path: NWPath) -> ConnectionType {
        if path.usesInterfaceType(.wifi) {
            return .wifi
        } else if path.usesInterfaceType(.cellular) {
            return .cellular
        } else if path.usesInterfaceType(.wiredEthernet) {
            return .wiredEthernet
        } else {
            return .unknown
        }
    }

    // MARK: - User Actions

    /// Toggle offline mode manually
    func toggleOfflineMode() {
        offlineModeEnabled.toggle()
        Logger.info("Offline mode: \(offlineModeEnabled ? "enabled" : "disabled")")
    }

    /// Set offline mode state
    func setOfflineMode(_ enabled: Bool) {
        offlineModeEnabled = enabled
        Logger.info("Offline mode set to: \(enabled)")
    }
}
