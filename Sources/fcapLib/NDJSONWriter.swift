import CoreGraphics
import FastCapCore
import Foundation

enum NDJSONWriter {

    static func serialize(_ frame: Frame) -> String {
        var s = "{\"t\":"
        s += formatTimestamp(frame.timestamp)
        s += ",\"seq\":\(frame.sequenceNumber)"
        s += ",\"type\":\"frame\""
        s += ",\"meta\":{"
        s += "\"w\":\(frame.metadata.width)"
        s += ",\"h\":\(frame.metadata.height)"
        s += ",\"scale\":\(formatDouble(frame.metadata.scale))"
        if let windowID = frame.metadata.windowID {
            s += ",\"windowID\":\(windowID)"
        }
        if let windowTitle = frame.metadata.windowTitle {
            s += ",\"windowTitle\":\"\(escapeJSON(windowTitle))\""
        }
        if let bundleID = frame.metadata.bundleID {
            s += ",\"bundleID\":\"\(escapeJSON(bundleID))\""
        }
        if let cursor = frame.metadata.cursorPosition {
            s += ",\"cursor\":[\(formatDouble(Double(cursor.x))),\(formatDouble(Double(cursor.y)))]"
        }
        s += "}"
        s += ",\"content\":["
        for (i, element) in frame.textContent.enumerated() {
            if i > 0 { s += "," }
            s += "{\"text\":\"\(escapeJSON(element.text))\""
            s += ",\"rect\":["
            s += "\(formatDouble(Double(element.rect.origin.x)))"
            s += ",\(formatDouble(Double(element.rect.origin.y)))"
            s += ",\(formatDouble(Double(element.rect.size.width)))"
            s += ",\(formatDouble(Double(element.rect.size.height)))"
            s += "]"
            s += ",\"confidence\":\(formatFloat(element.confidence))"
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
            s += ",\"scale\":\(formatDouble(display.scale))"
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
                s += ",\"title\":\"\(escapeJSON(title))\""
            }
            if let bundleID = window.bundleID {
                s += ",\"bundleID\":\"\(escapeJSON(bundleID))\""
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
        s += ",\"message\":\"\(escapeJSON(message))\""
        if let fix = fix {
            s += ",\"fix\":\"\(escapeJSON(fix))\""
        }
        s += "}"
        return s
    }

    // MARK: - Private helpers

    private static func escapeJSON(_ string: String) -> String {
        var result = ""
        result.reserveCapacity(string.count)
        for scalar in string.unicodeScalars {
            switch scalar {
            case "\"":
                result += "\\\""
            case "\\":
                result += "\\\\"
            case "\n":
                result += "\\n"
            case "\r":
                result += "\\r"
            case "\t":
                result += "\\t"
            case "\u{2028}":
                result += "\\u2028"
            case "\u{2029}":
                result += "\\u2029"
            default:
                if scalar.value < 0x20 {
                    result += String(format: "\\u%04x", scalar.value)
                } else {
                    result += String(scalar)
                }
            }
        }
        return result
    }

    private static func formatTimestamp(_ date: Date) -> String {
        formatDouble(date.timeIntervalSince1970)
    }

    private static func formatDouble(_ value: Double) -> String {
        guard value.isFinite else { return "null" }
        if value == value.rounded(.towardZero) && !value.description.contains("e") {
            // Ensure integer-valued doubles keep one decimal place (2.0, not 2)
            let intPart = Int64(value)
            if Double(intPart) == value {
                return "\(intPart).0"
            }
        }
        return "\(value)"
    }

    private static func formatFloat(_ value: Float) -> String {
        guard value.isFinite else { return "null" }
        // Use Float's own shortest-round-trip representation to avoid
        // precision artifacts from Float→Double conversion (e.g. 0.98 → 0.9800000190734863)
        if value == value.rounded(.towardZero) && !value.description.contains("e") {
            let intPart = Int(value)
            if Float(intPart) == value {
                return "\(intPart).0"
            }
        }
        return "\(value)"
    }
}
