import CoreGraphics
import Foundation
import Testing

@testable import FastCapCore
@testable import fcapLib

// MARK: - Integer Pixel Coordinate Tests

@Suite("NDJSONWriter — Integer Pixels")
struct NDJSONWriterIntegerPixelTests {

    @Test("confidence 1.0 omitted from content element")
    func confidenceOneOmitted() throws {
        let frame = makeFrame(
            width: 1000,
            height: 1000,
            textContent: [
                TextElement(
                    text: "Perfect",
                    rect: CGRect(x: 0.1, y: 0.2, width: 0.3, height: 0.4),
                    confidence: 1.0
                ),
            ]
        )

        let json = NDJSONWriter.serialize(frame)
        #expect(!json.contains("\"confidence\""))
    }

    @Test("default meta field order has no scale")
    func defaultMetaFieldOrder() throws {
        let frame = makeFrame(
            windowID: 1,
            windowTitle: "T",
            bundleID: "com.x",
            cursorPosition: CGPoint(x: 0.5, y: 0.5)
        )

        let json = NDJSONWriter.serialize(frame)
        let metaRange = json.range(of: "\"meta\":")!
        let metaStart = metaRange.upperBound
        var depth = 0
        var metaEnd = metaStart
        for idx in json[metaStart...].indices {
            if json[idx] == "{" { depth += 1 }
            if json[idx] == "}" {
                depth -= 1
                if depth == 0 {
                    metaEnd = json.index(after: idx)
                    break
                }
            }
        }
        let metaJSON = String(json[metaStart..<metaEnd])
        let metaKeys = extractKeyOrder(metaJSON)
        #expect(metaKeys == ["w", "h", "windowID", "windowTitle", "bundleID", "cursor"])
    }

    @Test("verbose meta field order includes scale")
    func verboseMetaFieldOrder() throws {
        let frame = makeFrame(
            windowID: 1,
            windowTitle: "T",
            bundleID: "com.x",
            cursorPosition: CGPoint(x: 0.5, y: 0.5)
        )

        let json = NDJSONWriter.serialize(frame, verbose: true)
        let metaRange = json.range(of: "\"meta\":")!
        let metaStart = metaRange.upperBound
        var depth = 0
        var metaEnd = metaStart
        for idx in json[metaStart...].indices {
            if json[idx] == "{" { depth += 1 }
            if json[idx] == "}" {
                depth -= 1
                if depth == 0 {
                    metaEnd = json.index(after: idx)
                    break
                }
            }
        }
        let metaJSON = String(json[metaStart..<metaEnd])
        let metaKeys = extractKeyOrder(metaJSON)
        #expect(metaKeys == ["w", "h", "scale", "windowID", "windowTitle", "bundleID", "cursor"])
    }

    @Test("verbose includes scale and confidence always")
    func verboseIncludesScaleAndConfidence() throws {
        let frame = makeFrame(
            width: 1000,
            height: 1000,
            scale: 2.0,
            textContent: [
                TextElement(
                    text: "Hello",
                    rect: CGRect(x: 0.1, y: 0.2, width: 0.3, height: 0.4),
                    confidence: 1.0
                ),
            ]
        )

        let json = NDJSONWriter.serialize(frame, verbose: true)
        let obj = try parseJSON(json)
        let meta = obj["meta"] as! [String: Any]
        #expect(meta["scale"] as! Double == 2.0)

        let content = obj["content"] as! [[String: Any]]
        #expect(content[0]["confidence"] as! Double == 1.0)
    }

    @Test("scale omitted from meta by default")
    func scaleOmittedByDefault() throws {
        let frame = makeFrame(scale: 2.0)
        let json = NDJSONWriter.serialize(frame)
        #expect(!json.contains("\"scale\""))
    }

    @Test("confidence < 1.0 present on content element")
    func confidenceLowPresent() throws {
        let frame = makeFrame(
            width: 1000,
            height: 1000,
            textContent: [
                TextElement(
                    text: "Fuzzy",
                    rect: CGRect(x: 0.1, y: 0.2, width: 0.3, height: 0.4),
                    confidence: 0.87
                ),
            ]
        )

        let json = NDJSONWriter.serialize(frame)
        let obj = try parseJSON(json)
        let content = obj["content"] as! [[String: Any]]
        let confidence = content[0]["confidence"] as! Double
        #expect(abs(confidence - 0.87) < 0.001)
    }

    @Test("cursor outputs integer pixel coordinates")
    func cursorIntegerPixels() throws {
        let frame = makeFrame(
            width: 1000,
            height: 1000,
            cursorPosition: CGPoint(x: 0.073, y: 0.575)
        )

        let json = NDJSONWriter.serialize(frame)
        #expect(json.contains("\"cursor\":[73,575]"))
    }

    @Test("rect outputs integer pixel coordinates")
    func rectIntegerPixels() throws {
        let frame = makeFrame(
            width: 1000,
            height: 1000,
            textContent: [
                TextElement(
                    text: "Hello",
                    rect: CGRect(x: 0.073, y: 0.070, width: 0.365, height: 0.044),
                    confidence: 0.95
                ),
            ]
        )

        let json = NDJSONWriter.serialize(frame)
        // Rect should be integer pixels: [73,70,365,44] not floats
        #expect(json.contains("\"rect\":[73,70,365,44]"))
    }
}

// MARK: - Frame Serialization Tests

@Suite("NDJSONWriter — Frame")
struct NDJSONWriterFrameTests {

    @Test("serialize frame with all fields present")
    func allFieldsPresent() throws {
        let frame = makeFrame(
            windowID: 12345,
            windowTitle: "Terminal — zsh",
            bundleID: "com.apple.Terminal",
            cursorPosition: CGPoint(x: 0.45, y: 0.32),
            textContent: [
                TextElement(
                    text: "File",
                    rect: CGRect(x: 0.01, y: 0.0, width: 0.05, height: 0.02),
                    confidence: 0.98
                ),
            ]
        )

        let json = NDJSONWriter.serialize(frame)

        // Verify it's valid JSON
        let obj = try parseJSON(json)

        // Verify no trailing newline
        #expect(!json.hasSuffix("\n"))

        // Verify top-level fields
        #expect(obj["t"] as! Double == 1_715_000_000.123)
        #expect(obj["seq"] as! Int == 42)
        #expect(obj["type"] as! String == "frame")

        // Verify meta
        let meta = obj["meta"] as! [String: Any]
        #expect(meta["w"] as! Int == 3840)
        #expect(meta["h"] as! Int == 2160)
        #expect(meta["scale"] == nil) // scale omitted by default
        #expect(meta["windowID"] as! UInt32 == 12345)
        #expect(meta["windowTitle"] as! String == "Terminal — zsh")
        #expect(meta["bundleID"] as! String == "com.apple.Terminal")

        // cursor: Int(round(0.45 * 3840)) = 1728, Int(round(0.32 * 2160)) = 691
        let cursor = meta["cursor"] as! [Int]
        #expect(cursor == [1728, 691])

        // Verify content
        let content = obj["content"] as! [[String: Any]]
        #expect(content.count == 1)
        #expect(content[0]["text"] as! String == "File")
        // rect: Int(round(0.01*3840))=38, Int(round(0.0*2160))=0, Int(round(0.05*3840))=192, Int(round(0.02*2160))=43
        let rect = content[0]["rect"] as! [Int]
        #expect(rect == [38, 0, 192, 43])
        #expect(content[0]["confidence"] as! Double == 0.98)
    }

    @Test("serialize frame with all optionals nil (display mode)")
    func allOptionalsNil() throws {
        let frame = makeFrame()

        let json = NDJSONWriter.serialize(frame)
        let obj = try parseJSON(json)

        let meta = obj["meta"] as! [String: Any]
        #expect(meta["windowID"] == nil)
        #expect(meta["windowTitle"] == nil)
        #expect(meta["bundleID"] == nil)
        #expect(meta["cursor"] == nil)

        // Verify absent keys don't appear in raw string
        #expect(!json.contains("windowID"))
        #expect(!json.contains("windowTitle"))
        #expect(!json.contains("bundleID"))
        #expect(!json.contains("cursor"))
    }

    @Test("serialize frame with empty content array")
    func emptyContent() throws {
        let frame = makeFrame()

        let json = NDJSONWriter.serialize(frame)
        let obj = try parseJSON(json)

        let content = obj["content"] as! [[String: Any]]
        #expect(content.isEmpty)
        #expect(json.contains("\"content\":[]"))
    }

    @Test("serialize frame with JSON special characters in text")
    func jsonSpecialChars() throws {
        let frame = makeFrame(
            textContent: [
                TextElement(
                    text: "line1\nline2\t\"quoted\"\\back",
                    rect: CGRect(x: 0.1, y: 0.2, width: 0.3, height: 0.4),
                    confidence: 0.5
                ),
            ]
        )

        let json = NDJSONWriter.serialize(frame)

        // Must be valid JSON (JSONSerialization will reject invalid escapes)
        let obj = try parseJSON(json)
        let content = obj["content"] as! [[String: Any]]
        #expect(content[0]["text"] as! String == "line1\nline2\t\"quoted\"\\back")
    }

    @Test("serialize frame has correct top-level field order")
    func fieldOrder() throws {
        let frame = makeFrame(
            windowID: 1,
            cursorPosition: CGPoint(x: 0.5, y: 0.5),
            textContent: [
                TextElement(
                    text: "X",
                    rect: CGRect(x: 0, y: 0, width: 1, height: 1),
                    confidence: 1.0
                ),
            ]
        )

        let json = NDJSONWriter.serialize(frame)
        let keys = extractKeyOrder(json)
        #expect(keys == ["t", "seq", "type", "meta", "content"])
    }

    @Test("serialize frame — Float confidence precision")
    func confidencePrecision() throws {
        let frame = makeFrame(
            textContent: [
                TextElement(
                    text: "X",
                    rect: CGRect(x: 0, y: 0, width: 1, height: 1),
                    confidence: 0.98
                ),
            ]
        )

        let json = NDJSONWriter.serialize(frame)
        // Float 0.98 should render reasonably (not 0.9800000190734863)
        let obj = try parseJSON(json)
        let content = obj["content"] as! [[String: Any]]
        let confidence = content[0]["confidence"] as! Double
        #expect(abs(confidence - 0.98) < 0.001)
    }

    @Test("serialize frame — Double scale precision (verbose)")
    func scalePrecision() throws {
        let frame = makeFrame(scale: 2.0)

        let json = NDJSONWriter.serialize(frame, verbose: true)
        #expect(json.contains("\"scale\":2.0"))
    }

    @Test("serialize frame — non-finite Double produces null (verbose)")
    func nonFiniteDouble() throws {
        let frame = makeFrame(scale: .infinity)
        let json = NDJSONWriter.serialize(frame, verbose: true)
        #expect(json.contains("\"scale\":null"))

        let nanFrame = makeFrame(scale: .nan)
        let nanJSON = NDJSONWriter.serialize(nanFrame, verbose: true)
        #expect(nanJSON.contains("\"scale\":null"))
    }

    @Test("serialize frame — non-finite Float confidence produces null")
    func nonFiniteFloat() throws {
        let frame = makeFrame(
            textContent: [
                TextElement(
                    text: "X",
                    rect: CGRect(x: 0, y: 0, width: 1, height: 1),
                    confidence: .nan
                ),
            ]
        )
        let json = NDJSONWriter.serialize(frame)
        #expect(json.contains("\"confidence\":null"))
    }

    @Test("serialize frame — Unicode emoji and CJK text")
    func unicodeText() throws {
        let frame = makeFrame(
            textContent: [
                TextElement(
                    text: "🎉日本語テスト",
                    rect: CGRect(x: 0, y: 0, width: 1, height: 1),
                    confidence: 0.99
                ),
            ]
        )

        let json = NDJSONWriter.serialize(frame)
        let obj = try parseJSON(json)
        let content = obj["content"] as! [[String: Any]]
        #expect(content[0]["text"] as! String == "🎉日本語テスト")
    }

    @Test("serialize frame — meta field order")
    func metaFieldOrder() throws {
        let frame = makeFrame(
            windowID: 1,
            windowTitle: "T",
            bundleID: "com.x",
            cursorPosition: CGPoint(x: 0.5, y: 0.5)
        )

        let json = NDJSONWriter.serialize(frame)

        // Extract the meta object substring and check key order
        let metaRange = json.range(of: "\"meta\":")!
        let metaStart = json.index(metaRange.upperBound, offsetBy: 0)
        var depth = 0
        var metaEnd = metaStart
        for idx in json[metaStart...].indices {
            if json[idx] == "{" { depth += 1 }
            if json[idx] == "}" {
                depth -= 1
                if depth == 0 {
                    metaEnd = json.index(after: idx)
                    break
                }
            }
        }
        let metaJSON = String(json[metaStart..<metaEnd])
        let metaKeys = extractKeyOrder(metaJSON)
        #expect(metaKeys == ["w", "h", "windowID", "windowTitle", "bundleID", "cursor"])
    }
}

// MARK: - DisplayInfo Serialization Tests

@Suite("NDJSONWriter — DisplayInfo")
struct NDJSONWriterDisplayTests {

    @Test("serialize displays — multiple elements")
    func multipleElements() throws {
        let displays = [
            DisplayInfo(id: 1, width: 3840, height: 2160, scale: 2.0, isMain: true),
            DisplayInfo(id: 2, width: 1920, height: 1080, scale: 1.0, isMain: false),
        ]

        let json = NDJSONWriter.serialize(displays)
        let arr = try parseJSONArray(json)

        #expect(arr.count == 2)
        #expect(arr[0]["id"] as! UInt32 == 1)
        #expect(arr[0]["w"] as! Int == 3840)
        #expect(arr[0]["h"] as! Int == 2160)
        #expect(arr[0]["scale"] as! Double == 2.0)
        #expect(arr[0]["main"] as! Bool == true)

        #expect(arr[1]["id"] as! UInt32 == 2)
        #expect(arr[1]["w"] as! Int == 1920)
        #expect(arr[1]["main"] == nil)
    }

    @Test("serialize displays — empty array")
    func emptyArray() throws {
        let json = NDJSONWriter.serialize([DisplayInfo]())
        #expect(json == "[]")
        #expect(!json.hasSuffix("\n"))
    }

    @Test("serialize displays — isMain false means key absent")
    func mainFalseKeyAbsent() throws {
        let displays = [
            DisplayInfo(id: 1, width: 1920, height: 1080, scale: 1.0, isMain: false),
        ]

        let json = NDJSONWriter.serialize(displays)
        #expect(!json.contains("\"main\""))
    }

    @Test("serialize displays — single element")
    func singleElement() throws {
        let displays = [
            DisplayInfo(id: 42, width: 2560, height: 1440, scale: 2.0, isMain: true),
        ]

        let json = NDJSONWriter.serialize(displays)
        let arr = try parseJSONArray(json)

        #expect(arr.count == 1)
        #expect(arr[0]["id"] as! UInt32 == 42)
        #expect(arr[0]["main"] as! Bool == true)
    }
}

// MARK: - WindowInfo Serialization Tests

@Suite("NDJSONWriter — WindowInfo")
struct NDJSONWriterWindowTests {

    @Test("serialize windows — all fields present")
    func allFieldsPresent() throws {
        let windows = [
            WindowInfo(
                id: 12345, title: "Terminal — zsh",
                bundleID: "com.apple.Terminal", displayID: 1, isOnScreen: true),
        ]

        let json = NDJSONWriter.serialize(windows)
        let arr = try parseJSONArray(json)

        #expect(arr.count == 1)
        #expect(arr[0]["id"] as! UInt32 == 12345)
        #expect(arr[0]["title"] as! String == "Terminal — zsh")
        #expect(arr[0]["bundleID"] as! String == "com.apple.Terminal")
        #expect(arr[0]["displayID"] as! UInt32 == 1)
        #expect(arr[0]["onScreen"] as! Bool == true)
    }

    @Test("serialize windows — empty array")
    func emptyArray() throws {
        let json = NDJSONWriter.serialize([WindowInfo]())
        #expect(json == "[]")
    }

    @Test("serialize windows — multiple elements")
    func multipleElements() throws {
        let windows = [
            WindowInfo(id: 1, title: "A", bundleID: "com.a", displayID: 1, isOnScreen: true),
            WindowInfo(id: 2, title: "B", bundleID: "com.b", displayID: 1, isOnScreen: false),
        ]

        let json = NDJSONWriter.serialize(windows)
        let arr = try parseJSONArray(json)
        #expect(arr.count == 2)
    }

    @Test("serialize windows — title nil means key absent")
    func titleNil() throws {
        let windows = [
            WindowInfo(id: 1, title: nil, bundleID: "com.a", displayID: 1, isOnScreen: true),
        ]

        let json = NDJSONWriter.serialize(windows)
        #expect(!json.contains("\"title\""))
    }

    @Test("serialize windows — bundleID nil means key absent")
    func bundleIDNil() throws {
        let windows = [
            WindowInfo(id: 1, title: "T", bundleID: nil, displayID: 1, isOnScreen: true),
        ]

        let json = NDJSONWriter.serialize(windows)
        #expect(!json.contains("\"bundleID\""))
    }

    @Test("serialize windows — title and bundleID both nil")
    func titleAndBundleIDNil() throws {
        let windows = [
            WindowInfo(id: 1, title: nil, bundleID: nil, displayID: 1, isOnScreen: true),
        ]

        let json = NDJSONWriter.serialize(windows)
        let arr = try parseJSONArray(json)

        #expect(arr[0]["title"] == nil)
        #expect(arr[0]["bundleID"] == nil)
        #expect(arr[0]["id"] as! UInt32 == 1)
    }

    @Test("serialize windows — title empty string produces key with empty value")
    func titleEmptyString() throws {
        let windows = [
            WindowInfo(id: 1, title: "", bundleID: "com.a", displayID: 1, isOnScreen: true),
        ]

        let json = NDJSONWriter.serialize(windows)
        #expect(json.contains("\"title\":\"\""))
    }

    @Test("serialize windows — onScreen false means key absent")
    func onScreenFalseKeyAbsent() throws {
        let windows = [
            WindowInfo(id: 1, title: "T", bundleID: "com.a", displayID: 1, isOnScreen: false),
        ]

        let json = NDJSONWriter.serialize(windows)
        #expect(!json.contains("\"onScreen\""))
    }
}

// MARK: - Error Serialization Tests

@Suite("NDJSONWriter — Error")
struct NDJSONWriterErrorTests {

    @Test("serializeError — permissionDenied")
    func permissionDenied() throws {
        let json = NDJSONWriter.serializeError(.permissionDenied)
        let obj = try parseJSON(json)

        #expect(obj["type"] as! String == "error")
        #expect(obj["code"] as! String == "permission_denied")
        #expect(obj["message"] as! String == "Screen capture permission denied")
        #expect(
            obj["fix"] as! String
                == "Open System Settings -> Privacy & Security -> Screen Recording and grant access"
        )
        #expect(!json.hasSuffix("\n"))
    }

    @Test("serializeError — displayNotFound includes ID in message")
    func displayNotFound() throws {
        let json = NDJSONWriter.serializeError(.displayNotFound(id: 2))
        let obj = try parseJSON(json)

        #expect(obj["code"] as! String == "display_not_found")
        #expect(obj["message"] as! String == "Display 2 not found")
        #expect(
            obj["fix"] as! String
                == "Run 'fcap -l displays' to list available displays")
    }

    @Test("serializeError — windowNotFound includes ID in message")
    func windowNotFound() throws {
        let json = NDJSONWriter.serializeError(.windowNotFound(id: 999))
        let obj = try parseJSON(json)

        #expect(obj["code"] as! String == "window_not_found")
        #expect(obj["message"] as! String == "Window 999 not found")
        #expect(
            obj["fix"] as! String
                == "Run 'fcap -l windows' to list available windows")
    }

    @Test("serializeError — applicationNotFound includes bundleID in message")
    func applicationNotFound() throws {
        let json = NDJSONWriter.serializeError(
            .applicationNotFound(bundleID: "com.example.app"))
        let obj = try parseJSON(json)

        #expect(obj["code"] as! String == "application_not_found")
        #expect(
            obj["message"] as! String
                == "Application com.example.app not found or has no windows")
        #expect(
            obj["fix"] as! String
                == "Verify the bundle ID and ensure the application is running")
    }

    @Test("serializeError — ocrFailed has no fix")
    func ocrFailed() throws {
        let json = NDJSONWriter.serializeError(.ocrFailed)
        let obj = try parseJSON(json)

        #expect(obj["code"] as! String == "ocr_failed")
        #expect(obj["message"] as! String == "OCR processing failed")
        #expect(obj["fix"] == nil)
        #expect(!json.contains("\"fix\""))
    }

    @Test("serializeError — streamFailed has no fix, description reflected")
    func streamFailed() throws {
        let json = NDJSONWriter.serializeError(
            .streamFailed(description: "Connection interrupted"))
        let obj = try parseJSON(json)

        #expect(obj["code"] as! String == "stream_failed")
        #expect(
            obj["message"] as! String
                == "Screen capture stream failed: Connection interrupted")
        #expect(obj["fix"] == nil)
    }

    @Test("serializeError — streamFailed with JSON special characters")
    func streamFailedJsonSpecialChars() throws {
        let json = NDJSONWriter.serializeError(
            .streamFailed(description: "Error: \"bad\"\nnewline\\slash"))
        let obj = try parseJSON(json)

        #expect(
            obj["message"] as! String
                == "Screen capture stream failed: Error: \"bad\"\nnewline\\slash")
    }

    @Test("serializeInternalError — code is internal_error")
    func internalError() throws {
        struct TestError: Error, LocalizedError {
            var errorDescription: String? { "Something went wrong" }
        }

        let json = NDJSONWriter.serializeInternalError(TestError())
        let obj = try parseJSON(json)

        #expect(obj["type"] as! String == "error")
        #expect(obj["code"] as! String == "internal_error")
        #expect(obj["message"] as! String == "Unexpected error: Something went wrong")
        #expect(obj["fix"] == nil)
        #expect(!json.contains("\"fix\""))
    }

    @Test("serializeError — field order is type, code, message, fix")
    func fieldOrder() throws {
        let json = NDJSONWriter.serializeError(.permissionDenied)
        let keys = extractKeyOrder(json)
        #expect(keys == ["type", "code", "message", "fix"])
    }

    @Test("serializeError — field order without fix")
    func fieldOrderNoFix() throws {
        let json = NDJSONWriter.serializeError(.ocrFailed)
        let keys = extractKeyOrder(json)
        #expect(keys == ["type", "code", "message"])
    }
}
