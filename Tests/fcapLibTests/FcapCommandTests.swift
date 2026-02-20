import XCTest

@testable import fcapLib

// MARK: - Cycle 1: ListTarget enum

final class ListTargetTests: XCTestCase {
    func testDisplaysRawValue() {
        XCTAssertEqual(ListTarget(rawValue: "displays"), .displays)
    }

    func testWindowsRawValue() {
        XCTAssertEqual(ListTarget(rawValue: "windows"), .windows)
    }

    func testInvalidRawValueReturnsNil() {
        XCTAssertNil(ListTarget(rawValue: "invalid"))
    }
}

// MARK: - Cycle 2: FcapCommand parse — options + target priority

final class FcapCommandParseTests: XCTestCase {
    func testCountAndEvery() throws {
        let cmd = try FcapCommand.parse(["-n", "5", "-e", "2"])
        XCTAssertEqual(cmd.count, 5)
        XCTAssertEqual(cmd.every, 2)
    }

    func testListDisplays() throws {
        let cmd = try FcapCommand.parse(["-l", "displays"])
        XCTAssertEqual(cmd.list, .displays)
    }

    func testDefaults() throws {
        let cmd = try FcapCommand.parse([])
        XCTAssertNil(cmd.count)
        XCTAssertEqual(cmd.every, 1)
    }

    func testAppAndWindow() throws {
        let cmd = try FcapCommand.parse(["--app", "com.x", "--window", "123"])
        XCTAssertEqual(cmd.app, "com.x")
        XCTAssertEqual(cmd.window, 123)
    }

    func testDisplayOption() throws {
        let cmd = try FcapCommand.parse(["--display", "42"])
        XCTAssertEqual(cmd.display, 42)
    }
}

// MARK: - Cycle 3: validate --every < 1

final class FcapCommandValidateTests: XCTestCase {
    func testEveryZeroThrows() {
        do {
            var cmd = try FcapCommand.parse(["--every", "0"])
            try cmd.validate()
            XCTFail("Expected validation error for --every 0")
        } catch {
            // ArgumentParser wraps ValidationError in CommandError
        }
    }

    // Cycle 4: validate --count < 1
    func testCountZeroThrows() {
        do {
            var cmd = try FcapCommand.parse(["-n", "0"])
            try cmd.validate()
            XCTFail("Expected validation error for --count 0")
        } catch {
            // ArgumentParser wraps ValidationError in CommandError
        }
    }
}
