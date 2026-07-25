import SwiftUI

@MainActor
struct AddShareView: View {
    let model: ShareWatchModel

    @Environment(\.dismiss) private var dismiss
    @State private var selectedVolumeIDs: Set<String> = []
    @State private var manualURL = ""
    @State private var manualName = ""
    @State private var errorMessage: String?

    var body: some View {
        VStack(alignment: .leading, spacing: 18) {
            HStack {
                VStack(alignment: .leading, spacing: 4) {
                    Text("Add SMB Shares")
                        .font(.title2.weight(.semibold))
                    Text("Choose mounted network volumes or enter an smb:// URL.")
                        .foregroundStyle(.secondary)
                }
                Spacer()
                Button {
                    Task { await model.refreshAvailableVolumes() }
                } label: {
                    Label("Refresh", systemImage: "arrow.clockwise")
                }
            }

            GroupBox("Mounted SMB Shares") {
                if selectableVolumes.isEmpty {
                    ContentUnavailableView(
                        "No New Mounted Shares",
                        systemImage: "externaldrive",
                        description: Text("Connect a share in Finder, then refresh.")
                    )
                    .frame(height: 120)
                } else {
                    VStack(spacing: 0) {
                        ForEach(selectableVolumes) { volume in
                            Toggle(
                                isOn: Binding(
                                    get: { selectedVolumeIDs.contains(volume.id) },
                                    set: { selected in
                                        if selected {
                                            selectedVolumeIDs.insert(volume.id)
                                        } else {
                                            selectedVolumeIDs.remove(volume.id)
                                        }
                                    }
                                )
                            ) {
                                VStack(alignment: .leading, spacing: 2) {
                                    Text(volume.name)
                                    Text(volume.remountURL.absoluteString)
                                        .font(.caption)
                                        .foregroundStyle(.secondary)
                                }
                            }
                            .padding(.vertical, 7)

                            if volume.id != selectableVolumes.last?.id {
                                Divider()
                            }
                        }
                    }
                    .padding(4)
                }
            }

            HStack {
                Rectangle()
                    .fill(Color.secondary.opacity(0.25))
                    .frame(height: 1)
                Text("or")
                    .foregroundStyle(.secondary)
                Rectangle()
                    .fill(Color.secondary.opacity(0.25))
                    .frame(height: 1)
            }

            GroupBox("Manual SMB URL") {
                Form {
                    TextField("Share URL", text: $manualURL, prompt: Text("smb://server/share"))
                    TextField("Display name", text: $manualName, prompt: Text("Optional"))
                }
                .formStyle(.grouped)
            }

            if let errorMessage {
                Label(errorMessage, systemImage: "exclamationmark.triangle.fill")
                    .foregroundStyle(.red)
            }

            HStack {
                Button("Cancel") {
                    dismiss()
                }
                .keyboardShortcut(.cancelAction)

                Spacer()

                Button("Add Selected") {
                    addSelectedVolumes()
                }
                .disabled(selectedVolumeIDs.isEmpty)

                Button("Add Manual Share") {
                    addManualShare()
                }
                .buttonStyle(.borderedProminent)
                .disabled(manualURL.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
                .keyboardShortcut(.defaultAction)
            }
        }
        .padding(24)
        .frame(width: 590, height: 570)
        .task {
            await model.refreshAvailableVolumes()
        }
    }

    private var selectableVolumes: [MountedSMBVolume] {
        let configured = Set(model.shares.map { ShareURL.identity(for: $0.smbURL) })
        return model.availableVolumes.filter {
            !configured.contains(ShareURL.identity(for: $0.remountURL))
        }
    }

    private func addSelectedVolumes() {
        do {
            for volume in selectableVolumes where selectedVolumeIDs.contains(volume.id) {
                _ = try model.addShare(url: volume.remountURL, displayName: volume.name)
            }
            dismiss()
        } catch {
            errorMessage = error.localizedDescription
        }
    }

    private func addManualShare() {
        do {
            _ = try model.addShare(
                rawURL: manualURL,
                displayName: manualName.isEmpty ? nil : manualName
            )
            dismiss()
        } catch {
            errorMessage = error.localizedDescription
        }
    }
}
