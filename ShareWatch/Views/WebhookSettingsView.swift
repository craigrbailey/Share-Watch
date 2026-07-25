import SwiftUI

@MainActor
struct WebhookSettingsView: View {
    let model: ShareWatchModel

    @State private var isEnabled = false
    @State private var endpoint = ""
    @State private var payloadTemplate = WebhookConfiguration.defaultPayloadTemplate
    @State private var saveMessage: String?

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            Toggle("Webhook notifications", isOn: $isEnabled)

            TextField(
                "Webhook URL",
                text: $endpoint,
                prompt: Text("https://example.com/webhook")
            )
            .textFieldStyle(.roundedBorder)

            VStack(alignment: .leading, spacing: 6) {
                Text("JSON payload template")
                    .font(.subheadline.weight(.medium))

                TextEditor(text: $payloadTemplate)
                    .font(.system(.body, design: .monospaced))
                    .frame(minHeight: 190)
                    .padding(6)
                    .background(.quaternary.opacity(0.35), in: RoundedRectangle(cornerRadius: 6))
                    .overlay {
                        RoundedRectangle(cornerRadius: 6)
                            .stroke(Color.secondary.opacity(0.2))
                    }

                Text("Placeholders: \(WebhookTemplate.availablePlaceholders.joined(separator: ", "))")
                    .font(.caption)
                    .foregroundStyle(.secondary)
                    .textSelection(.enabled)
            }

            if let validationError {
                Label(validationError, systemImage: "xmark.circle.fill")
                    .font(.caption)
                    .foregroundStyle(.red)
            } else {
                Label("Valid JSON", systemImage: "checkmark.circle.fill")
                    .font(.caption)
                    .foregroundStyle(.green)
            }

            if let saveMessage {
                Text(saveMessage)
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }

            if let webhookStatusMessage = model.webhookStatusMessage {
                Text(webhookStatusMessage)
                    .font(.caption)
                    .foregroundStyle(
                        webhookStatusMessage.localizedCaseInsensitiveContains("success")
                            ? .green
                            : .secondary
                    )
                    .textSelection(.enabled)
            }

            HStack {
                Button("Reset JSON") {
                    payloadTemplate = WebhookConfiguration.defaultPayloadTemplate
                    saveMessage = nil
                }

                Spacer()

                Button("Send Test") {
                    Task {
                        await model.testWebhook(
                            endpoint: endpoint,
                            payloadTemplate: payloadTemplate
                        )
                    }
                }
                .disabled(validationError != nil || endpoint.isEmpty)

                Button("Save Webhook") {
                    save()
                }
                .buttonStyle(.borderedProminent)
                .disabled(validationError != nil)
            }
        }
        .onAppear {
            isEnabled = model.webhookConfiguration.isEnabled
            endpoint = model.webhookConfiguration.endpoint
            payloadTemplate = model.webhookConfiguration.payloadTemplate
        }
    }

    private var validationError: String? {
        do {
            try WebhookTemplate.validateJSON(payloadTemplate)
            if isEnabled || !endpoint.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
                _ = try WebhookTemplate.validatedEndpoint(from: endpoint)
            }
            return nil
        } catch {
            return error.localizedDescription
        }
    }

    private func save() {
        do {
            try model.saveWebhookConfiguration(
                isEnabled: isEnabled,
                endpoint: endpoint,
                payloadTemplate: payloadTemplate
            )
            saveMessage = "Saved."
        } catch {
            saveMessage = error.localizedDescription
        }
    }
}
