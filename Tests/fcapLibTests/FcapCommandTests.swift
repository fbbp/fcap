import Testing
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
        // parse() calls validate() internally — the whole pipeline should throw
        XCTAssertThrowsError(try FcapCommand.parse(["--every", "0"]))
    }

    // Cycle 4: validate --count < 1
    func testCountZeroThrows() {
        // parse() calls validate() internally — the whole pipeline should throw
        XCTAssertThrowsError(try FcapCommand.parse(["-n", "0"]))
    }
}

// MARK: - Output format flags (Swift Testing)

@Suite("FcapCommand output format flags")
struct FcapCommandFlagTests {
    @Test("--json flag sets json=true")
    func jsonFlag() throws {
        let cmd = try FcapCommand.parse(["--json"])
        #expect(cmd.json == true)
    }

    @Test("--verbose flag sets verbose=true")
    func verboseFlag() throws {
        let cmd = try FcapCommand.parse(["--verbose"])
        #expect(cmd.verbose == true)
    }

    @Test("--text-only flag sets textOnly=true")
    func textOnlyFlag() throws {
        let cmd = try FcapCommand.parse(["--text-only"])
        #expect(cmd.textOnly == true)
    }

    @Test("--all flag sets all=true")
    func allFlag() throws {
        let cmd = try FcapCommand.parse(["--all"])
        #expect(cmd.all == true)
    }

    @Test("--text-only --verbose throws ValidationError")
    func textOnlyWithVerboseThrows() {
        #expect(throws: (any Error).self) {
            try FcapCommand.parse(["--text-only", "--verbose"])
        }
    }

    @Test("--text-only --json throws ValidationError")
    func textOnlyWithJsonThrows() {
        #expect(throws: (any Error).self) {
            try FcapCommand.parse(["--text-only", "--json"])
        }
    }

    @Test("--text-only --json --verbose throws ValidationError")
    func textOnlyWithJsonAndVerboseThrows() {
        #expect(throws: (any Error).self) {
            try FcapCommand.parse(["--text-only", "--json", "--verbose"])
        }
    }
}

// MARK: - Cycle 58-1: resolvedOutputFormat

@Suite("FcapCommand resolvedOutputFormat")
struct FcapCommandResolvedFormatTests {
    @Test("resolvedOutputFormat defaults to .text")
    func defaultFormat() throws {
        let cmd = try FcapCommand.parse([])
        #expect(cmd.resolvedOutputFormat == .text)
    }

    @Test("resolvedOutputFormat with --json returns .json")
    func jsonFormat() throws {
        let cmd = try FcapCommand.parse(["--json"])
        #expect(cmd.resolvedOutputFormat == .json)
    }

    @Test("resolvedOutputFormat with --verbose returns .textVerbose")
    func verboseFormat() throws {
        let cmd = try FcapCommand.parse(["--verbose"])
        #expect(cmd.resolvedOutputFormat == .textVerbose)
    }

    @Test("resolvedOutputFormat with --json --verbose returns .jsonVerbose")
    func jsonVerboseFormat() throws {
        let cmd = try FcapCommand.parse(["--json", "--verbose"])
        #expect(cmd.resolvedOutputFormat == .jsonVerbose)
    }

    @Test("resolvedOutputFormat with --text-only returns .textOnly")
    func textOnlyFormat() throws {
        let cmd = try FcapCommand.parse(["--text-only"])
        #expect(cmd.resolvedOutputFormat == .textOnly)
    }
}
