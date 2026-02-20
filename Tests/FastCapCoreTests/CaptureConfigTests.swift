import CoreGraphics
import Testing

@testable import FastCapCore

@Suite("CaptureConfig and CaptureSource")
struct CaptureConfigTests {

    // MARK: - CaptureConfig defaults

    @Test("Default init values")
    func defaultInit() {
        let config = CaptureConfig()

        #expect(config.source == .primaryDisplay)
        #expect(config.frameInterval == 1.0)
        #expect(config.excludeBundleIDs.isEmpty)
        #expect(config.autoExcludeTerminal == true)
    }

    // MARK: - CaptureConfig custom

    @Test("Custom init with all parameters")
    func customInit() {
        let config = CaptureConfig(
            source: .window(id: 999),
            frameInterval: 5.0,
            excludeBundleIDs: ["com.example.app"],
            autoExcludeTerminal: false
        )

        #expect(config.source == .window(id: 999))
        #expect(config.frameInterval == 5.0)
        #expect(config.excludeBundleIDs == ["com.example.app"])
        #expect(config.autoExcludeTerminal == false)
    }

    // MARK: - CaptureConfig Equatable

    @Test("Equatable — same values")
    func equatable() {
        let a = CaptureConfig(source: .primaryDisplay, frameInterval: 2.0)
        let b = CaptureConfig(source: .primaryDisplay, frameInterval: 2.0)
        #expect(a == b)
    }

    @Test("Equatable — different values")
    func notEqual() {
        let a = CaptureConfig(source: .primaryDisplay, frameInterval: 1.0)
        let b = CaptureConfig(source: .primaryDisplay, frameInterval: 2.0)
        #expect(a != b)
    }

    // MARK: - CaptureSource

    @Test("CaptureSource.primaryDisplay")
    func primaryDisplay() {
        let source = CaptureSource.primaryDisplay
        #expect(source == .primaryDisplay)
    }

    @Test("CaptureSource.display")
    func displaySource() {
        let source = CaptureSource.display(id: 1)
        #expect(source == .display(id: 1))
        #expect(source != .display(id: 2))
    }

    @Test("CaptureSource.window")
    func windowSource() {
        let source = CaptureSource.window(id: 42)
        #expect(source == .window(id: 42))
        #expect(source != .primaryDisplay)
    }

    @Test("CaptureSource.application")
    func applicationSource() {
        let source = CaptureSource.application(bundleID: "com.apple.Safari")
        #expect(source == .application(bundleID: "com.apple.Safari"))
        #expect(source != .application(bundleID: "com.apple.Finder"))
    }

    @Test("CaptureSource — different cases are not equal")
    func differentCases() {
        #expect(CaptureSource.primaryDisplay != .display(id: 1))
        #expect(CaptureSource.window(id: 1) != .display(id: 1))
    }

    // MARK: - Sub-second frameInterval

    @Test("Sub-second frameInterval does not crash")
    func subSecondInterval() {
        let config = CaptureConfig(frameInterval: 0.5)
        #expect(config.frameInterval == 0.5)
    }
}
