import Foundation

struct ShareConfiguration: Codable, Hashable, Identifiable, Sendable {
    let id: UUID
    var displayName: String
    var smbURL: URL
    var isEnabled: Bool

    init(
        id: UUID = UUID(),
        displayName: String,
        smbURL: URL,
        isEnabled: Bool = true
    ) {
        self.id = id
        self.displayName = displayName
        self.smbURL = smbURL
        self.isEnabled = isEnabled
    }
}

