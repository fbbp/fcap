import FastCapCore
import Testing

@testable import CaptureKit

@Suite("CaptureKit Module")
struct CaptureKitModuleTests {

    @Test("ScreenDiscovery is accessible from CaptureKit")
    func screenDiscoveryAccessible() {
        // ScreenDiscovery is a public enum in CaptureKit (re-exported from FastCapCore types).
        // Verifies the file move preserved public API.
        _ = ScreenDiscovery.self
    }

    @Test("ScreenCapturer is accessible from CaptureKit")
    func screenCapturerAccessible() {
        // ScreenCapturer is a public actor in CaptureKit.
        _ = ScreenCapturer.self
    }
}
