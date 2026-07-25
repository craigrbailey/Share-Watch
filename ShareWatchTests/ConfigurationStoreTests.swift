import XCTest
@testable import ShareWatch

final class ConfigurationStoreTests: XCTestCase {
    func testRoundTripsSharesAndPreferences() throws {
        let suiteName = "ShareWatchTests.\(UUID().uuidString)"
        let defaults = try XCTUnwrap(UserDefaults(suiteName: suiteName))
        defer { defaults.removePersistentDomain(forName: suiteName) }

        let store = ConfigurationStore(defaults: defaults)
        let share = ShareConfiguration(
            displayName: "plex-media",
            smbURL: try ShareURL.sanitized(from: "smb://tower/plex-media")
        )
        let preferences = StoredPreferences(
            checkInterval: 30,
            notificationDelay: 120,
            isGloballyPaused: true,
            onboardingComplete: true,
            localNotificationsEnabled: false,
            webhookConfiguration: WebhookConfiguration(
                isEnabled: true,
                endpoint: "https://example.com/hook",
                payloadTemplate: #"{"event":"{{event}}"}"#
            )
        )

        store.saveShares([share])
        store.savePreferences(preferences)

        XCTAssertEqual(store.loadShares(), [share])
        XCTAssertEqual(store.loadPreferences(), preferences)
    }
}
