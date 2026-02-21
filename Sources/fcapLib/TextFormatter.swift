import CoreGraphics
import FastCapCore
import Foundation

enum TextFormatter {
    static func formatFrame(_ frame: Frame, verbose: Bool = false) -> String {
        var s = "@frame seq=\(frame.sequenceNumber)"
        s += " t=\(FormatHelpers.formatTimestamp(frame.timestamp))"
        s += " \(frame.metadata.width)x\(frame.metadata.height)"
        if verbose {
            s += " scale=\(FormatHelpers.formatDouble(frame.metadata.scale))"
        }
        if let cursor = frame.metadata.cursorPosition {
            let px = CoordinateConversion.toPixelPoint(
                cursor, width: frame.metadata.width, height: frame.metadata.height)
            s += " cursor=\(px.x),\(px.y)"
        }
        for element in frame.textContent {
            s += "\n"
            let r = CoordinateConversion.toPixelRect(
                element.rect, width: frame.metadata.width, height: frame.metadata.height)
            if verbose {
                s += "[\(r.x),\(r.y),\(r.w),\(r.h)] \(element.text)"
                s += "\t\(FormatHelpers.formatFloat(element.confidence))"
            } else {
                s += "[\(r.x),\(r.y)] \(element.text)"
                if element.confidence < 1.0 {
                    s += "\t\(FormatHelpers.formatFloat(element.confidence))"
                }
            }
        }
        return s
    }

    static func formatWindows(_ windows: [WindowInfo], showAll: Bool = false) -> String {
        var s = "@windows"
        for window in windows {
            s += "\n\(window.id)"
            if let title = window.title {
                s += " \"\(FormatHelpers.escapeJSON(title))\""
            }
            if let bundleID = window.bundleID {
                s += " \(bundleID)"
            }
            s += " display=\(window.displayID)"
            if showAll && window.isOnScreen {
                s += " onScreen"
            }
        }
        return s
    }

    static func formatDisplays(_ displays: [DisplayInfo]) -> String {
        var s = "@displays"
        for display in displays {
            s += "\n\(display.id) \(display.width)x\(display.height)"
            s += " scale=\(FormatHelpers.formatDouble(display.scale))"
            if display.isMain {
                s += " main"
            }
        }
        return s
    }

    static func formatError(_ error: CaptureError) -> String {
        let info = ErrorMapping.map(error)
        let message = error.errorDescription ?? String(describing: error)
        var s = "@error code=\(info.code) msg=\"\(FormatHelpers.escapeJSON(message))\""
        if let fix = info.fix {
            s += " fix=\"\(FormatHelpers.escapeJSON(fix))\""
        }
        return s
    }

    static func formatInternalError(_ error: Error) -> String {
        let message = "Unexpected error: \(error.localizedDescription)"
        return "@error code=internal_error msg=\"\(FormatHelpers.escapeJSON(message))\""
    }

    static func formatTextOnly(_ frame: Frame) -> String {
        var s = "@frame seq=\(frame.sequenceNumber)"
        s += " t=\(FormatHelpers.formatTimestamp(frame.timestamp))"
        s += " \(frame.metadata.width)x\(frame.metadata.height)"
        for element in frame.textContent {
            s += "\n\(element.text)"
        }
        return s
    }
}
