import Foundation
import Testing

extension E2ETests {
    @Suite("Happy Path Tests", .serialized)
    struct HappyPathTests {

        // MARK: - Capture Tests (H1-H4)

        @Test(
            "H1: single frame text format",
            .enabled(if: ProcessInfo.processInfo.environment["FCAP_TCC_TESTS"] != nil)
        )
        func testSingleFrameText() throws {
            let result = try ProcessRunner.run(["-n", "1"])
            #expect(result.exitCode == 0)
            let lines = result.stdout.components(separatedBy: "\n")
            let header = lines.first ?? ""
            #expect(header.hasPrefix("@frame seq=1 t="))
            #expect(header.contains(try Regex(#"\d+x\d+"#)))
        }

        @Test(
            "H2: single frame JSON format",
            .enabled(if: ProcessInfo.processInfo.environment["FCAP_TCC_TESTS"] != nil)
        )
        func testSingleFrameJSON() throws {
            let result = try ProcessRunner.run(["-n", "1", "--json"])
            #expect(result.exitCode == 0)
            let obj = try parseJSONObject(result.stdout)
            #expect(obj["type"] as? String == "frame")
            #expect(obj["seq"] as? Int != nil)
            let meta = obj["meta"] as? [String: Any]
            #expect(meta != nil)
            #expect(meta?["w"] as? Int ?? 0 > 0)
            #expect(meta?["h"] as? Int ?? 0 > 0)
            #expect(obj["content"] is [[String: Any]])
        }

        @Test(
            "H3: single frame text verbose",
            .enabled(if: ProcessInfo.processInfo.environment["FCAP_TCC_TESTS"] != nil)
        )
        func testSingleFrameTextVerbose() throws {
            let result = try ProcessRunner.run(["-n", "1", "--verbose"])
            #expect(result.exitCode == 0)
            let lines = result.stdout.components(separatedBy: "\n")
            let header = lines.first ?? ""
            #expect(header.contains("scale="))
            // Content lines (if present) have [x,y,w,h] pattern — 4 integers
            let contentLines = lines.dropFirst().filter { !$0.isEmpty }
            for line in contentLines {
                #expect(line.contains(try Regex(#"^\[\d+,\d+,\d+,\d+\]"#)))
            }
        }

        @Test(
            "H4: single frame text-only",
            .enabled(if: ProcessInfo.processInfo.environment["FCAP_TCC_TESTS"] != nil)
        )
        func testSingleFrameTextOnly() throws {
            let result = try ProcessRunner.run(["-n", "1", "--text-only"])
            #expect(result.exitCode == 0)
            let lines = result.stdout.components(separatedBy: "\n")
            let header = lines.first ?? ""
            #expect(header.hasPrefix("@frame seq=1 t="))
            // text-only: no cursor in header
            #expect(!header.contains("cursor="))
            // No coordinate prefix or tabs in content lines
            let contentLines = lines.dropFirst().filter { !$0.isEmpty }
            for line in contentLines {
                #expect(!line.hasPrefix("["))
                #expect(!line.contains("\t"))
            }
        }

        // MARK: - Discovery Tests (H5-H8)

        @Test(
            "H5: discovery displays text",
            .enabled(if: ProcessInfo.processInfo.environment["FCAP_TCC_TESTS"] != nil)
        )
        func testDiscoveryDisplaysText() throws {
            let result = try ProcessRunner.run(["-l", "displays"])
            #expect(result.exitCode == 0)
            let lines = result.stdout.components(separatedBy: "\n").filter { !$0.isEmpty }
            #expect(lines.first == "@displays")
            // At least one display line after header
            #expect(lines.count >= 2)
            // One line contains "main" suffix
            #expect(lines.contains { $0.hasSuffix("main") })
            // Display lines match pattern: <id> <w>x<h> scale=<n>
            let displayLines = Array(lines.dropFirst())
            for line in displayLines {
                #expect(line.contains(try Regex(#"\d+ \d+x\d+ scale="#)))
            }
        }

        @Test(
            "H6: discovery displays JSON",
            .enabled(if: ProcessInfo.processInfo.environment["FCAP_TCC_TESTS"] != nil)
        )
        func testDiscoveryDisplaysJSON() throws {
            let result = try ProcessRunner.run(["-l", "displays", "--json"])
            #expect(result.exitCode == 0)
            let arr = try parseJSONArray(result.stdout)
            #expect(!arr.isEmpty)
            let first = arr[0]
            #expect(first["id"] != nil)
            #expect(first["w"] as? Int ?? 0 > 0)
            #expect(first["h"] as? Int ?? 0 > 0)
            #expect(first["scale"] != nil)
            // Exactly one main display
            let mainCount = arr.filter { $0["main"] as? Bool == true }.count
            #expect(mainCount == 1)
        }

        @Test(
            "H7: discovery windows text",
            .enabled(if: ProcessInfo.processInfo.environment["FCAP_TCC_TESTS"] != nil)
        )
        func testDiscoveryWindowsText() throws {
            let result = try ProcessRunner.run(["-l", "windows"])
            #expect(result.exitCode == 0)
            let lines = result.stdout.components(separatedBy: "\n").filter { !$0.isEmpty }
            #expect(lines.first == "@windows")
            #expect(lines.count >= 2)
            let windowLines = Array(lines.dropFirst())
            for line in windowLines {
                // Lines contain quoted title
                #expect(line.contains(try Regex(#""[^"]*""#)))
                // Lines contain display=<N>
                #expect(line.contains(try Regex(#"display=\d+"#)))
            }
        }

        @Test(
            "H8: discovery windows JSON",
            .enabled(if: ProcessInfo.processInfo.environment["FCAP_TCC_TESTS"] != nil)
        )
        func testDiscoveryWindowsJSON() throws {
            let result = try ProcessRunner.run(["-l", "windows", "--json"])
            #expect(result.exitCode == 0)
            let arr = try parseJSONArray(result.stdout)
            #expect(!arr.isEmpty)
            let first = arr[0]
            #expect(first["id"] as? Int != nil)
            #expect(first["displayID"] as? Int != nil)
            // Optional fields: if present, correct type
            if let title = first["title"] {
                #expect(title is String)
            }
            if let bundleID = first["bundleID"] {
                #expect(bundleID is String)
            }
        }
    }
}
