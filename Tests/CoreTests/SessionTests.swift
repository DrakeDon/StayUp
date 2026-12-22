import XCTest
@testable import StayUpCore

final class SessionTests: XCTestCase {
    let id = UUID()
    let battery = Conditions(pluggedIn: false, percent: 20, heat: .normal)

    func testBatteryBoundaryAndMissingReadings() {
        var sample = battery
        let rules = Settings()
        XCTAssertEqual(rules.reason(for: sample), .lowBattery)
        sample.percent = 21
        XCTAssertNil(rules.reason(for: sample))
        sample.percent = nil
        XCTAssertEqual(rules.reason(for: sample), .unknownPower)
        sample.pluggedIn = true
        XCTAssertNil(rules.reason(for: sample))
        sample.pluggedIn = nil
        XCTAssertEqual(rules.reason(for: sample), .unknownPower)
    }

    func testPowerAndHeatPriority() {
        var rules = Settings(powerRequired: true)
        var sample = battery
        XCTAssertEqual(rules.reason(for: sample), .unplugged)
        sample.heat = .serious
        XCTAssertEqual(rules.reason(for: sample), .heat)
        rules.pauseWhenHot = false
        XCTAssertEqual(rules.reason(for: sample), .unplugged)
        sample.heat = .critical
        sample.pluggedIn = true
        XCTAssertEqual(rules.reason(for: sample), .heat)
    }

    func testTimeoutCannotBeRevived() throws {
        var session = try XCTUnwrap(Session(owner: id, settings: Settings(), now: 10))
        XCTAssertNil(session.remaining(at: 10))
        XCTAssertFalse(session.renew(from: UUID(), at: 50))
        XCTAssertFalse(session.expired(at: 99.99))
        XCTAssertFalse(session.renew(from: id, at: 100))
        XCTAssertTrue(session.expired(at: 100))
        XCTAssertTrue(session.expired(at: 9))
    }

    func testTimerDoesNotDriftOrResetWhenEditingSafety() throws {
        var rules = Settings(durationMinutes: 15)
        var session = try XCTUnwrap(Session(owner: id, settings: rules, now: 0))
        rules.powerRequired = true
        for tick in stride(from: 60, through: 840, by: 60) {
            XCTAssertTrue(session.renew(from: id, at: Double(tick), changing: rules))
        }
        XCTAssertEqual(session.remaining(at: 899.1), 1)
        XCTAssertEqual(session.remaining(at: 900), 0)
        XCTAssertFalse(session.renew(from: id, at: 900))
    }

    func testTimerChangeAndInvalidRules() throws {
        var session = try XCTUnwrap(Session(owner: id, settings: Settings(), now: 0))
        XCTAssertFalse(session.renew(from: id, at: 10, changing: Settings(cutoff: -1)))
        XCTAssertEqual(session.lastContact, 0)
        XCTAssertTrue(session.renew(from: id, at: 20, changing: Settings(durationMinutes: 240)))
        XCTAssertEqual(session.remaining(at: 21), 14399)
        XCTAssertNil(Session(owner: id, settings: Settings(durationMinutes: Int.max), now: 1))
    }
}
