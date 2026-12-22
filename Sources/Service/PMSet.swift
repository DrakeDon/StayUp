import Foundation

extension PowerControl {
    convenience init(recoveryFile: String = "/var/db/com.drakedon.StayUp.restore") {
        self.init(marker: URL(fileURLWithPath: recoveryFile),
                  lockPath: "/var/db/com.drakedon.StayUp.power.lock",
                  pmset: Self.run)
    }

    private static func run(_ arguments: [String]) throws -> String {
        let task = Process()
        task.executableURL = URL(fileURLWithPath: "/usr/bin/pmset")
        task.arguments = arguments
        task.environment = ["LC_ALL": "C", "PATH": "/usr/bin:/bin"]
        let pipe = Pipe()
        task.standardOutput = pipe
        task.standardError = FileHandle.nullDevice
        let ended = DispatchSemaphore(value: 0)
        task.terminationHandler = { _ in ended.signal() }
        try task.run()
        if ended.wait(timeout: .now() + 4) == .timedOut {
            if task.isRunning { task.terminate() }
            if ended.wait(timeout: .now() + 1) == .timedOut, task.isRunning {
                kill(task.processIdentifier, SIGKILL)
            }
            throw PowerIssue.command
        }
        guard task.terminationStatus == 0 else { throw PowerIssue.command }
        return String(decoding: pipe.fileHandleForReading.readDataToEndOfFile(), as: UTF8.self)
    }

}
