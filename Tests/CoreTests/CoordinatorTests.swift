import XCTest
@testable import StayUpCore

private final class FakeControl: SleepControl {
    var awake = false
    var failRestore = false
    var failStart = false
    func apply(awake: Bool) throws {
        if !awake && failRestore { throw CocoaError(.fileWriteUnknown) }
        self.awake = awake
        if awake && failStart { throw CocoaError(.fileWriteUnknown) }
    }
}

final class CoordinatorTests: XCTestCase {
    private let control = FakeControl()
    private lazy var service = Coordinator(control: control)
    let id = UUID()
    let safe = Conditions(pluggedIn: true, percent: 10, heat: .normal)
    let start = Request(command: .start, settings: Settings(durationMinutes: 15))

    func testPauseResumeAndExpiryWithoutClient() {
        XCTAssertTrue(service.handle(start, from: id, now: 0, sample: safe).running)
        XCTAssertTrue(control.awake)
        var battery = safe
        battery.pluggedIn = false
        XCTAssertEqual(service.tick(now: 30, sample: battery).paused, .lowBattery)
        XCTAssertFalse(control.awake)
        XCTAssertEqual(service.tick(now: 60, sample: safe).remaining, 840)
        XCTAssertTrue(control.awake)
        XCTAssertFalse(service.tick(now: 90, sample: safe).running)
        XCTAssertFalse(control.awake)
        let refresh = Request(command: .refresh, settings: Settings())
        XCTAssertFalse(service.handle(refresh, from: id, now: 91, sample: safe).running)
    }

    func testForeignStopCannotReleaseOwner() {
        _ = service.handle(start, from: id, now: 0, sample: safe)
        let stop = Request(command: .stop, settings: Settings())
        XCTAssertNotNil(service.handle(stop, from: UUID(), now: 1, sample: safe).problem)
        service.disconnect(UUID())
        XCTAssertTrue(control.awake)
        service.disconnect(id)
        XCTAssertFalse(control.awake)
    }

    func testStartupRecoveryAndRetryOnFailedStop() {
        control.awake = true
        service.tick(now: 0, sample: safe)
        XCTAssertFalse(control.awake)
        _ = service.handle(start, from: id, now: 1, sample: safe)
        control.failRestore = true
        service.disconnect(id)
        XCTAssertNotNil(service.handle(start, from: id, now: 2, sample: safe).problem)
        control.failRestore = false
        service.tick(now: 3, sample: safe)
        XCTAssertFalse(control.awake)
    }

    func testPartialWriteRollsBack() {
        control.failStart = true
        XCTAssertNotNil(service.handle(start, from: id, now: 0, sample: safe).problem)
        XCTAssertFalse(control.awake)
    }
}
