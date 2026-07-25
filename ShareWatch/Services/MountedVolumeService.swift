import Foundation

struct MountedSMBVolume: Identifiable, Hashable, Sendable {
    var id: String { ShareURL.identity(for: remountURL) }

    let name: String
    let mountURL: URL
    let remountURL: URL
}

protocol MountedVolumeProviding {
    func mountedSMBVolumes() async -> [MountedSMBVolume]
}

struct SystemMountedVolumeProvider: MountedVolumeProviding {
    func mountedSMBVolumes() async -> [MountedSMBVolume] {
        await Task.detached(priority: .utility) {
            let keys: Set<URLResourceKey> = [
                .volumeIsLocalKey,
                .volumeNameKey,
                .volumeURLForRemountingKey,
            ]

            let urls = FileManager.default.mountedVolumeURLs(
                includingResourceValuesForKeys: Array(keys),
                options: []
            ) ?? []

            return urls.compactMap { mountURL in
                guard
                    let values = try? mountURL.resourceValues(forKeys: keys),
                    values.volumeIsLocal == false,
                    let remountURL = values.volumeURLForRemounting,
                    remountURL.scheme?.lowercased() == "smb",
                    let sanitizedURL = try? ShareURL.sanitized(remountURL)
                else {
                    return nil
                }

                return MountedSMBVolume(
                    name: values.volumeName ?? ShareURL.suggestedName(for: sanitizedURL),
                    mountURL: mountURL,
                    remountURL: sanitizedURL
                )
            }
            .sorted {
                $0.name.localizedStandardCompare($1.name) == .orderedAscending
            }
        }.value
    }
}

