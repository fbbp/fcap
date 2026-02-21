import Foundation

enum FormatHelpers {
    static func escapeJSON(_ string: String) -> String {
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

    static func formatTimestamp(_ date: Date) -> String {
        formatDouble(date.timeIntervalSince1970)
    }

    static func formatFloat(_ value: Float) -> String {
        guard value.isFinite else { return "null" }
        if let intPart = Int(exactly: value) {
            return "\(intPart).0"
        }
        return "\(value)"
    }

    static func formatDouble(_ value: Double) -> String {
        guard value.isFinite else { return "null" }
        if let intPart = Int64(exactly: value) {
            return "\(intPart).0"
        }
        return "\(value)"
    }
}
