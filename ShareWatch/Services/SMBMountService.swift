import Darwin
import Foundation
import NetFS

enum MountAttemptResult: Equatable, Sendable {
    case success([URL])
    case authenticationRequired(String)
    case failure(String)
    case timedOut
}

protocol ShareMounting {
    func mount(_ smbURL: URL) async -> MountAttemptResult
}

private final class MountCompletion: @unchecked Sendable {
    private let lock = NSLock()
    private var continuation: CheckedContinuation<MountAttemptResult, Never>?

    init(_ continuation: CheckedContinuation<MountAttemptResult, Never>) {
        self.continuation = continuation
    }

    func finish(_ result: MountAttemptResult) {
        lock.lock()
        let continuation = self.continuation
        self.continuation = nil
        lock.unlock()
        continuation?.resume(returning: result)
    }
}

private final class MountRequest: @unchecked Sendable {
    private let lock = NSLock()
    private var requestID: AsyncRequestID?

    func store(_ requestID: AsyncRequestID?) {
        lock.lock()
        self.requestID = requestID
        lock.unlock()
    }

    func cancel() {
        lock.lock()
        let requestID = self.requestID
        lock.unlock()

        if let requestID {
            NetFSMountURLCancel(requestID)
        }
    }
}

struct NetFSMountService: ShareMounting {
    var timeout: TimeInterval = 10

    func mount(_ smbURL: URL) async -> MountAttemptResult {
        await withCheckedContinuation { continuation in
            let completion = MountCompletion(continuation)
            let request = MountRequest()
            let openOptions = NSMutableDictionary()
            openOptions[kNAUIOptionKey as String] = kNAUIOptionNoUI as String

            var requestID: AsyncRequestID?
            let status = NetFSMountURLAsync(
                smbURL as CFURL,
                nil,
                nil,
                nil,
                openOptions as CFMutableDictionary,
                nil,
                &requestID,
                DispatchQueue.global(qos: .utility)
            ) { status, _, mountpoints in
                completion.finish(Self.result(status: status, mountpoints: mountpoints))
            }
            request.store(requestID)

            guard status == 0 else {
                completion.finish(Self.result(status: status, mountpoints: nil))
                return
            }

            DispatchQueue.global(qos: .utility).asyncAfter(deadline: .now() + timeout) {
                request.cancel()
                completion.finish(.timedOut)
            }
        }
    }

    private static func result(status: Int32, mountpoints: CFArray?) -> MountAttemptResult {
        if status == 0 {
            let paths = (mountpoints as? [String]) ?? []
            return .success(paths.map { URL(fileURLWithPath: $0) })
        }

        if isAuthenticationError(status) {
            return .authenticationRequired("Authenticate with Finder, then retry.")
        }

        let description = String(cString: strerror(abs(status)))
        return .failure("Mount failed (\(status)): \(description)")
    }

    private static func isAuthenticationError(_ status: Int32) -> Bool {
        let authenticationErrors: Set<Int32> = [
            EACCES,
            EPERM,
            EAUTH,
            -5_045,
            -5_046,
            -5_999,
            -6_600,
            -6_602,
        ]
        return authenticationErrors.contains(status)
    }
}
