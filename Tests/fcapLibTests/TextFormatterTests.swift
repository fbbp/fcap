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
