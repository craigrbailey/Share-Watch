import AppKit
import SwiftUI

@MainActor
struct MenuBarContentView: View {
    let model: ShareWatchModel

    var body: some View {
        Text(model.aggregateStatus.title)

        if model.shares.isEmpty {
            Text("Add an SMB share in Settings")
        } else {
            Divider()

            ForEach(model.shares) { share in
                shareMenu(share)
            }
        }

        Divider()

        Button {
            Task { await model.checkAllNow() }
        } label: {
            Label("Check All Now", systemImage: "arrow.clockwise")
        }
        .keyboardShortcut("r")
        .disabled(model.isGloballyPaused || model.shares.isEmpty)

        Button {
            model.setGloballyPaused(!model.isGloballyPaused)
        } label: {
            Label(
                model.isGloballyPaused ? "Resume Monitoring" : "Pause Monitoring",
                systemImage: model.isGloballyPaused ? "play.fill" : "pause.fill"
            )
        }
        .disabled(model.shares.isEmpty)

        SettingsLink {
            Label("Settings…", systemImage: "gearshape")
        }
        .keyboardShortcut(",")

        Divider()

        Button("Quit ShareWatch") {
            model.stop()
            NSApplication.shared.terminate(nil)
        }
        .keyboardShortcut("q")
    }

    @ViewBuilder
    private func shareMenu(_ share: ShareConfiguration) -> some View {
        let state = model.runtimeState(for: share.id)

        Menu {
            Text(state.phase.title)
            if let lastError = state.lastError {
                Text(ShareURL.shortName(lastError))
            }

            Divider()

            Button("Check Now") {
                Task { await model.checkShareNow(id: share.id) }
            }
            .disabled(!share.isEnabled || model.isGloballyPaused)

            Button("Reconnect Now") {
                model.reconnectNow(id: share.id)
            }
            .disabled(!share.isEnabled || model.isGloballyPaused)

            if state.phase == .authenticationRequired {
                Button("Authenticate in Finder") {
                    model.authenticateInFinder(id: share.id)
                }
            }

            Button("Open in Finder") {
                model.openShare(id: share.id)
            }

            Divider()

            Button(share.isEnabled ? "Pause Share" : "Resume Share") {
                model.setShareEnabled(id: share.id, enabled: !share.isEnabled)
            }
        } label: {
            Label(
                ShareURL.shortName(share.displayName),
                systemImage: state.phase.systemImage
            )
        }
    }
}
