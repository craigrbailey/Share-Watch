import Foundation

enum SharePhase: String, Equatable, Sendable {
    case paused
    case checking
    case connected
    case reconnecting
    case disconnected
    case authenticationRequired

    var title: String {
        switch self {
        case .paused: "Paused"
        case .checking: "Checking"
        case .connected: "Connected"
        case .reconnecting: "Reconnecting"
        case .disconnected: "Disconnected"
        case .authenticationRequired: "Authentication Required"
        }
    }

    var systemImage: String {
        switch self {
        case .paused: "pause.circle"
        case .checking: "arrow.triangle.2.circlepath"
        case .connected: "checkmark.circle.fill"
        case .reconnecting: "arrow.clockwise.circle"
        case .disconnected: "exclamationmark.triangle.fill"
        case .authenticationRequired: "key.fill"
        }
    }
}

struct ShareRuntimeState: Equatable, Sendable {
    var phase: SharePhase = .checking
    var mountedURL: URL?
    var lastCheckedAt: Date?
    var lastConnectedAt: Date?
    var lastError: String?
    var incident = ShareIncident()

    var detail: String {
        if let lastError, phase != .connected {
            return lastError
        }

        if let mountedURL, phase == .connected {
            return mountedURL.path
        }

        return phase.title
    }
}

enum AggregateStatus: Equatable, Sendable {
    case unconfigured
    case paused
    case healthy
    case reconnecting
    case failed

    var systemImage: String {
        switch self {
        case .unconfigured: "externaldrive.badge.questionmark"
        case .paused: "pause.circle"
        case .healthy: "externaldrive.badge.checkmark"
        case .reconnecting: "externaldrive.badge.timemachine"
        case .failed: "externaldrive.badge.exclamationmark"
        }
    }

    var title: String {
        switch self {
        case .unconfigured: "Setup Required"
        case .paused: "Monitoring Paused"
        case .healthy: "All Shares Connected"
        case .reconnecting: "Reconnecting"
        case .failed: "Share Connection Failed"
        }
    }
}

