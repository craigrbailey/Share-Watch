import AppKit
import Foundation
import Observation

@MainActor
@Observable
final class ShareWatchModel {
    private(set) var shares: [ShareConfiguration]
    private(set) var runtimeStates: [UUID: ShareRuntimeState]
    private(set) var availableVolumes: [MountedSMBVolume] = []
    private(set) var notificationAuthorization: NotificationAuthorization = .notDetermined
    private(set) var launchAtLoginEnabled = false
    private(set) var lastErrorMessage: String?
    private(set) var webhookStatusMessage: String?

    var checkInterval: TimeInterval
    var notificationDelay: TimeInterval
    var isGloballyPaused: Bool
    var onboardingComplete: Bool
    var localNotificationsEnabled: Bool
    var webhookConfiguration: WebhookConfiguration

    @ObservationIgnored private let configurationStore: ConfigurationStore
    @ObservationIgnored private let volumeProvider: any MountedVolumeProviding
    @ObservationIgnored private let probeService: any ShareProbing
    @ObservationIgnored private let mountService: any ShareMounting
    @ObservationIgnored private let unmountService: any ShareUnmounting
    @ObservationIgnored private let notificationService: any ShareNotificationSending
    @ObservationIgnored private let webhookService: any WebhookSending
    @ObservationIgnored private let loginItemManager: any LoginItemManaging

    @ObservationIgnored private var timerTask: Task<Void, Never>?
    @ObservationIgnored private var observerTokens: [NSObjectProtocol] = []
    @ObservationIgnored private var checksInFlight: Set<UUID> = []
    @ObservationIgnored private var authenticationBlocked: Set<UUID> = []
    @ObservationIgnored private var sleepStartedAt: Date?
    @ObservationIgnored private var isSleeping = false

    init(
        configurationStore: ConfigurationStore = ConfigurationStore(),
        volumeProvider: any MountedVolumeProviding = SystemMountedVolumeProvider(),
        probeService: any ShareProbing = StatShareProbe(),
        mountService: any ShareMounting = NetFSMountService(),
        unmountService: any ShareUnmounting = GracefulShareUnmounter(),
        notificationService: any ShareNotificationSending = ShareNotificationService(),
        webhookService: any WebhookSending = URLSessionWebhookSender(),
        loginItemManager: any LoginItemManaging = SystemLoginItemManager()
    ) {
        self.configurationStore = configurationStore
        self.volumeProvider = volumeProvider
        self.probeService = probeService
        self.mountService = mountService
        self.unmountService = unmountService
        self.notificationService = notificationService
        self.webhookService = webhookService
        self.loginItemManager = loginItemManager

        let loadedShares = configurationStore.loadShares()
        shares = loadedShares
        let preferences = configurationStore.loadPreferences()
        checkInterval = preferences.checkInterval
        notificationDelay = preferences.notificationDelay
        isGloballyPaused = preferences.isGloballyPaused
        onboardingComplete = preferences.onboardingComplete
        localNotificationsEnabled = preferences.localNotificationsEnabled
        webhookConfiguration = preferences.webhookConfiguration
        runtimeStates = Dictionary(
            uniqueKeysWithValues: loadedShares.map {
                (
                    $0.id,
                    ShareRuntimeState(phase: $0.isEnabled ? .checking : .paused)
                )
            }
        )
    }

    var aggregateStatus: AggregateStatus {
        let enabledShares = shares.filter(\.isEnabled)
        guard !enabledShares.isEmpty else { return .unconfigured }
        guard !isGloballyPaused else { return .paused }

        let phases = enabledShares.compactMap { runtimeStates[$0.id]?.phase }
        if phases.contains(.disconnected) || phases.contains(.authenticationRequired) {
            return .failed
        }
        if phases.contains(.reconnecting) || phases.contains(.checking) {
            return .reconnecting
        }
        if phases.allSatisfy({ $0 == .paused }) {
            return .paused
        }
        return .healthy
    }

    func start() {
        guard timerTask == nil else { return }
        installWorkspaceObservers()

        launchAtLoginEnabled = loginItemManager.isEnabled
        timerTask = Task { [weak self] in
            guard let self else { return }
            await self.refreshSystemState()

            while !Task.isCancelled {
                await self.checkAllNow()
                let interval = max(self.checkInterval, 5)
                try? await Task.sleep(nanoseconds: UInt64(interval * 1_000_000_000))
            }
        }
    }

    func stop() {
        timerTask?.cancel()
        timerTask = nil

        let center = NSWorkspace.shared.notificationCenter
        observerTokens.forEach(center.removeObserver)
        observerTokens.removeAll()
    }

    func runtimeState(for shareID: UUID) -> ShareRuntimeState {
        runtimeStates[shareID] ?? ShareRuntimeState()
    }

    func refreshSystemState() async {
        async let volumes: Void = refreshAvailableVolumes()
        async let authorization: Void = refreshNotificationAuthorization()
        _ = await (volumes, authorization)
        launchAtLoginEnabled = loginItemManager.isEnabled
    }

    func refreshAvailableVolumes() async {
        availableVolumes = await volumeProvider.mountedSMBVolumes()
    }

    func refreshNotificationAuthorization() async {
        notificationAuthorization = await notificationService.authorizationStatus()
    }

    func requestNotificationAuthorization() async {
        _ = await notificationService.requestAuthorization()
        await refreshNotificationAuthorization()
    }

    func setLocalNotificationsEnabled(_ enabled: Bool) {
        localNotificationsEnabled = enabled
        persistPreferences()
    }

    func saveWebhookConfiguration(
        isEnabled: Bool,
        endpoint: String,
        payloadTemplate: String
    ) throws {
        try WebhookTemplate.validateJSON(payloadTemplate)
        let endpoint = endpoint.trimmingCharacters(in: .whitespacesAndNewlines)
        if isEnabled || !endpoint.isEmpty {
            _ = try WebhookTemplate.validatedEndpoint(from: endpoint)
        }

        webhookConfiguration = WebhookConfiguration(
            isEnabled: isEnabled,
            endpoint: endpoint,
            payloadTemplate: payloadTemplate
        )
        webhookStatusMessage = "Webhook settings saved."
        persistPreferences()
    }

    func testWebhook(endpoint: String, payloadTemplate: String) async {
        do {
            let endpointURL = try WebhookTemplate.validatedEndpoint(from: endpoint)
            try WebhookTemplate.validateJSON(payloadTemplate)

            let share: ShareConfiguration
            if let configuredShare = shares.first {
                share = configuredShare
            } else {
                share = ShareConfiguration(
                    displayName: "Test Share",
                    smbURL: try ShareURL.sanitized(from: "smb://example.local/test-share")
                )
            }
            let context = WebhookPayloadContext(
                event: "test",
                status: "test",
                share: share,
                message: "ShareWatch webhook test.",
                outageDuration: 0,
                retryInterval: checkInterval
            )
            let payload = try WebhookTemplate.render(
                template: payloadTemplate,
                context: context
            )
            webhookStatusMessage = "Sending test webhook…"
            let result = await webhookService.send(endpoint: endpointURL, payload: payload)
            webhookStatusMessage = result.message
        } catch {
            webhookStatusMessage = error.localizedDescription
        }
    }

    func setLaunchAtLogin(_ enabled: Bool) {
        switch loginItemManager.setEnabled(enabled) {
        case .success:
            launchAtLoginEnabled = loginItemManager.isEnabled
            lastErrorMessage = nil
        case .failure(let message):
            launchAtLoginEnabled = loginItemManager.isEnabled
            lastErrorMessage = "Launch at Login: \(message)"
        }
    }

    func finishOnboarding() async {
        if localNotificationsEnabled, notificationAuthorization == .notDetermined {
            await requestNotificationAuthorization()
        }
        setLaunchAtLogin(true)
        onboardingComplete = true
        persistPreferences()
    }

    @discardableResult
    func addShare(rawURL: String, displayName: String?) throws -> ShareConfiguration {
        let url = try ShareURL.sanitized(from: rawURL)
        return try addShare(url: url, displayName: displayName)
    }

    @discardableResult
    func addShare(
        url: URL,
        displayName: String? = nil
    ) throws -> ShareConfiguration {
        let sanitizedURL = try ShareURL.sanitized(url)
        let identity = ShareURL.identity(for: sanitizedURL)

        if shares.contains(where: { ShareURL.identity(for: $0.smbURL) == identity }) {
            throw ShareWatchModelError.duplicateShare
        }

        let trimmedName = displayName?
            .trimmingCharacters(in: .whitespacesAndNewlines)
        let share = ShareConfiguration(
            displayName: trimmedName?.isEmpty == false
                ? trimmedName!
                : ShareURL.suggestedName(for: sanitizedURL),
            smbURL: sanitizedURL
        )

        shares.append(share)
        shares.sort {
            $0.displayName.localizedStandardCompare($1.displayName) == .orderedAscending
        }
        runtimeStates[share.id] = ShareRuntimeState()
        persistShares()
        Task { await checkShareNow(id: share.id) }
        return share
    }

    func removeShare(id: UUID) {
        shares.removeAll { $0.id == id }
        runtimeStates[id] = nil
        authenticationBlocked.remove(id)
        persistShares()
    }

    func renameShare(id: UUID, to newName: String) {
        let newName = newName.trimmingCharacters(in: .whitespacesAndNewlines)
        guard
            !newName.isEmpty,
            let index = shares.firstIndex(where: { $0.id == id })
        else {
            return
        }
        shares[index].displayName = newName
        persistShares()
    }

    func setShareEnabled(id: UUID, enabled: Bool) {
        guard let index = shares.firstIndex(where: { $0.id == id }) else { return }
        shares[index].isEnabled = enabled
        if enabled, !isGloballyPaused {
            runtimeStates[id, default: ShareRuntimeState()].phase = .checking
            Task { await checkShareNow(id: id) }
        } else {
            runtimeStates[id, default: ShareRuntimeState()].phase = .paused
        }
        persistShares()
    }

    func setGloballyPaused(_ paused: Bool) {
        isGloballyPaused = paused
        for share in shares where share.isEnabled {
            runtimeStates[share.id, default: ShareRuntimeState()].phase = paused
                ? .paused
                : .checking
        }
        persistPreferences()
        if !paused {
            Task { await checkAllNow() }
        }
    }

    func updateCheckInterval(_ interval: TimeInterval) {
        checkInterval = min(max(interval, 5), 3_600)
        persistPreferences()
    }

    func updateNotificationDelay(_ delay: TimeInterval) {
        notificationDelay = min(max(delay, 15), 86_400)
        persistPreferences()
    }

    func checkAllNow() async {
        guard !isSleeping, !isGloballyPaused else { return }
        let ids = shares.filter(\.isEnabled).map(\.id)

        await withTaskGroup(of: Void.self) { group in
            for id in ids {
                group.addTask { [weak self] in
                    await self?.checkShareNow(id: id)
                }
            }
        }
    }

    func checkShareNow(id: UUID, forceRecovery: Bool = false) async {
        guard
            !isSleeping,
            !isGloballyPaused,
            let share = shares.first(where: { $0.id == id }),
            share.isEnabled,
            !checksInFlight.contains(id)
        else {
            return
        }

        checksInFlight.insert(id)
        defer { checksInFlight.remove(id) }

        var state = runtimeStates[id] ?? ShareRuntimeState()
        if state.lastCheckedAt == nil {
            state.phase = .checking
            runtimeStates[id] = state
        }

        let volumes = await volumeProvider.mountedSMBVolumes()
        let configuredIdentity = ShareURL.identity(for: share.smbURL)
        let mountedVolume = volumes.first {
            ShareURL.identity(for: $0.remountURL) == configuredIdentity
                || $0.mountURL == state.mountedURL
        }

        if let mountedVolume, await probeService.probe(mountedVolume.mountURL) {
            await markHealthy(
                shareID: id,
                mountedURL: mountedVolume.mountURL,
                canonicalRemountURL: mountedVolume.remountURL
            )
            return
        }

        state = runtimeStates[id] ?? state
        state.lastCheckedAt = Date()
        state.incident.recordFailure(at: state.lastCheckedAt!)
        state.lastError = mountedVolume == nil
            ? "The share is not mounted."
            : "The mounted share did not respond."
        state.phase = authenticationBlocked.contains(id)
            ? .authenticationRequired
            : .reconnecting
        runtimeStates[id] = state

        if authenticationBlocked.contains(id) {
            await evaluateFailureNotification(for: id)
            return
        }

        if let mountedVolume {
            guard state.incident.shouldAttemptStaleRecovery(force: forceRecovery) else {
                await evaluateFailureNotification(for: id)
                return
            }

            switch await unmountService.unmount(mountedVolume.mountURL) {
            case .success:
                break
            case .busy(let message):
                runtimeStates[id]?.lastError = message
                await evaluateFailureNotification(for: id)
                return
            }
        }

        await attemptMount(shareID: id)
    }

    func reconnectNow(id: UUID) {
        authenticationBlocked.remove(id)
        Task { await checkShareNow(id: id, forceRecovery: true) }
    }

    func authenticateInFinder(id: UUID) {
        guard let share = shares.first(where: { $0.id == id }) else { return }
        authenticationBlocked.remove(id)
        NSWorkspace.shared.open(share.smbURL)
    }

    func openShare(id: UUID) {
        guard let share = shares.first(where: { $0.id == id }) else { return }
        let url = runtimeStates[id]?.mountedURL ?? share.smbURL
        NSWorkspace.shared.open(url)
    }

    private func attemptMount(shareID: UUID) async {
        guard let share = shares.first(where: { $0.id == shareID }) else { return }

        switch await mountService.mount(share.smbURL) {
        case .success(let mountpoints):
            try? await Task.sleep(nanoseconds: 300_000_000)
            let volumes = await volumeProvider.mountedSMBVolumes()
            let expectedIdentity = ShareURL.identity(for: share.smbURL)
            let mountedVolume = volumes.first {
                mountpoints.contains($0.mountURL)
                    || ShareURL.identity(for: $0.remountURL) == expectedIdentity
            }

            if let mountedVolume, await probeService.probe(mountedVolume.mountURL) {
                await markHealthy(
                    shareID: shareID,
                    mountedURL: mountedVolume.mountURL,
                    canonicalRemountURL: mountedVolume.remountURL
                )
                return
            }

            if let mountpoint = mountpoints.first, await probeService.probe(mountpoint) {
                await markHealthy(
                    shareID: shareID,
                    mountedURL: mountpoint,
                    canonicalRemountURL: nil
                )
                return
            }

            runtimeStates[shareID]?.lastError = "The mount completed but is not accessible."

        case .authenticationRequired(let message):
            authenticationBlocked.insert(shareID)
            runtimeStates[shareID]?.phase = .authenticationRequired
            runtimeStates[shareID]?.lastError = message

        case .failure(let message):
            runtimeStates[shareID]?.lastError = message

        case .timedOut:
            runtimeStates[shareID]?.lastError = "The reconnect attempt timed out."
        }

        await evaluateFailureNotification(for: shareID)
    }

    private func markHealthy(
        shareID: UUID,
        mountedURL: URL,
        canonicalRemountURL: URL?
    ) async {
        guard let shareIndex = shares.firstIndex(where: { $0.id == shareID }) else { return }

        var state = runtimeStates[shareID] ?? ShareRuntimeState()
        let outageStart = state.incident.outageStartedAt
        let shouldNotifyRecovery = state.incident.recordSuccess()
        state.phase = .connected
        state.mountedURL = mountedURL
        state.lastCheckedAt = Date()
        state.lastConnectedAt = state.lastCheckedAt
        state.lastError = nil
        runtimeStates[shareID] = state
        authenticationBlocked.remove(shareID)

        if let canonicalRemountURL,
           let sanitizedURL = try? ShareURL.sanitized(canonicalRemountURL),
           shares[shareIndex].smbURL != sanitizedURL {
            shares[shareIndex].smbURL = sanitizedURL
            persistShares()
        }

        if shouldNotifyRecovery, let outageStart {
            let outageDuration = Date().timeIntervalSince(outageStart)
            async let localSent = sendLocalRecovery(
                for: shares[shareIndex],
                outageDuration: outageDuration
            )
            async let webhookSent = sendWebhook(
                event: "reconnected",
                status: "connected",
                share: shares[shareIndex],
                message: "The share is available again.",
                outageDuration: outageDuration
            )
            _ = await (localSent, webhookSent)
        }
    }

    private func evaluateFailureNotification(for shareID: UUID) async {
        guard
            let share = shares.first(where: { $0.id == shareID }),
            var state = runtimeStates[shareID],
            state.incident.shouldNotify(at: Date(), after: notificationDelay)
        else {
            return
        }

        state.incident.markNotificationAttempt(sent: false)
        if state.phase != .authenticationRequired {
            state.phase = .disconnected
        }
        runtimeStates[shareID] = state

        let outageDuration = state.incident.outageStartedAt.map {
            Date().timeIntervalSince($0)
        } ?? notificationDelay
        async let localSent = sendLocalFailure(for: share)
        async let webhookSent = sendWebhook(
            event: "disconnected",
            status: "disconnected",
            share: share,
            message: "The share is unavailable and ShareWatch is retrying.",
            outageDuration: outageDuration
        )
        let delivery = await (localSent, webhookSent)
        runtimeStates[shareID]?.incident.markNotificationAttempt(
            sent: delivery.0 || delivery.1
        )
    }

    private func sendLocalFailure(for share: ShareConfiguration) async -> Bool {
        guard localNotificationsEnabled else { return false }
        return await notificationService.sendFailure(
            for: share,
            retryInterval: checkInterval
        )
    }

    private func sendLocalRecovery(
        for share: ShareConfiguration,
        outageDuration: TimeInterval
    ) async -> Bool {
        guard localNotificationsEnabled else { return false }
        return await notificationService.sendRecovery(
            for: share,
            outageDuration: outageDuration
        )
    }

    private func sendWebhook(
        event: String,
        status: String,
        share: ShareConfiguration,
        message: String,
        outageDuration: TimeInterval
    ) async -> Bool {
        guard webhookConfiguration.isEnabled else { return false }

        do {
            let endpoint = try WebhookTemplate.validatedEndpoint(
                from: webhookConfiguration.endpoint
            )
            let context = WebhookPayloadContext(
                event: event,
                status: status,
                share: share,
                message: message,
                outageDuration: outageDuration,
                retryInterval: checkInterval
            )
            let payload = try WebhookTemplate.render(
                template: webhookConfiguration.payloadTemplate,
                context: context
            )

            let result = await webhookService.send(endpoint: endpoint, payload: payload)
            webhookStatusMessage = result.message
            if case .success = result {
                return true
            }
            return false
        } catch {
            webhookStatusMessage = error.localizedDescription
            return false
        }
    }

    private func installWorkspaceObservers() {
        let center = NSWorkspace.shared.notificationCenter

        for name in [NSWorkspace.didMountNotification, NSWorkspace.didUnmountNotification] {
            observerTokens.append(
                center.addObserver(forName: name, object: nil, queue: .main) { [weak self] _ in
                    Task { @MainActor [weak self] in
                        await self?.refreshAvailableVolumes()
                        await self?.checkAllNow()
                    }
                }
            )
        }

        observerTokens.append(
            center.addObserver(
                forName: NSWorkspace.willSleepNotification,
                object: nil,
                queue: .main
            ) { [weak self] _ in
                Task { @MainActor [weak self] in
                    self?.isSleeping = true
                    self?.sleepStartedAt = Date()
                }
            }
        )

        observerTokens.append(
            center.addObserver(
                forName: NSWorkspace.didWakeNotification,
                object: nil,
                queue: .main
            ) { [weak self] _ in
                Task { @MainActor [weak self] in
                    guard let self else { return }
                    if let sleepStartedAt = self.sleepStartedAt {
                        let suspendedDuration = Date().timeIntervalSince(sleepStartedAt)
                        for id in Array(self.runtimeStates.keys) {
                            self.runtimeStates[id]?.incident.excludeSuspendedTime(suspendedDuration)
                        }
                    }
                    self.sleepStartedAt = nil
                    self.isSleeping = false
                    await self.checkAllNow()
                }
            }
        )
    }

    private func persistShares() {
        configurationStore.saveShares(shares)
    }

    private func persistPreferences() {
        configurationStore.savePreferences(
            StoredPreferences(
                checkInterval: checkInterval,
                notificationDelay: notificationDelay,
                isGloballyPaused: isGloballyPaused,
                onboardingComplete: onboardingComplete,
                localNotificationsEnabled: localNotificationsEnabled,
                webhookConfiguration: webhookConfiguration
            )
        )
    }
}

enum ShareWatchModelError: LocalizedError, Equatable {
    case duplicateShare

    var errorDescription: String? {
        switch self {
        case .duplicateShare:
            "That SMB share is already being monitored."
        }
    }
}
