import Foundation

protocol ShareProbing {
    func probe(_ mountURL: URL) async -> Bool
}

struct StatShareProbe: ShareProbing {
    let commandRunner: any CommandRunning
    var timeout: TimeInterval = 5

    init(
        commandRunner: any CommandRunning = SystemCommandRunner(),
        timeout: TimeInterval = 5
    ) {
        self.commandRunner = commandRunner
        self.timeout = timeout
    }

    func probe(_ mountURL: URL) async -> Bool {
        let result = await commandRunner.run(
            executable: URL(fileURLWithPath: "/usr/bin/stat"),
            arguments: ["-f", "%d", mountURL.path],
            timeout: timeout
        )
        return !result.timedOut && result.exitCode == 0
    }
}

