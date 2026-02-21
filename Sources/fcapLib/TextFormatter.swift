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
