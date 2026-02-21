import CoreGraphics
import Foundation

@testable import FastCapCore

func parseJSON(_ string: String) throws -> [String: Any] {
    let data = Data(string.utf8)
    return try JSONSerialization.jsonObject(with: data) as! [String: Any]
}

func parseJSONArray(_ string: String) throws -> [[String: Any]] {
    let data = Data(string.utf8)
    return try JSONSerialization.jsonObject(with: data) as! [[String: Any]]
}

/// Extract top-level key order from a raw JSON string.
func extractKeyOrder(_ json: String) -> [String] {
    var keys: [String] = []
    var i = json.startIndex

    // Find the first '{'
    while i < json.endIndex, json[i] != "{" { json.formIndex(after: &i) }
    guard i < json.endIndex else { return keys }
    json.formIndex(after: &i) // skip '{'

    var depth = 1
    var inString = false
    var escaped = false
    var currentKey: String?
    var keyStart: String.Index?
    var expectingKey = true

    while i < json.endIndex, depth > 0 {
        let c = json[i]

        if escaped {
            escaped = false
            json.formIndex(after: &i)
            continue
        }

        if c == "\\" && inString {
            escaped = true
            json.formIndex(after: &i)
            continue
        }

        if c == "\"" {
            if inString {
                if expectingKey {
                    currentKey = String(json[keyStart!..<i])
                }
                inString = false
            } else {
                inString = true
                keyStart = json.index(after: i)
            }
            json.formIndex(after: &i)
            continue
        }

        if inString {
            json.formIndex(after: &i)
            continue
        }

        switch c {
        case "{", "[":
            depth += 1
            expectingKey = c == "{"
        case "}", "]":
            depth -= 1
        case ":":
            if depth == 1, let key = currentKey {
                keys.append(key)
                currentKey = nil
                expectingKey = false
            }
        case ",":
            if depth == 1 {
                expectingKey = true
            }
        default:
            break
        }

        json.formIndex(after: &i)
    }

    return keys
}

func makeFrame(
    timestamp: Date = Date(timeIntervalSince1970: 1_715_000_000.123),
    sequenceNumber: Int = 42,
    width: Int = 3840,
    height: Int = 2160,
    scale: Double = 2.0,
    windowID: CGWindowID? = nil,
    windowTitle: String? = nil,
    bundleID: String? = nil,
    cursorPosition: CGPoint? = nil,
    textContent: [TextElement] = []
) -> Frame {
    Frame(
        timestamp: timestamp,
        sequenceNumber: sequenceNumber,
        metadata: FrameMetadata(
            width: width,
            height: height,
            scale: scale,
            windowID: windowID,
            windowTitle: windowTitle,
            bundleID: bundleID,
            cursorPosition: cursorPosition
        ),
        textContent: textContent
    )
}
