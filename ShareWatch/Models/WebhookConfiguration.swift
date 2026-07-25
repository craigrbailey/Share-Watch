import Foundation

struct WebhookConfiguration: Codable, Equatable, Sendable {
    static let defaultPayloadTemplate = """
    {
      "event": "{{event}}",
      "status": "{{status}}",
      "timestamp": "{{timestamp}}",
      "share": {
        "id": "{{share_id}}",
        "name": "{{share_name}}",
        "url": "{{share_url}}"
      },
      "message": "{{message}}",
      "outage_seconds": "{{outage_seconds}}",
      "retry_interval_seconds": "{{retry_interval}}"
    }
    """

    var isEnabled = false
    var endpoint = ""
    var payloadTemplate = defaultPayloadTemplate
}

enum WebhookConfigurationError: LocalizedError, Equatable {
    case missingEndpoint
    case invalidEndpoint
    case unsupportedScheme
    case invalidJSON(String)

    var errorDescription: String? {
        switch self {
        case .missingEndpoint:
            "Enter a webhook URL."
        case .invalidEndpoint:
            "The webhook URL must include a host."
        case .unsupportedScheme:
            "The webhook URL must use http:// or https://."
        case .invalidJSON(let message):
            "The payload template is not valid JSON: \(message)"
        }
    }
}

struct WebhookPayloadContext: Equatable, Sendable {
    let event: String
    let status: String
    let timestamp: String
    let shareID: String
    let shareName: String
    let shareURL: String
    let message: String
    let outageSeconds: Int
    let retryInterval: Int

    init(
        event: String,
        status: String,
        share: ShareConfiguration,
        message: String,
        outageDuration: TimeInterval,
        retryInterval: TimeInterval,
        date: Date = Date()
    ) {
        self.event = event
        self.status = status
        timestamp = ISO8601DateFormatter().string(from: date)
        shareID = share.id.uuidString
        shareName = share.displayName
        shareURL = share.smbURL.absoluteString
        self.message = message
        outageSeconds = max(0, Int(outageDuration.rounded()))
        self.retryInterval = max(0, Int(retryInterval.rounded()))
    }
}

enum WebhookTemplate {
    static let availablePlaceholders = [
        "{{event}}",
        "{{status}}",
        "{{timestamp}}",
        "{{share_id}}",
        "{{share_name}}",
        "{{share_url}}",
        "{{message}}",
        "{{outage_seconds}}",
        "{{retry_interval}}",
    ]

    static func validatedEndpoint(from rawValue: String) throws -> URL {
        let rawValue = rawValue.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !rawValue.isEmpty else {
            throw WebhookConfigurationError.missingEndpoint
        }

        guard
            let components = URLComponents(string: rawValue),
            let scheme = components.scheme?.lowercased()
        else {
            throw WebhookConfigurationError.invalidEndpoint
        }

        guard scheme == "http" || scheme == "https" else {
            throw WebhookConfigurationError.unsupportedScheme
        }

        guard let host = components.host, !host.isEmpty, let url = components.url else {
            throw WebhookConfigurationError.invalidEndpoint
        }
        return url
    }

    static func validateJSON(_ template: String) throws {
        _ = try parsedJSONObject(from: template)
    }

    static func render(
        template: String,
        context: WebhookPayloadContext
    ) throws -> Data {
        let object = try parsedJSONObject(from: template)
        let renderedObject = replacePlaceholders(in: object, context: context)

        do {
            return try JSONSerialization.data(
                withJSONObject: renderedObject,
                options: [.fragmentsAllowed]
            )
        } catch {
            throw WebhookConfigurationError.invalidJSON(error.localizedDescription)
        }
    }

    private static func parsedJSONObject(from template: String) throws -> Any {
        guard let data = template.data(using: .utf8) else {
            throw WebhookConfigurationError.invalidJSON("The template is not UTF-8.")
        }

        do {
            return try JSONSerialization.jsonObject(
                with: data,
                options: [.fragmentsAllowed]
            )
        } catch {
            throw WebhookConfigurationError.invalidJSON(error.localizedDescription)
        }
    }

    private static func replacePlaceholders(
        in value: Any,
        context: WebhookPayloadContext
    ) -> Any {
        if let dictionary = value as? [String: Any] {
            return dictionary.mapValues { replacePlaceholders(in: $0, context: context) }
        }

        if let array = value as? [Any] {
            return array.map { replacePlaceholders(in: $0, context: context) }
        }

        guard let string = value as? String else {
            return value
        }

        if string == "{{outage_seconds}}" {
            return context.outageSeconds
        }
        if string == "{{retry_interval}}" {
            return context.retryInterval
        }

        let replacements = [
            "{{event}}": context.event,
            "{{status}}": context.status,
            "{{timestamp}}": context.timestamp,
            "{{share_id}}": context.shareID,
            "{{share_name}}": context.shareName,
            "{{share_url}}": context.shareURL,
            "{{message}}": context.message,
            "{{outage_seconds}}": String(context.outageSeconds),
            "{{retry_interval}}": String(context.retryInterval),
        ]

        return replacements.reduce(string) { result, replacement in
            result.replacingOccurrences(of: replacement.key, with: replacement.value)
        }
    }
}

