import CoreGraphics
import FastCapCore
import ScreenCaptureKit

public enum ScreenDiscovery {

    public static func displays() async throws -> [DisplayInfo] {
        let content: SCShareableContent
        do {
            content = try await SCShareableContent.excludingDesktopWindows(
                false, onScreenWindowsOnly: false
            )
        } catch {
            throw mapError(error)
        }

        return content.displays.map { display in
            let id = display.displayID
            return DisplayInfo(
                id: id,
                width: display.width,
                height: display.height,
                scale: Double(CGDisplayPixelsWide(id)) / Double(display.width),
                isMain: CGDisplayIsMain(id) != 0
            )
        }
    }

    public static func windows() async throws -> [WindowInfo] {
        let content: SCShareableContent
        do {
            content = try await SCShareableContent.excludingDesktopWindows(
                false, onScreenWindowsOnly: false
            )
        } catch {
            throw mapError(error)
        }

        let displays = content.displays

        return content.windows.map { window in
            let displayID = resolveDisplayID(for: window, displays: displays)
            return WindowInfo(
                id: window.windowID,
                title: window.title,
                bundleID: window.owningApplication?.bundleIdentifier,
                displayID: displayID,
                isOnScreen: window.isOnScreen
            )
        }
    }

    // MARK: - Internal helpers

    static func resolveDisplayID(
        for window: SCWindow, displays: [SCDisplay]
    ) -> CGDirectDisplayID {
        displays.first { $0.frame.contains(window.frame.origin) }?.displayID
            ?? CGMainDisplayID()
    }

    static func mapError(_ error: Error) -> CaptureError {
        let nsError = error as NSError
        // SCShareableContent userDeclined error code is -3801
        if nsError.code == -3801 {
            return .permissionDenied
        }
        return .streamFailed(description: error.localizedDescription)
    }
}
