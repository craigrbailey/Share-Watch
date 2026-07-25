import AppKit
import SwiftUI

struct MenuBarLabelView: View {
    let model: ShareWatchModel

    @Environment(\.openSettings) private var openSettings
    @State private var didOfferOnboarding = false

    var body: some View {
        Image(systemName: model.aggregateStatus.systemImage)
            .accessibilityLabel(model.aggregateStatus.title)
            .task {
                model.start()
                guard !model.onboardingComplete, !didOfferOnboarding else { return }
                didOfferOnboarding = true
                try? await Task.sleep(nanoseconds: 500_000_000)
                openSettings()
                NSApp.activate(ignoringOtherApps: true)
            }
    }
}

