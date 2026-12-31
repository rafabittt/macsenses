import XCTest
@testable import MacSensesCore

final class SensorRetryTests: XCTestCase {
    func testRecoveryAfterWake() {
        var retry = SensorRetry()
        var attempts = [Int]()
        for second in 0...3 {
            let started = retry.update(requested: true, now: Double(second)) {
                attempts.append(second)
                return second == 3
            }
            XCTAssertEqual(started, second == 3)
        }
        XCTAssertEqual(attempts, [0, 1, 3])
        XCTAssertTrue(retry.update(requested: true, now: 3.1) { true })
    }

    func testPauseCancelsRetryAndWakeStartsImmediately() {
        var retry = SensorRetry()
        XCTAssertFalse(retry.update(requested: true, now: 0) { false })
        XCTAssertFalse(retry.update(requested: false, now: 0.1) {
            XCTFail("Sensor started while paused")
            return true
        })
        XCTAssertTrue(retry.update(requested: true, now: 0.2) { true })
    }

    func testPersistentFailureLimitsPolling() {
        var retry = SensorRetry()
        var attempts = [Int]()
        for second in 0...91 {
            XCTAssertFalse(retry.update(requested: true, now: Double(second)) {
                attempts.append(second)
                return false
            })
        }
        XCTAssertEqual(attempts, [0, 1, 3, 7, 15, 31, 61, 91])
    }
}
