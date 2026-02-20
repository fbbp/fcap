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
            // Display mode: window metadata should be nil
            #expect(frame.metadata.windowID == nil)
            #expect(frame.metadata.windowTitle == nil)
            #expect(frame.metadata.bundleID == nil)
            frameCount += 1
        }
        #expect(frameCount == 1)
    }

    @Test(
        "Continuous capture: 3 frames with increasing seq numbers",
        .enabled(if: ProcessInfo.processInfo.environment["FCAP_TCC_TESTS"] != nil)
    )
    func continuousCapture() async throws {
        let config = CaptureConfig(source: .primaryDisplay, frameInterval: 1.0)
        let capturer = try await ScreenCapturer(config: config)
        var seqNumbers: [Int] = []
        for try await frame in await capturer.frames().prefix(3) {
            seqNumbers.append(frame.sequenceNumber)
        }
        #expect(seqNumbers.count == 3)
        // Verify strictly increasing (may have gaps from skipped frames)
        for i in 1..<seqNumbers.count {
            #expect(seqNumbers[i] > seqNumbers[i - 1])
        }
    }

    @Test(
        "autoExcludeTerminal captures without error",
        .enabled(if: ProcessInfo.processInfo.environment["FCAP_TCC_TESTS"] != nil)
    )
    func autoExcludeTerminal() async throws {
        let config = CaptureConfig(
            source: .primaryDisplay,
            frameInterval: 1.0,
            autoExcludeTerminal: true
        )
        let capturer = try await ScreenCapturer(config: config)
        var frameCount = 0
        for try await frame in await capturer.frames().prefix(1) {
            #expect(frame.metadata.width > 0)
            frameCount += 1
        }
        #expect(frameCount == 1)
    }

    @Test(
        "Window mode: captures with windowID metadata",
        .enabled(if: ProcessInfo.processInfo.environment["FCAP_TCC_TESTS"] != nil)
    )
    func windowModeCapture() async throws {
        // Find an on-screen window to capture
        let windows = try await ScreenDiscovery.windows()
        guard let target = windows.first(where: { $0.isOnScreen }) else {
            Issue.record("No on-screen window available for test")
            return
        }

        let config = CaptureConfig(
            source: .window(id: target.id),
            frameInterval: 1.0,
            autoExcludeTerminal: false
        )
        let capturer = try await ScreenCapturer(config: config)
        for try await frame in await capturer.frames().prefix(1) {
            #expect(frame.metadata.width > 0)
            #expect(frame.metadata.height > 0)
            #expect(frame.metadata.windowID == target.id)
        }
    }

    @Test(
        "Application mode: captures Finder with bundleID metadata",
        .enabled(if: ProcessInfo.processInfo.environment["FCAP_TCC_TESTS"] != nil)
    )
    func applicationModeCapture() async throws {
        // Finder is always running on macOS
        let finderBundleID = "com.apple.finder"
        let config = CaptureConfig(
            source: .application(bundleID: finderBundleID),
            frameInterval: 1.0,
            autoExcludeTerminal: false
        )
        let capturer = try await ScreenCapturer(config: config)
        for try await frame in await capturer.frames().prefix(1) {
            #expect(frame.metadata.width > 0)
            #expect(frame.metadata.height > 0)
            #expect(frame.metadata.bundleID == finderBundleID)
            // Application mode: windowID is nil, bundleID is set
            #expect(frame.metadata.windowID == nil)
        }
    }
}
