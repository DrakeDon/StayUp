import Foundation

final class PowerControl: SleepControl {
    // pmset writes persistent preferences. Keep evidence across helper crashes and reboots.
    private let marker: URL
    private let pmset: ([String]) throws -> String
    private var applied = false
    private let lockPath: String?
    private var descriptor: Int32 = -1

    init(marker: URL, lockPath: String? = nil, pmset: @escaping ([String]) throws -> String) {
        self.marker = marker
        self.lockPath = lockPath
        self.pmset = pmset
    }

    deinit { unlock() }

    private func unlock() {
        if descriptor >= 0 {
            close(descriptor)
            descriptor = -1
        }
    }

    // Both editions compete for the same machine-wide setting. Hold this lock
    // until verified restoration or process exit, including across write errors.
    private func takeOwnership() throws {
        guard let lockPath, descriptor < 0 else { return }
        let fd = open(lockPath, O_RDWR | O_CREAT | O_NOFOLLOW | O_CLOEXEC, 0o600)
        guard fd >= 0 else { throw PowerIssue.command }
        guard flock(fd, LOCK_EX | LOCK_NB) == 0 else {
            close(fd)
            throw PowerIssue.busy
        }
        descriptor = fd
    }

    func apply(awake: Bool) throws {
        if awake && applied { return }
        if !awake && !applied && !FileManager.default.fileExists(atPath: marker.path) {
            unlock()
            return
        }
        try takeOwnership()
        defer {
            if !applied && !FileManager.default.fileExists(atPath: marker.path) { unlock() }
        }
        if awake {
            guard try !PowerFlag.parse(pmset(["-g"])) else { throw PowerIssue.busy }
            try Data("restore sleep\n".utf8).write(to: marker, options: .atomic)
        }
        _ = try pmset(["-a", "disablesleep", awake ? "1" : "0"])
        guard try PowerFlag.parse(pmset(["-g"])) == awake else { throw PowerIssue.unknown }
        if !awake && FileManager.default.fileExists(atPath: marker.path) {
            try FileManager.default.removeItem(at: marker)
        }
        applied = awake
    }
}
