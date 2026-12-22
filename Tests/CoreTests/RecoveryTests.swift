import Foundation
import XCTest
@testable import StayUpCore

final class RecoveryTests: XCTestCase {
    let marker = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
    var flag = false
    var fail = false
    var writes = [Bool]()

    override func tearDown() {
        try? FileManager.default.removeItem(at: marker)
    }

    private func makeController() -> PowerControl {
        PowerControl(marker: marker) { arguments in
            if arguments == ["-g"] { return "SleepDisabled \(self.flag ? 1 : 0)" }
            XCTAssertTrue(FileManager.default.fileExists(atPath: self.marker.path))
            XCTAssertEqual(Array(arguments.prefix(2)), ["-a", "disablesleep"])
            let desired = arguments.last == "1"
            self.writes.append(desired)
            if !self.fail { self.flag = desired }
            return ""
        }
    }

    func testOnlyOneControllerCanOwnThePowerFlag() throws {
        let path = marker.path + ".lock"
        defer { try? FileManager.default.removeItem(atPath: path) }
        func control() -> PowerControl {
            PowerControl(marker: marker, lockPath: path) { arguments in
                if arguments == ["-g"] { return "SleepDisabled \(self.flag ? 1 : 0)" }
                self.flag = arguments.last == "1"
                return ""
            }
        }
        let menu = control()
        let secondController = control()
        try menu.apply(awake: true)
        XCTAssertThrowsError(try secondController.apply(awake: false))
        XCTAssertThrowsError(try secondController.apply(awake: true))
        XCTAssertTrue(flag)
        try menu.apply(awake: false)
        try secondController.apply(awake: true)
        try secondController.apply(awake: false)
        XCTAssertFalse(flag)
    }

    func testExistingOverrideNeverClaimedOrRemoved() throws {
        flag = true
        let controller = makeController()
        XCTAssertThrowsError(try controller.apply(awake: true))
        try controller.apply(awake: false)
        XCTAssertTrue(writes.isEmpty)
        XCTAssertTrue(flag)
    }

    func testFreshDaemonRecoversAfterCrash() throws {
        let first = makeController()
        try first.apply(awake: true)
        try first.apply(awake: true)
        XCTAssertTrue(flag)
        let restarted = makeController()
        try restarted.apply(awake: false)
        try restarted.apply(awake: false)
        XCTAssertFalse(flag)
        XCTAssertEqual(writes, [true, false])
        XCTAssertFalse(FileManager.default.fileExists(atPath: marker.path))
    }

    func testRetainsMarkerUntilVerifiedRestore() throws {
        let controller = makeController()
        try controller.apply(awake: true)
        fail = true
        XCTAssertThrowsError(try controller.apply(awake: false))
        XCTAssertTrue(FileManager.default.fileExists(atPath: marker.path))
        fail = false
        try makeController().apply(awake: false)
        XCTAssertFalse(flag)
        XCTAssertEqual(writes, [true, false, false])
    }
}
