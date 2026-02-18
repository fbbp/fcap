import CoreGraphics
import Foundation

public struct CaptureConfig: Sendable, Equatable {
    public let source: CaptureSource
    public let frameInterval: TimeInterval
    public let excludeBundleIDs: Set<String>
    public let autoExcludeTerminal: Bool

    public init(
        source: CaptureSource = .primaryDisplay,
        frameInterval: TimeInterval = 1.0,
        excludeBundleIDs: Set<String> = [],
        autoExcludeTerminal: Bool = true
    ) {
        precondition(frameInterval > 0, "frameInterval must be positive")
        self.source = source
        self.frameInterval = frameInterval
        self.excludeBundleIDs = excludeBundleIDs
        self.autoExcludeTerminal = autoExcludeTerminal
    }
}

public enum CaptureSource: Sendable, Equatable {
    case primaryDisplay
    case display(id: CGDirectDisplayID)
    case window(id: CGWindowID)
    case application(bundleID: String)
}
