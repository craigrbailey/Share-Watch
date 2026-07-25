import Foundation

struct ShareIncident: Equatable, Sendable {
    private(set) var outageStartedAt: Date?
    private(set) var consecutiveFailures = 0
    private(set) var notificationAttempted = false
    private(set) var notificationSent = false

    mutating func recordFailure(at date: Date) {
        if outageStartedAt == nil {
            outageStartedAt = date
        }
        consecutiveFailures += 1
    }

    func shouldAttemptStaleRecovery(force: Bool = false) -> Bool {
        force || consecutiveFailures >= 2
    }

    func shouldNotify(at date: Date, after delay: TimeInterval) -> Bool {
        guard
            !notificationAttempted,
            let outageStartedAt
        else {
            return false
        }

        return date.timeIntervalSince(outageStartedAt) >= delay
    }

    mutating func markNotificationAttempt(sent: Bool) {
        notificationAttempted = true
        notificationSent = sent
    }

    mutating func recordSuccess() -> Bool {
        let shouldSendRecovery = notificationSent
        self = ShareIncident()
        return shouldSendRecovery
    }

    mutating func excludeSuspendedTime(_ duration: TimeInterval) {
        guard duration > 0, let outageStartedAt else { return }
        self.outageStartedAt = outageStartedAt.addingTimeInterval(duration)
    }

    var outageDuration: TimeInterval? {
        guard let outageStartedAt else { return nil }
        return Date().timeIntervalSince(outageStartedAt)
    }
}

