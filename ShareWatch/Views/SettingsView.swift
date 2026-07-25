import AppKit
import SwiftUI

@MainActor
struct SettingsView: View {
    @Bindable var model: ShareWatchModel
    @State private var showingAddShare = false

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 20) {
                if !model.onboardingComplete {
                    onboardingHeader
                }

                monitoredSharesSection
                timingSection
                notificationSection
                systemSection

                if let message = model.lastErrorMessage {
                    Label(message, systemImage: "exclamationmark.triangle.fill")
                        .foregroundStyle(.red)
                        .textSelection(.enabled)
                }

                if !model.onboardingComplete {
                    HStack {
                        Spacer()
                        Button("Finish Setup") {
                            Task { await model.finishOnboarding() }
                        }
                        .buttonStyle(.borderedProminent)
                        .disabled(model.shares.isEmpty)
                    }
                }
            }
            .padding(24)
        }
        .frame(width: 680, height: 700)
        .sheet(isPresented: $showingAddShare) {
            AddShareView(model: model)
        }
        .task {
            await model.refreshSystemState()
            if model.shares.isEmpty {
                showingAddShare = true
            }
        }
    }

    private var onboardingHeader: some View {
        VStack(alignment: .leading, spacing: 8) {
            Label("Welcome to ShareWatch", systemImage: "externaldrive.connected.to.line.below")
                .font(.title2.weight(.semibold))
            Text(
                "Add one or more SMB shares, then finish setup to enable notifications "
                    + "and launch ShareWatch when you log in."
            )
            .foregroundStyle(.secondary)
        }
    }

    private var monitoredSharesSection: some View {
        GroupBox {
            VStack(spacing: 0) {
                if model.shares.isEmpty {
                    ContentUnavailableView(
                        "No Monitored Shares",
                        systemImage: "externaldrive.badge.plus",
                        description: Text("Add a mounted share or enter an smb:// URL.")
                    )
                    .frame(height: 130)
                } else {
                    ForEach(model.shares) { share in
                        ShareSettingsRow(model: model, share: share)
                        if share.id != model.shares.last?.id {
                            Divider()
                        }
                    }
                }

                Divider()

                HStack {
                    Button {
                        showingAddShare = true
                    } label: {
                        Label("Add Share", systemImage: "plus")
                    }

                    Button {
                        Task { await model.checkAllNow() }
                    } label: {
                        Label("Check All", systemImage: "arrow.clockwise")
                    }
                    .disabled(model.shares.isEmpty || model.isGloballyPaused)

                    Spacer()
                }
                .padding(.top, 10)
            }
            .padding(4)
        } label: {
            Label("Monitored Shares", systemImage: "externaldrive.fill")
        }
    }

    private var timingSection: some View {
        GroupBox {
            Form {
                Picker(
                    "Check and retry every",
                    selection: Binding(
                        get: { model.checkInterval },
                        set: { model.updateCheckInterval($0) }
                    )
                ) {
                    Text("5 seconds").tag(TimeInterval(5))
                    Text("10 seconds").tag(TimeInterval(10))
                    Text("15 seconds").tag(TimeInterval(15))
                    Text("30 seconds").tag(TimeInterval(30))
                    Text("1 minute").tag(TimeInterval(60))
                }

                Picker(
                    "Notify after",
                    selection: Binding(
                        get: { model.notificationDelay },
                        set: { model.updateNotificationDelay($0) }
                    )
                ) {
                    Text("30 seconds").tag(TimeInterval(30))
                    Text("1 minute").tag(TimeInterval(60))
                    Text("2 minutes").tag(TimeInterval(120))
                    Text("5 minutes").tag(TimeInterval(300))
                }
            }
            .formStyle(.grouped)
        } label: {
            Label("Timing", systemImage: "timer")
        }
    }

    private var systemSection: some View {
        GroupBox {
            VStack(alignment: .leading, spacing: 12) {
                Toggle(
                    "Launch at Login",
                    isOn: Binding(
                        get: { model.launchAtLoginEnabled },
                        set: { model.setLaunchAtLogin($0) }
                    )
                )

                Toggle(
                    "Pause all monitoring",
                    isOn: Binding(
                        get: { model.isGloballyPaused },
                        set: { model.setGloballyPaused($0) }
                    )
                )
            }
            .padding(4)
        } label: {
            Label("System", systemImage: "gearshape.2")
        }
    }

    private var notificationSection: some View {
        GroupBox {
            VStack(alignment: .leading, spacing: 14) {
                HStack {
                    Toggle(
                        "macOS notifications",
                        isOn: Binding(
                            get: { model.localNotificationsEnabled },
                            set: { model.setLocalNotificationsEnabled($0) }
                        )
                    )

                    Spacer()

                    if model.localNotificationsEnabled {
                        Text(model.notificationAuthorization.title)
                            .foregroundStyle(.secondary)

                        switch model.notificationAuthorization {
                        case .notDetermined:
                            Button("Enable") {
                                Task { await model.requestNotificationAuthorization() }
                            }
                        case .denied:
                            Button("Open System Settings") {
                                openNotificationSettings()
                            }
                        case .authorized:
                            EmptyView()
                        }
                    }
                }

                Divider()

                WebhookSettingsView(model: model)
            }
            .padding(4)
        } label: {
            Label("Notifications", systemImage: "bell.badge")
        }
    }

    private func openNotificationSettings() {
        guard let url = URL(
            string: "x-apple.systempreferences:com.apple.Notifications-Settings.extension"
        ) else {
            return
        }
        NSWorkspace.shared.open(url)
    }
}
