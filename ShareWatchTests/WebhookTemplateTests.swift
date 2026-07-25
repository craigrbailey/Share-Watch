import XCTest
@testable import ShareWatch

final class WebhookTemplateTests: XCTestCase {
    func testDefaultTemplateIsValidJSONAndUsesNumericDurations() throws {
        let context = try makeContext()
        let data = try WebhookTemplate.render(
            template: WebhookConfiguration.defaultPayloadTemplate,
            context: context
        )
        let object = try XCTUnwrap(
            JSONSerialization.jsonObject(with: data) as? [String: Any]
        )

        XCTAssertEqual(object["event"] as? String, "disconnected")
        XCTAssertEqual(object["outage_seconds"] as? Int, 61)
        XCTAssertEqual(object["retry_interval_seconds"] as? Int, 15)

        let share = try XCTUnwrap(object["share"] as? [String: Any])
        XCTAssertEqual(share["name"] as? String, "Media \"Primary\"")
    }

    func testCustomJSONSchemaAndEmbeddedPlaceholdersRemainValid() throws {
        let context = try makeContext()
        let template = """
        {
          "kind": "sharewatch.{{event}}",
          "summary": "{{share_name}} is {{status}}",
          "metadata": ["{{share_url}}", "{{message}}"]
        }
        """

        let data = try WebhookTemplate.render(template: template, context: context)
        let object = try XCTUnwrap(
            JSONSerialization.jsonObject(with: data) as? [String: Any]
        )

        XCTAssertEqual(object["kind"] as? String, "sharewatch.disconnected")
        XCTAssertEqual(
            object["summary"] as? String,
            "Media \"Primary\" is disconnected"
        )
    }

    func testInvalidJSONIsRejected() {
        XCTAssertThrowsError(
            try WebhookTemplate.validateJSON(#"{"event": "{{event}}""#)
        )
    }

    func testEndpointRequiresHTTPOrHTTPSAndHost() {
        XCTAssertNoThrow(
            try WebhookTemplate.validatedEndpoint(from: "https://example.com/hook")
        )
        XCTAssertNoThrow(
            try WebhookTemplate.validatedEndpoint(from: "http://server.local/hook")
        )
        XCTAssertThrowsError(
            try WebhookTemplate.validatedEndpoint(from: "ftp://example.com/hook")
        )
        XCTAssertThrowsError(
            try WebhookTemplate.validatedEndpoint(from: "https:///hook")
        )
    }

    private func makeContext() throws -> WebhookPayloadContext {
        let share = ShareConfiguration(
            id: UUID(uuidString: "00000000-0000-0000-0000-000000000001")!,
            displayName: "Media \"Primary\"",
            smbURL: try ShareURL.sanitized(from: "smb://tower/plex-media")
        )

        return WebhookPayloadContext(
            event: "disconnected",
            status: "disconnected",
            share: share,
            message: "Share is unavailable.",
            outageDuration: 61,
            retryInterval: 15,
            date: Date(timeIntervalSince1970: 0)
        )
    }
}

