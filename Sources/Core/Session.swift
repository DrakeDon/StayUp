import Foundation

struct Conditions: Equatable {
    var pluggedIn: Bool?
    var percent: Int?
    var heat: Heat

    enum Heat { case normal, warm, serious, critical }
}

enum Pause: String, Codable {
    case heat, unplugged, lowBattery, unknownPower
}

struct Settings: Codable, Equatable {
    var durationMinutes = 0
    var powerRequired = false
    var pauseWhenHot = true
    var cutoff = 20

    static let timers = [0, 15, 30, 45, 60, 90, 120, 180, 240]
    static let thresholds = [5, 10, 15, 20, 25, 30, 40, 50]

    var valid: Bool {
        Self.timers.contains(durationMinutes) && Self.thresholds.contains(cutoff)
    }

    func reason(for sample: Conditions) -> Pause? {
        if sample.heat == .critical || (pauseWhenHot && sample.heat == .serious) {
            return .heat
        }
        guard let ac = sample.pluggedIn else { return .unknownPower }
        if ac { return nil }
        if powerRequired { return .unplugged }
        guard let level = sample.percent, (0...100).contains(level) else { return .unknownPower }
        return level <= cutoff ? .lowBattery : nil
    }
}

// Only an explicit start can create a session. A stale heartbeat can never restart it.
struct Session {
    static let timeout: TimeInterval = 90
    let owner: UUID
    private(set) var settings: Settings
    private(set) var lastContact: TimeInterval
    private(set) var deadline: TimeInterval?

    init?(owner: UUID, settings: Settings, now: TimeInterval) {
        guard settings.valid else { return nil }
        self.owner = owner
        self.settings = settings
        lastContact = now
        deadline = Self.end(settings, now)
    }

    private static func end(_ rules: Settings, _ now: TimeInterval) -> TimeInterval? {
        rules.durationMinutes == 0 ? nil : now + Double(rules.durationMinutes * 60)
    }

    func expired(at now: TimeInterval) -> Bool {
        now < lastContact || now - lastContact >= Self.timeout || now >= (deadline ?? .infinity)
    }

    mutating func renew(from id: UUID, at now: TimeInterval, changing rules: Settings? = nil) -> Bool {
        guard id == owner, !expired(at: now) else { return false }
        if let rules {
            guard rules.valid else { return false }
            if rules.durationMinutes != settings.durationMinutes { deadline = Self.end(rules, now) }
            settings = rules
        }
        lastContact = now
        return true
    }

    func remaining(at now: TimeInterval) -> Int? {
        deadline.map { max(0, Int(ceil($0 - now))) }
    }
}

enum Command: String, Codable { case start, refresh, configure, stop }

struct Request: Codable {
    let command: Command
    let settings: Settings
}

struct Report: Codable {
    var running = false
    var paused: Pause?
    var remaining: Int?
    var problem: String?
}
