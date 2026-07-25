import SwiftUI

@MainActor
struct ShareSettingsRow: View {
    let model: ShareWatchModel
    let share: ShareConfiguration

    var body: some View {
        let state = model.runtimeState(for: share.id)

        HStack(alignment: .top, spacing: 12) {
            Image(systemName: state.phase.systemImage)
                .foregroundStyle(color(for: state.phase))
                .font(.title3)
                .frame(width: 22)

            VStack(alignment: .leading, spacing: 4) {
                TextField(
                    "Share name",
                    text: Binding(
                        get: {
                            model.shares.first(where: { $0.id == share.id })?.displayName
                                ?? share.displayName
                        },
                        set: { model.renameShare(id: share.id, to: $0) }
                    )
                )
                .textFieldStyle(.plain)
                .font(.headline)

                Text(share.smbURL.absoluteString)
                    .foregroundStyle(.secondary)
                    .font(.caption)
                    .textSelection(.enabled)

                Text(state.detail)
                    .foregroundStyle(state.phase == .connected ? .secondary : color(for: state.phase))
                    .font(.caption)
                    .lineLimit(2)
            }

            Spacer()

            Toggle(
                "Enabled",
                isOn: Binding(
                    get: {
                        model.shares.first(where: { $0.id == share.id })?.isEnabled
                            ?? share.isEnabled
                    },
                    set: { model.setShareEnabled(id: share.id, enabled: $0) }
                )
            )
            .labelsHidden()

            Menu {
                Button("Check Now") {
                    Task { await model.checkShareNow(id: share.id) }
                }
                Button("Reconnect Now") {
                    model.reconnectNow(id: share.id)
                }
                Button("Authenticate in Finder") {
                    model.authenticateInFinder(id: share.id)
                }
                Button("Open in Finder") {
                    model.openShare(id: share.id)
                }
                Divider()
                Button("Remove Share", role: .destructive) {
                    model.removeShare(id: share.id)
                }
            } label: {
                Image(systemName: "ellipsis.circle")
            }
            .menuStyle(.borderlessButton)
            .frame(width: 24)
        }
        .padding(.vertical, 10)
    }

    private func color(for phase: SharePhase) -> Color {
        switch phase {
        case .connected:
            .green
        case .checking, .reconnecting:
            .orange
        case .disconnected, .authenticationRequired:
            .red
        case .paused:
            .secondary
        }
    }
}
