import XCTest
@testable import ShareWatch

final class ShareIncidentTests: XCTestCase {
    func testFailureNotificationWaitsForThresholdAndOccursOnce() {
        let start = Date(timeIntervalSince1970: 1_000)
        var incident = ShareIncident()
        incident.recordFailure(at: start)

        XCTAssertFalse(incident.shouldNotify(at: start.addingTimeInterval(59), after: 60))
        XCTAssertTrue(incident.shouldNotify(at: start.addingTimeInterval(60), after: 60))

        incident.markNotificationAttempt(sent: true)
        XCTAssertFalse(incident.shouldNotify(at: start.addingTimeInterval(120), after: 60))
    }

    func testRecoveryNotificationOnlyFollowsSentFailureNotification() {
        var quietIncident = ShareIncident()
        quietIncident.recordFailure(at: .now)
        XCTAssertFalse(quietIncident.recordSuccess())

        var notifiedIncident = ShareIncident()
        notifiedIncident.recordFailure(at: .now)
        notifiedIncident.markNotificationAttempt(sent: true)
        XCTAssertTrue(notifiedIncident.recordSuccess())
        XCTAssertEqual(notifiedIncident, ShareIncident())
    }

    func testStaleRecoveryRequiresTwoFailuresUnlessForced() {
        var incident = ShareIncident()
        incident.recordFailure(at: .now)
        XCTAssertFalse(incident.shouldAttemptStaleRecovery())
        XCTAssertTrue(incident.shouldAttemptStaleRecovery(force: true))

        incident.recordFailure(at: .now)
        XCTAssertTrue(incident.shouldAttemptStaleRecovery())
    }

    func testSleepDurationDoesNotCountTowardOutage() throws {
        let start = Date(timeIntervalSince1970: 1_000)
        var incident = ShareIncident()
        incident.recordFailure(at: start)
        incident.excludeSuspendedTime(3_600)

        let adjustedStart = try XCTUnwrap(incident.outageStartedAt)
        XCTAssertEqual(adjustedStart, start.addingTimeInterval(3_600))
    }
}

