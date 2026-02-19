import Foundation
import Testing

@testable import FastCapCore

@Suite("Local Capture Tests")
struct LocalCaptureTests {

    @Test(
        "ScreenDiscovery.displays returns at least one display",
        .enabled(if: ProcessInfo.processInfo.environment["FCAP_TCC_TESTS"] != nil)
    )
    func discoveryDisplays() async throws {
        let displays = try await ScreenDiscovery.displays()
        #expect(!displays.isEmpty)
        let main = displays.first { $0.isMain }
        #expect(main != nil)
        if let main {
            #expect(main.width > 0)
            #expect(main.height > 0)
            #expect(main.scale > 0)
        }
    }

    @Test(
        "ScreenDiscovery.windows returns results",
        .enabled(if: ProcessInfo.processInfo.environment["FCAP_TCC_TESTS"] != nil)
    )
    func discoveryWindows() async throws {
        let windows = try await ScreenDiscovery.windows()
        #expect(!windows.isEmpty)
    }

    @Test(
        "ScreenCapturer captures one frame from primary display",
        .enabled(if: ProcessInfo.processInfo.environment["FCAP_TCC_TESTS"] != nil)
    )
    func captureOneFrame() async throws {
        let config = CaptureConfig(source: .primaryDisplay, frameInterval: 1.0)
        let capturer = try await ScreenCapturer(config: config)
        var frameCount = 0
        for try await frame in await capturer.frames().prefix(1) {
            #expect(frame.metadata.width > 0)
            #expect(frame.metadata.height > 0)
            #expect(frame.metadata.scale > 0)
            #expect(frame.sequenceNumber >= 1)
            frameCount += 1
        }
        #expect(frameCount == 1)
    }
}
