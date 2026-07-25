import Foundation

struct CommandResult: Equatable, Sendable {
    let exitCode: Int32
    let timedOut: Bool
    let errorText: String?
}

protocol CommandRunning {
    func run(executable: URL, arguments: [String], timeout: TimeInterval) async -> CommandResult
}

private final class CommandCompletion: @unchecked Sendable {
    private let lock = NSLock()
    private var continuation: CheckedContinuation<CommandResult, Never>?

    init(_ continuation: CheckedContinuation<CommandResult, Never>) {
        self.continuation = continuation
    }

    func finish(_ result: CommandResult) {
        lock.lock()
        let continuation = self.continuation
        self.continuation = nil
        lock.unlock()
        continuation?.resume(returning: result)
    }
}

struct SystemCommandRunner: CommandRunning {
    func run(
        executable: URL,
        arguments: [String],
        timeout: TimeInterval
    ) async -> CommandResult {
        await withCheckedContinuation { continuation in
            let completion = CommandCompletion(continuation)
            let process = Process()
            let errorPipe = Pipe()

            process.executableURL = executable
            process.arguments = arguments
            process.standardOutput = FileHandle.nullDevice
            process.standardError = errorPipe
            process.terminationHandler = { process in
                let errorData = try? errorPipe.fileHandleForReading.readToEnd()
                let errorText = errorData
                    .flatMap { String(data: $0, encoding: .utf8) }?
                    .trimmingCharacters(in: .whitespacesAndNewlines)

                completion.finish(
                    CommandResult(
                        exitCode: process.terminationStatus,
                        timedOut: false,
                        errorText: errorText?.isEmpty == false ? errorText : nil
                    )
                )
            }

            do {
                try process.run()
            } catch {
                completion.finish(
                    CommandResult(
                        exitCode: -1,
                        timedOut: false,
                        errorText: error.localizedDescription
                    )
                )
                return
            }

            DispatchQueue.global(qos: .utility).asyncAfter(deadline: .now() + timeout) {
                guard process.isRunning else { return }
                completion.finish(
                    CommandResult(
                        exitCode: -1,
                        timedOut: true,
                        errorText: "The operation timed out."
                    )
                )
                process.terminate()
            }
        }
    }
}

