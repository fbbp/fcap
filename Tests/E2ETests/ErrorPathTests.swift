import Foundation
import Testing

extension E2ETests {
    @Suite("Error Path Tests", .serialized)
    struct ErrorPathTests {

        @Test(
            "E1-text: error display not found (text format)",
            .enabled(if: ProcessInfo.processInfo.environment["FCAP_TCC_TESTS"] != nil)
        )
        func testErrorDisplayNotFoundText() throws {
            let result = try ProcessRunner.run(["-n", "1", "--display", "99999"])
            #expect(result.exitCode == 1)
            #expect(result.stdout.contains("@error"))
            #expect(result.stdout.contains("code=display_not_found"))
            #expect(result.stdout.contains("msg="))
        }

        @Test(
            "E1-json: error display not found (JSON format)",
            .enabled(if: ProcessInfo.processInfo.environment["FCAP_TCC_TESTS"] != nil)
        )
        func testErrorDisplayNotFoundJSON() throws {
            let result = try ProcessRunner.run(["-n", "1", "--display", "99999", "--json"])
            #expect(result.exitCode == 1)
            let obj = try parseJSONObject(result.stdout)
            #expect(obj["type"] as? String == "error")
            #expect(obj["code"] as? String == "display_not_found")
            #expect(obj["message"] as? String != nil)
            #expect(obj["fix"] as? String != nil)
        }

        @Test(
            "E2: error window not found",
            .enabled(if: ProcessInfo.processInfo.environment["FCAP_TCC_TESTS"] != nil)
        )
        func testErrorWindowNotFound() throws {
            let result = try ProcessRunner.run(["-n", "1", "--window", "99999"])
            #expect(result.exitCode == 1)
            #expect(result.stdout.contains("code=window_not_found"))
        }

        @Test(
            "E3: error application not found",
            .enabled(if: ProcessInfo.processInfo.environment["FCAP_TCC_TESTS"] != nil)
        )
        func testErrorApplicationNotFound() throws {
            let result = try ProcessRunner.run(["-n", "1", "--app", "com.nonexistent.zzz"])
            #expect(result.exitCode == 1)
            #expect(result.stdout.contains("code=application_not_found"))
        }

        @Test("E4: error invalid flags (no TCC gate)")
        func testErrorInvalidFlags() throws {
            let result = try ProcessRunner.run(["--text-only", "--verbose"])
            // ArgumentParser validation error → exit code 64 (EX_USAGE)
            #expect(result.exitCode == 64)
            #expect(!result.stderr.isEmpty)
            #expect(result.stdout.isEmpty)
        }
    }
}
