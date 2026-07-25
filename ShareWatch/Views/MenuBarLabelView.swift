import AppKit
import SwiftUI

@MainActor
struct MenuBarLabelView: View {
    let model: ShareWatchModel

    @State private var didOfferOnboarding = false

    var body: some View {
        Image(systemName: model.aggregateStatus.systemImage)
            .accessibilityLabel(model.aggregateStatus.title)
            .task {
                model.start()
                guard !model.onboardingComplete, !didOfferOnboarding else { return }
                didOfferOnboarding = true
                try? await Task.sleep(nanoseconds: 500_000_000)
                NSApp.sendAction(
                    Selector(("showSettingsWindow:")),
                    to: nil,
                    from: nil
                )
                NSApp.activate(ignoringOtherApps: true)
            }
    }
}
