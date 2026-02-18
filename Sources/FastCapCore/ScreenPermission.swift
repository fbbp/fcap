import CoreGraphics

public enum ScreenPermission: Sendable {
    nonisolated public static func isAuthorized() -> Bool {
        CGPreflightScreenCaptureAccess()
    }
}
