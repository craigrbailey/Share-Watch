import Foundation

struct StoredPreferences: Equatable {
    var checkInterval: TimeInterval
    var notificationDelay: TimeInterval
    var isGloballyPaused: Bool
    var onboardingComplete: Bool
    var localNotificationsEnabled: Bool
    var webhookConfiguration: WebhookConfiguration

    init(
        checkInterval: TimeInterval,
        notificationDelay: TimeInterval,
        isGloballyPaused: Bool,
        onboardingComplete: Bool,
        localNotificationsEnabled: Bool = true,
        webhookConfiguration: WebhookConfiguration = WebhookConfiguration()
    ) {
        self.checkInterval = checkInterval
        self.notificationDelay = notificationDelay
        self.isGloballyPaused = isGloballyPaused
        self.onboardingComplete = onboardingComplete
        self.localNotificationsEnabled = localNotificationsEnabled
        self.webhookConfiguration = webhookConfiguration
    }
}

final class ConfigurationStore {
    private enum Key {
        static let shares = "shares"
        static let checkInterval = "checkInterval"
        static let notificationDelay = "notificationDelay"
        static let isGloballyPaused = "isGloballyPaused"
        static let onboardingComplete = "onboardingComplete"
        static let localNotificationsEnabled = "localNotificationsEnabled"
        static let webhookConfiguration = "webhookConfiguration"
    }

    private let defaults: UserDefaults
    private let encoder = JSONEncoder()
    private let decoder = JSONDecoder()

    init(defaults: UserDefaults = .standard) {
        self.defaults = defaults
    }

    func loadShares() -> [ShareConfiguration] {
        guard
            let data = defaults.data(forKey: Key.shares),
            let shares = try? decoder.decode([ShareConfiguration].self, from: data)
        else {
            return []
        }
        return shares
    }

    func saveShares(_ shares: [ShareConfiguration]) {
        guard let data = try? encoder.encode(shares) else { return }
        defaults.set(data, forKey: Key.shares)
    }

    func loadPreferences() -> StoredPreferences {
        let savedInterval = defaults.double(forKey: Key.checkInterval)
        let savedDelay = defaults.double(forKey: Key.notificationDelay)
        let localNotificationsEnabled = defaults.object(
            forKey: Key.localNotificationsEnabled
        ) == nil
            ? true
            : defaults.bool(forKey: Key.localNotificationsEnabled)
        let webhookConfiguration = defaults.data(forKey: Key.webhookConfiguration)
            .flatMap { try? decoder.decode(WebhookConfiguration.self, from: $0) }
            ?? WebhookConfiguration()

        return StoredPreferences(
            checkInterval: savedInterval > 0 ? savedInterval : 15,
            notificationDelay: savedDelay > 0 ? savedDelay : 60,
            isGloballyPaused: defaults.bool(forKey: Key.isGloballyPaused),
            onboardingComplete: defaults.bool(forKey: Key.onboardingComplete),
            localNotificationsEnabled: localNotificationsEnabled,
            webhookConfiguration: webhookConfiguration
        )
    }

    func savePreferences(_ preferences: StoredPreferences) {
        defaults.set(preferences.checkInterval, forKey: Key.checkInterval)
        defaults.set(preferences.notificationDelay, forKey: Key.notificationDelay)
        defaults.set(preferences.isGloballyPaused, forKey: Key.isGloballyPaused)
        defaults.set(preferences.onboardingComplete, forKey: Key.onboardingComplete)
        defaults.set(
            preferences.localNotificationsEnabled,
            forKey: Key.localNotificationsEnabled
        )
        if let data = try? encoder.encode(preferences.webhookConfiguration) {
            defaults.set(data, forKey: Key.webhookConfiguration)
        }
    }
}
