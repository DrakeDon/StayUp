import Foundation

protocol SleepControl {
    // Must be idempotent. Passing false may only undo a change we own.
    func apply(awake: Bool) throws
}

/// The daemon calls this on a single queue, including on disconnect and expiry.
final class Coordinator {
    private var session: Session?
    private let control: SleepControl
    private var pendingRestore = true

    init(control: SleepControl) { self.control = control }

    func disconnect(_ id: UUID) {
        guard session?.owner == id else { return }
        session = nil
        _ = restore()
    }

    private func restore() -> Report {
        guard pendingRestore else { return Report() }
        do {
            try control.apply(awake: false)
            pendingRestore = false
            return Report()
        } catch {
            return Report(problem: "Sleep restoration failed. Retrying automatically.")
        }
    }

    func handle(_ request: Request, from id: UUID, now: TimeInterval, sample: Conditions) -> Report {
        if session?.expired(at: now) == true { session = nil }
        if session == nil, let issue = restore().problem { return Report(problem: issue) }
        if let session, session.owner != id {
            return Report(problem: "StayUp is active in another session.")
        }
        switch request.command {
        case .start:
            guard session == nil, let new = Session(owner: id, settings: request.settings, now: now) else {
                return Report(problem: "Cannot start this session.")
            }
            session = new
        case .stop:
            session = nil
        case .refresh, .configure:
            let changes = request.command == .configure ? request.settings : nil
            if session != nil, session?.renew(from: id, at: now, changing: changes) != true {
                return Report(problem: "Invalid session settings.")
            }
        }
        return tick(now: now, sample: sample)
    }

    @discardableResult
    func tick(now: TimeInterval, sample: @autoclosure () -> Conditions) -> Report {
        guard let current = session, !current.expired(at: now) else {
            session = nil
            return restore()
        }
        let pause = current.settings.reason(for: sample())
        do {
            pendingRestore = true
            try control.apply(awake: pause == nil)
            pendingRestore = pause == nil
            return Report(running: true, paused: pause, remaining: current.remaining(at: now))
        } catch {
            session = nil
            let recovery = restore()
            return Report(problem: recovery.problem ?? error.localizedDescription)
        }
    }
}
