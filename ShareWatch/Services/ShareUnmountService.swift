import Foundation

enum UnmountAttemptResult: Equatable, Sendable {
    case success
    case busy(String)
}

protocol ShareUnmounting {
    func unmount(_ mountURL: URL) async -> UnmountAttemptResult
}

struct GracefulShareUnmounter: ShareUnmounting {
    let commandRunner: any CommandRunning
    var timeout: TimeInterval = 10

    init(
        commandRunner: any CommandRunning = SystemCommandRunner(),
        timeout: TimeInterval = 10
    ) {
        self.commandRunner = commandRunner
        self.timeout = timeout
    }

    func unmount(_ mountURL: URL) async -> UnmountAttemptResult {
        let result = await commandRunner.run(
            executable: URL(fileURLWithPath: "/sbin/umount"),
            arguments: [mountURL.path],
            timeout: timeout
        )

        if result.exitCode == 0, !result.timedOut {
            return .success
        }

        return .busy(result.errorText ?? "The share is busy and was not unmounted.")
    }
}

