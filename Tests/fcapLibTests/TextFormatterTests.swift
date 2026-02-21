import CoreGraphics
import FastCapCore
import Foundation
import Testing

@testable import fcapLib

@Suite("TextFormatter")
struct TextFormatterTests {
    // Shared test frame
    let testFrame = Frame(
        timestamp: Date(timeIntervalSince1970: 1715000000.123),
        sequenceNumber: 1,
        metadata: FrameMetadata(
            width: 1920,
            height: 1080,
            scale: 2.0,
            cursorPosition: CGPoint(x: 0.038, y: 0.532)
        ),
        textContent: [
            TextElement(
                text: "TIER 1: DAILY USE",
                rect: CGRect(x: 0.038, y: 0.065, width: 0.190, height: 0.041),
                confidence: 1.0
            ),
            TextElement(
                text: "/verify",
                rect: CGRect(x: 0.038, y: 0.222, width: 0.063, height: 0.039),
                confidence: 0.87
            ),
        ]
    )

    @Test("formatFrame default — header + [x,y] + confidence <1.0 only")
    func formatFrameDefault() {
        let result = TextFormatter.formatFrame(testFrame)
        let lines = result.split(separator: "\n", omittingEmptySubsequences: false)
        #expect(lines[0].hasPrefix("@frame seq=1 t="))
        #expect(lines[0].contains("1920x1080"))
        #expect(lines[0].contains("cursor="))
        #expect(!lines[0].contains("scale="))
        #expect(lines[1].hasPrefix("["))
        #expect(!lines[1].contains("\t"))
        #expect(lines[2].contains("/verify"))
        #expect(lines[2].contains("\t0.87"))
    }

    @Test("formatFrame verbose — [x,y,w,h] + scale + confidence always")
    func formatFrameVerbose() {
        let result = TextFormatter.formatFrame(testFrame, verbose: true)
        let lines = result.split(separator: "\n", omittingEmptySubsequences: false)
        #expect(lines[0].contains("scale=2.0"))
        // Content line 1: verbose shows [x,y,w,h] and confidence even for 1.0
        #expect(lines[1].contains(","))  // has w,h separators
        #expect(lines[1].contains("\t1.0"))
        // Content line 2: confidence
        #expect(lines[2].contains("\t0.87"))
    }

    @Test("formatFrame with empty content — header only")
    func formatFrameEmpty() {
        let frame = Frame(
            timestamp: Date(timeIntervalSince1970: 1715000000.0),
            sequenceNumber: 5,
            metadata: FrameMetadata(width: 1920, height: 1080, scale: 1.0),
            textContent: []
        )
        let result = TextFormatter.formatFrame(frame)
        #expect(!result.contains("\n"))
        #expect(result.hasPrefix("@frame seq=5"))
        // No cursor when cursorPosition is nil
        #expect(!result.contains("cursor="))
    }

    @Test("formatError — permissionDenied with fix")
    func formatErrorWithFix() {
        let result = TextFormatter.formatError(.permissionDenied)
        #expect(result.hasPrefix("@error code=permission_denied msg=\""))
        #expect(result.contains("fix=\""))
    }

    @Test("formatError — ocrFailed without fix")
    func formatErrorNoFix() {
        let result = TextFormatter.formatError(.ocrFailed)
        #expect(result.hasPrefix("@error code=ocr_failed msg=\""))
        #expect(!result.contains("fix="))
    }

    @Test("formatInternalError — code is internal_error")
    func formatInternalError() {
        struct TestError: Error, LocalizedError {
            var errorDescription: String? { "Something went wrong" }
        }
        let result = TextFormatter.formatInternalError(TestError())
        #expect(result == "@error code=internal_error msg=\"Unexpected error: Something went wrong\"")
    }

    @Test("formatWindows — all fields present")
    func formatWindowsAllFields() {
        let windows = [
            WindowInfo(id: 27117, title: "Terminal", bundleID: "com.apple.Terminal", displayID: 6, isOnScreen: true),
        ]
        let result = TextFormatter.formatWindows(windows)
        let lines = result.split(separator: "\n", omittingEmptySubsequences: false)
        #expect(lines[0] == "@windows")
        #expect(lines[1] == "27117 \"Terminal\" com.apple.Terminal display=6")
    }

    @Test("formatWindows — nil title and bundleID omitted")
    func formatWindowsNilFields() {
        let windows = [
            WindowInfo(id: 100, title: nil, bundleID: nil, displayID: 1, isOnScreen: true),
        ]
        let result = TextFormatter.formatWindows(windows)
        let lines = result.split(separator: "\n", omittingEmptySubsequences: false)
        #expect(lines[1] == "100 display=1")
    }

    @Test("formatWindows — showAll includes onScreen flag")
    func formatWindowsShowAll() {
        let windows = [
            WindowInfo(id: 1, title: "A", bundleID: "com.a", displayID: 1, isOnScreen: true),
            WindowInfo(id: 2, title: "B", bundleID: "com.b", displayID: 1, isOnScreen: false),
        ]
        let result = TextFormatter.formatWindows(windows, showAll: true)
        let lines = result.split(separator: "\n", omittingEmptySubsequences: false)
        #expect(lines[1].contains("onScreen"))
        #expect(!lines[2].contains("onScreen"))
    }

    @Test("formatWindows — empty array")
    func formatWindowsEmpty() {
        let result = TextFormatter.formatWindows([])
        #expect(result == "@windows")
    }

    @Test("formatDisplays — empty array")
    func formatDisplaysEmpty() {
        let result = TextFormatter.formatDisplays([])
        #expect(result == "@displays")
    }

    @Test("formatDisplays — multiple displays")
    func formatDisplaysMultiple() {
        let displays = [
            DisplayInfo(id: 2, width: 1920, height: 1080, scale: 1.0, isMain: true),
            DisplayInfo(id: 5, width: 2560, height: 1440, scale: 2.0, isMain: false),
        ]
        let result = TextFormatter.formatDisplays(displays)
        let lines = result.split(separator: "\n", omittingEmptySubsequences: false)
        #expect(lines[0] == "@displays")
        #expect(lines[1] == "2 1920x1080 scale=1.0 main")
        #expect(lines[2] == "5 2560x1440 scale=2.0")
    }

    @Test("formatTextOnly — no coords, no confidence, no cursor")
    func formatTextOnly() {
        let result = TextFormatter.formatTextOnly(testFrame)
        let lines = result.split(separator: "\n", omittingEmptySubsequences: false)
        #expect(lines[0].hasPrefix("@frame seq=1 t="))
        #expect(lines[0].contains("1920x1080"))
        #expect(!lines[0].contains("cursor="))
        #expect(lines[1] == "TIER 1: DAILY USE")
        #expect(lines[2] == "/verify")
    }
}
