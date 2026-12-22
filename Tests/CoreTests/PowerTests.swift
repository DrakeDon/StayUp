import XCTest
@testable import StayUpCore

final class PowerTests: XCTestCase {
    func testPowerFlag() throws {
        XCTAssertTrue(try PowerFlag.parse(" SleepDisabled\t\t1\n sleep 0"))
        XCTAssertFalse(try PowerFlag.parse(" SleepDisabled  0\n"))
        XCTAssertFalse(try PowerFlag.parse("System-wide power settings:\nCurrently in use:\n sleep 1"))
        XCTAssertThrowsError(try PowerFlag.parse("SleepDisabled unknown"))
        XCTAssertThrowsError(try PowerFlag.parse(""))
    }
}
