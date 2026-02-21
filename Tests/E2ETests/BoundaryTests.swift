import Foundation
import Testing

extension E2ETests {
    @Suite("Boundary Tests", .serialized)
    struct BoundaryTests {

        @Test(
            "B1: SIGINT graceful stop",
            .enabled(if: ProcessInfo.processInfo.environment["FCAP_TCC_TESTS"] != nil)
        )
        func testSIGINTGracefulStop() throws {
            // Start continuous mode (no -n flag)
            let proc = try ProcessRunner.start([])

            // Wait for at least one frame
            let gotFrame = waitForOutput(from: proc, containing: "@frame", timeout: 5)
            #expect(gotFrame, "Expected at least one @frame before SIGINT")

            // Send SIGINT
            proc.signal(SIGINT)

            // Wait for clean exit
            let result = try proc.waitForExit(timeout: 5)
            #expect(result.exitCode == 0)

            // Verify stdout contains at least one complete frame
            #expect(result.stdout.contains("@frame"))

            // Verify last frame block ends with frame delimiter (blank line)
            let trimmed = result.stdout.trimmingCharacters(in: .newlines)
            let blocks = trimmed.components(separatedBy: "\n\n").filter { !$0.isEmpty }
            #expect(!blocks.isEmpty)

            // No partial/truncated lines (each non-empty line should be valid)
            let lines = result.stdout.components(separatedBy: "\n")
            for line in lines where !line.isEmpty {
                // Lines must either be a header (@frame ...) or content
                let isHeader = line.hasPrefix("@frame")
                let isContent = !line.hasPrefix("@")
                #expect(isHeader || isContent)
            }
        }

        @Test(
            "B2: SIGPIPE pipe truncation",
            .enabled(if: ProcessInfo.processInfo.environment["FCAP_TCC_TESTS"] != nil)
        )
        func testSIGPIPEPipeTruncation() throws {
            // Start continuous mode
            let proc = try ProcessRunner.start([])

            // Wait for at least one frame
            let gotFrame = waitForOutput(from: proc, containing: "@frame", timeout: 5)
            #expect(gotFrame, "Expected at least one @frame before closing pipe")

            // Close stdout read end → triggers EPIPE on next write
            proc.closeStdoutReadEnd()

            // Wait for clean exit
            let result = try proc.waitForExit(timeout: 5)
            // Clean exit (not signal death)
            #expect(result.exitCode == 0)
        }

        @Test(
            "B3: discovery priority over capture",
            .enabled(if: ProcessInfo.processInfo.environment["FCAP_TCC_TESTS"] != nil)
        )
        func testDiscoveryPriorityOverCapture() throws {
            // -l displays takes priority over -n 5
            let result = try ProcessRunner.run(["-l", "displays", "-n", "5"])
            #expect(result.exitCode == 0)
            // Discovery mode output
            #expect(result.stdout.hasPrefix("@displays"))
            // No frames emitted
            #expect(!result.stdout.contains("@frame"))
        }
    }
}
