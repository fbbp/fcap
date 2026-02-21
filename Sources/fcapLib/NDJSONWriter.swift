import CoreGraphics
import FastCapCore
import Foundation

enum NDJSONWriter {

    static func serialize(_ frame: Frame, verbose: Bool = false) -> String {
        var s = "{\"t\":"
        s += FormatHelpers.formatTimestamp(frame.timestamp)
        s += ",\"seq\":\(frame.sequenceNumber)"
        s += ",\"type\":\"frame\""
        s += ",\"meta\":{"
        s += "\"w\":\(frame.metadata.width)"
        s += ",\"h\":\(frame.metadata.height)"
        if verbose {
            s += ",\"scale\":\(FormatHelpers.formatDouble(frame.metadata.scale))"
        }
        if let windowID = frame.metadata.windowID {
            s += ",\"windowID\":\(windowID)"
        }
        if let windowTitle = frame.metadata.windowTitle {
            s += ",\"windowTitle\":\"\(FormatHelpers.escapeJSON(windowTitle))\""
        }
        if let bundleID = frame.metadata.bundleID {
            s += ",\"bundleID\":\"\(FormatHelpers.escapeJSON(bundleID))\""
        }
        if let cursor = frame.metadata.cursorPosition {
            let pp = CoordinateConversion.toPixelPoint(
                cursor, width: frame.metadata.width, height: frame.metadata.height)
            s += ",\"cursor\":[\(pp.x),\(pp.y)]"
        }
        s += "}"
        s += ",\"content\":["
        for (i, element) in frame.textContent.enumerated() {
            if i > 0 { s += "," }
            s += "{\"text\":\"\(FormatHelpers.escapeJSON(element.text))\""
            let pr = CoordinateConversion.toPixelRect(
                element.rect, width: frame.metadata.width, height: frame.metadata.height)
            s += ",\"rect\":[\(pr.x),\(pr.y),\(pr.w),\(pr.h)]"
            if verbose || element.confidence != 1.0 {
                s += ",\"confidence\":\(FormatHelpers.formatFloat(element.confidence))"
            }
            s += "}"
        }
        s += "]}"
        return s
    }

    static func serialize(_ displays: [DisplayInfo]) -> String {
        var s = "["
        for (i, display) in displays.enumerated() {
            if i > 0 { s += "," }
            s += "{\"id\":\(display.id)"
            s += ",\"w\":\(display.width)"
            s += ",\"h\":\(display.height)"
            s += ",\"scale\":\(FormatHelpers.formatDouble(display.scale))"
            if display.isMain {
                s += ",\"main\":true"
            }
            s += "}"
        }
        s += "]"
        return s
    }

    static func serialize(_ windows: [WindowInfo]) -> String {
        var s = "["
        for (i, window) in windows.enumerated() {
            if i > 0 { s += "," }
            s += "{\"id\":\(window.id)"
            if let title = window.title {
                s += ",\"title\":\"\(FormatHelpers.escapeJSON(title))\""
            }
            if let bundleID = window.bundleID {
                s += ",\"bundleID\":\"\(FormatHelpers.escapeJSON(bundleID))\""
            }
            s += ",\"displayID\":\(window.displayID)"
            if window.isOnScreen {
                s += ",\"onScreen\":true"
            }
            s += "}"
        }
        s += "]"
        return s
    }

    static func serializeError(_ error: CaptureError) -> String {
        let code: String
        let fix: String?

        switch error {
        case .permissionDenied:
            code = "permission_denied"
            fix =
                "Open System Settings -> Privacy & Security -> Screen Recording and grant access"
        case .displayNotFound:
            code = "display_not_found"
            fix = "Run 'fcap -l displays' to list available displays"
        case .windowNotFound:
            code = "window_not_found"
            fix = "Run 'fcap -l windows' to list available windows"
        case .applicationNotFound:
            code = "application_not_found"
            fix = "Verify the bundle ID and ensure the application is running"
        case .ocrFailed:
            code = "ocr_failed"
            fix = nil
        case .streamFailed:
            code = "stream_failed"
            fix = nil
        }

        let message = error.errorDescription ?? String(describing: error)
        return buildErrorJSON(code: code, message: message, fix: fix)
    }

    static func serializeInternalError(_ error: Error) -> String {
        let message = "Unexpected error: \(error.localizedDescription)"
        return buildErrorJSON(code: "internal_error", message: message, fix: nil)
    }

    private static func buildErrorJSON(code: String, message: String, fix: String?) -> String {
        var s = "{\"type\":\"error\""
        s += ",\"code\":\"\(code)\""
        s += ",\"message\":\"\(FormatHelpers.escapeJSON(message))\""
        if let fix = fix {
            s += ",\"fix\":\"\(FormatHelpers.escapeJSON(fix))\""
        }
        s += "}"
        return s
    }
}
