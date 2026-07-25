import Foundation

enum WebhookDeliveryResult: Equatable, Sendable {
    case success
    case failure(String)

    var message: String {
        switch self {
        case .success:
            "Webhook delivered successfully."
        case .failure(let message):
            message
        }
    }
}

protocol WebhookSending {
    func send(endpoint: URL, payload: Data) async -> WebhookDeliveryResult
}

struct URLSessionWebhookSender: WebhookSending {
    private let session: URLSession

    init(session: URLSession = .shared) {
        self.session = session
    }

    func send(endpoint: URL, payload: Data) async -> WebhookDeliveryResult {
        var request = URLRequest(url: endpoint)
        request.httpMethod = "POST"
        request.httpBody = payload
        request.timeoutInterval = 10
        request.setValue("application/json", forHTTPHeaderField: "Content-Type")
        request.setValue("application/json", forHTTPHeaderField: "Accept")
        request.setValue("ShareWatch/1.0", forHTTPHeaderField: "User-Agent")

        do {
            let (_, response) = try await session.data(for: request)
            guard let response = response as? HTTPURLResponse else {
                return .failure("The webhook returned an invalid response.")
            }

            guard (200...299).contains(response.statusCode) else {
                return .failure("Webhook returned HTTP \(response.statusCode).")
            }
            return .success
        } catch {
            return .failure("Webhook delivery failed: \(error.localizedDescription)")
        }
    }
}

