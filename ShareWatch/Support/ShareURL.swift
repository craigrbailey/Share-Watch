import Foundation

enum ShareURLValidationError: LocalizedError, Equatable {
    case empty
    case invalid
    case unsupportedScheme
    case missingHost
    case missingShare

    var errorDescription: String? {
        switch self {
        case .empty:
            "Enter an SMB share URL."
        case .invalid:
            "The share URL is not valid."
        case .unsupportedScheme:
            "ShareWatch currently supports smb:// URLs only."
        case .missingHost:
            "The SMB URL must include a server name."
        case .missingShare:
            "The SMB URL must include a share name."
        }
    }
}

enum ShareURL {
    static func sanitized(from rawValue: String) throws -> URL {
        let rawValue = rawValue.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !rawValue.isEmpty else {
            throw ShareURLValidationError.empty
        }

        guard var components = URLComponents(string: rawValue) else {
            throw ShareURLValidationError.invalid
        }

        guard components.scheme?.lowercased() == "smb" else {
            throw ShareURLValidationError.unsupportedScheme
        }

        guard let host = components.host, !host.isEmpty else {
            throw ShareURLValidationError.missingHost
        }

        let pathParts = components.percentEncodedPath
            .split(separator: "/", omittingEmptySubsequences: true)
        guard !pathParts.isEmpty else {
            throw ShareURLValidationError.missingShare
        }

        components.scheme = "smb"
        components.host = host.lowercased()
        components.password = nil
        components.query = nil
        components.fragment = nil
        components.percentEncodedPath = "/" + pathParts.joined(separator: "/")

        guard let url = components.url else {
            throw ShareURLValidationError.invalid
        }
        return url
    }

    static func sanitized(_ url: URL) throws -> URL {
        try sanitized(from: url.absoluteString)
    }

    static func identity(for url: URL) -> String {
        guard let components = URLComponents(url: url, resolvingAgainstBaseURL: false) else {
            return url.absoluteString.lowercased()
        }

        let host = components.host?.lowercased() ?? ""
        let port = components.port.map { ":\($0)" } ?? ""
        let path = components.percentEncodedPath
            .split(separator: "/", omittingEmptySubsequences: true)
            .joined(separator: "/")
            .lowercased()
        return "smb://\(host)\(port)/\(path)"
    }

    static func suggestedName(for url: URL) -> String {
        let name = url.lastPathComponent.removingPercentEncoding ?? url.lastPathComponent
        return name.isEmpty ? (url.host ?? "SMB Share") : name
    }

    static func shortName(_ value: String) -> String {
        guard value.count > 30 else { return value }
        return String(value.prefix(27)) + "..."
    }
}

