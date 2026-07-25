import Foundation
import UserNotifications

enum NotificationAuthorization: Equatable, Sendable {
    case notDetermined
    case denied
    case authorized

    var title: String {
        switch self {
        case .notDetermined: "Not Requested"
        case .denied: "Denied"
        case .authorized: "Enabled"
        }
    }
}

protocol ShareNotificationSending {
    func authorizationStatus() async -> NotificationAuthorization
    func requestAuthorization() async -> Bool
    func sendFailure(for share: ShareConfiguration, retryInterval: TimeInterval) async -> Bool
    func sendRecovery(for share: ShareConfiguration, outageDuration: TimeInterval) async -> Bool
}

final class ShareNotificationService: NSObject, ShareNotificationSending, UNUserNotificationCenterDelegate {
    private let center: UNUserNotificationCenter

    override init() {
        center = .current()
        super.init()
        center.delegate = self
    }

    func authorizationStatus() async -> NotificationAuthorization {
        let settings = await center.notificationSettings()
        switch settings.authorizationStatus {
        case .authorized, .provisional, .ephemeral:
            return .authorized
        case .denied:
            return .denied
        case .notDetermined:
            return .notDetermined
        @unknown default:
            return .denied
        }
    }

    func requestAuthorization() async -> Bool {
        (try? await center.requestAuthorization(options: [.alert, .sound])) == true
    }

    func sendFailure(
        for share: ShareConfiguration,
        retryInterval: TimeInterval
    ) async -> Bool {
        guard await authorizationStatus() == .authorized else { return false }

        let content = UNMutableNotificationContent()
        content.title = "\(share.displayName) disconnected"
        content.body = "ShareWatch will keep retrying every \(Int(retryInterval)) seconds."
        content.sound = .default

        return await add(
            content,
            identifier: "sharewatch.failure.\(share.id.uuidString)"
        )
    }

    func sendRecovery(
        for share: ShareConfiguration,
        outageDuration: TimeInterval
    ) async -> Bool {
        guard await authorizationStatus() == .authorized else { return false }

        let content = UNMutableNotificationContent()
        content.title = "\(share.displayName) reconnected"
        content.body = "The share is available again after \(Self.durationText(outageDuration))."
        content.sound = .default

        return await add(
            content,
            identifier: "sharewatch.recovery.\(share.id.uuidString)"
        )
    }

    private func add(
        _ content: UNNotificationContent,
        identifier: String
    ) async -> Bool {
        do {
            try await center.add(
                UNNotificationRequest(
                    identifier: identifier,
                    content: content,
                    trigger: nil
                )
            )
            return true
        } catch {
            return false
        }
    }

    nonisolated func userNotificationCenter(
        _ center: UNUserNotificationCenter,
        willPresent notification: UNNotification
    ) async -> UNNotificationPresentationOptions {
        [.banner, .sound]
    }

    private static func durationText(_ duration: TimeInterval) -> String {
        let formatter = DateComponentsFormatter()
        formatter.allowedUnits = duration >= 3_600 ? [.hour, .minute] : [.minute, .second]
        formatter.unitsStyle = .abbreviated
        return formatter.string(from: duration) ?? "a short time"
    }
}

