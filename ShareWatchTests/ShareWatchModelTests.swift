import Foundation
import XCTest
@testable import ShareWatch

@MainActor
final class ShareWatchModelTests: XCTestCase {
    func testMissingShareImmediatelyAttemptsMount() async throws {
        let context = try TestContext()
        await context.volumeProvider.setVolumes([])
        await context.mountService.setResult(.failure("Server unavailable"))

        await context.model.checkShareNow(id: context.share.id)

        let mountCalls = await context.mountService.callCount
        XCTAssertEqual(mountCalls, 1)
        XCTAssertEqual(context.model.runtimeState(for: context.share.id).phase, .reconnecting)
    }

    func testStaleShareWaitsForSecondFailureAndNeverForcesUnmount() async throws {
        let context = try TestContext()
        let mounted = MountedSMBVolume(
            name: "plex-media",
            mountURL: URL(fileURLWithPath: "/Volumes/plex-media"),
            remountURL: context.share.smbURL
        )
        await context.volumeProvider.setVolumes([mounted])
        await context.probeService.setResult(false)
        await context.unmountService.setResult(.busy("Volume is busy"))

        await context.model.checkShareNow(id: context.share.id)
        var unmountCalls = await context.unmountService.callCount
        XCTAssertEqual(unmountCalls, 0)

        await context.model.checkShareNow(id: context.share.id)
        unmountCalls = await context.unmountService.callCount
        let mountCalls = await context.mountService.callCount
        XCTAssertEqual(unmountCalls, 1)
        XCTAssertEqual(mountCalls, 0)
        XCTAssertEqual(
            context.model.runtimeState(for: context.share.id).lastError,
            "Volume is busy"
        )
    }

    func testHealthyShareProducesHealthyAggregateStatus() async throws {
        let context = try TestContext()
        let mounted = MountedSMBVolume(
            name: "plex-media",
            mountURL: URL(fileURLWithPath: "/Volumes/plex-media"),
            remountURL: context.share.smbURL
        )
        await context.volumeProvider.setVolumes([mounted])
        await context.probeService.setResult(true)

        await context.model.checkShareNow(id: context.share.id)

        XCTAssertEqual(context.model.aggregateStatus, .healthy)
        XCTAssertEqual(context.model.runtimeState(for: context.share.id).phase, .connected)
    }

    func testAuthenticationFailureBlocksUnattendedMountRetries() async throws {
        let context = try TestContext()
        await context.volumeProvider.setVolumes([])
        await context.mountService.setResult(
            .authenticationRequired("Authenticate with Finder, then retry.")
        )

        await context.model.checkShareNow(id: context.share.id)
        await context.model.checkShareNow(id: context.share.id)

        let mountCalls = await context.mountService.callCount
        XCTAssertEqual(mountCalls, 1)
        XCTAssertEqual(
            context.model.runtimeState(for: context.share.id).phase,
            .authenticationRequired
        )
    }

    func testPausedShareDoesNotRunChecks() async throws {
        let context = try TestContext()
        context.model.setShareEnabled(id: context.share.id, enabled: false)

        await context.model.checkShareNow(id: context.share.id)

        let mountCalls = await context.mountService.callCount
        XCTAssertEqual(mountCalls, 0)
        XCTAssertEqual(context.model.runtimeState(for: context.share.id).phase, .paused)
    }

    func testDuplicateShareIsRejectedIgnoringUsernameAndCase() throws {
        let context = try TestContext()

        XCTAssertThrowsError(
            try context.model.addShare(
                rawURL: "smb://AnotherUser@TOWER/PLEX-MEDIA",
                displayName: "Duplicate"
            )
        ) { error in
            XCTAssertEqual(error as? ShareWatchModelError, .duplicateShare)
        }
    }

    func testWebhookTestActionRendersAndDeliversJSON() async throws {
        let context = try TestContext()

        await context.model.testWebhook(
            endpoint: "https://example.com/hook",
            payloadTemplate: #"{"event":"{{event}}","share":"{{share_name}}"}"#
        )

        let callCount = await context.webhookService.callCount
        let deliveredPayload = await context.webhookService.lastPayload
        let payload = try XCTUnwrap(deliveredPayload)
        let object = try XCTUnwrap(
            JSONSerialization.jsonObject(with: payload) as? [String: String]
        )

        XCTAssertEqual(callCount, 1)
        XCTAssertEqual(object["event"], "test")
        XCTAssertEqual(object["share"], context.share.displayName)
        XCTAssertEqual(context.model.webhookStatusMessage, "Webhook delivered successfully.")
    }
}

@MainActor
private struct TestContext {
    let share: ShareConfiguration
    let model: ShareWatchModel
    let volumeProvider: FakeVolumeProvider
    let probeService: FakeProbeService
    let mountService: FakeMountService
    let unmountService: FakeUnmountService
    let webhookService: FakeWebhookService

    init() throws {
        let suiteName = "ShareWatchModelTests.\(UUID().uuidString)"
        let defaults = try XCTUnwrap(UserDefaults(suiteName: suiteName))
        defaults.removePersistentDomain(forName: suiteName)

        share = ShareConfiguration(
            displayName: "plex-media",
            smbURL: try ShareURL.sanitized(from: "smb://tower/plex-media")
        )
        let store = ConfigurationStore(defaults: defaults)
        store.saveShares([share])

        volumeProvider = FakeVolumeProvider()
        probeService = FakeProbeService()
        mountService = FakeMountService()
        unmountService = FakeUnmountService()
        webhookService = FakeWebhookService()

        model = ShareWatchModel(
            configurationStore: store,
            volumeProvider: volumeProvider,
            probeService: probeService,
            mountService: mountService,
            unmountService: unmountService,
            notificationService: FakeNotificationService(),
            webhookService: webhookService,
            loginItemManager: FakeLoginItemManager()
        )
    }
}

private actor FakeVolumeProvider: MountedVolumeProviding {
    private var volumes: [MountedSMBVolume] = []

    func setVolumes(_ volumes: [MountedSMBVolume]) {
        self.volumes = volumes
    }

    func mountedSMBVolumes() async -> [MountedSMBVolume] {
        volumes
    }
}

private actor FakeProbeService: ShareProbing {
    private var result = true

    func setResult(_ result: Bool) {
        self.result = result
    }

    func probe(_ mountURL: URL) async -> Bool {
        result
    }
}

private actor FakeMountService: ShareMounting {
    private(set) var callCount = 0
    private var result: MountAttemptResult = .failure("Not configured")

    func setResult(_ result: MountAttemptResult) {
        self.result = result
    }

    func mount(_ smbURL: URL) async -> MountAttemptResult {
        callCount += 1
        return result
    }
}

private actor FakeUnmountService: ShareUnmounting {
    private(set) var callCount = 0
    private var result: UnmountAttemptResult = .success

    func setResult(_ result: UnmountAttemptResult) {
        self.result = result
    }

    func unmount(_ mountURL: URL) async -> UnmountAttemptResult {
        callCount += 1
        return result
    }
}

private struct FakeNotificationService: ShareNotificationSending {
    func authorizationStatus() async -> NotificationAuthorization { .authorized }
    func requestAuthorization() async -> Bool { true }

    func sendFailure(
        for share: ShareConfiguration,
        retryInterval: TimeInterval
    ) async -> Bool {
        true
    }

    func sendRecovery(
        for share: ShareConfiguration,
        outageDuration: TimeInterval
    ) async -> Bool {
        true
    }
}

private actor FakeWebhookService: WebhookSending {
    private(set) var callCount = 0
    private(set) var lastPayload: Data?
    private var result: WebhookDeliveryResult = .success

    func setResult(_ result: WebhookDeliveryResult) {
        self.result = result
    }

    func send(endpoint: URL, payload: Data) async -> WebhookDeliveryResult {
        callCount += 1
        lastPayload = payload
        return result
    }
}

private struct FakeLoginItemManager: LoginItemManaging {
    var isEnabled: Bool { false }
    func setEnabled(_ enabled: Bool) -> LoginItemUpdateResult { .success }
}
