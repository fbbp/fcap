import CoreGraphics
import Foundation
import Testing

@testable import FastCapCore

@Suite("Frame, FrameMetadata, TextElement")
struct FrameTests {

    // MARK: - TextElement

    @Test("TextElement init and properties")
    func textElementInit() {
        let rect = CGRect(x: 0.1, y: 0.2, width: 0.5, height: 0.05)
        let element = TextElement(text: "Hello", rect: rect, confidence: 0.98)

        #expect(element.text == "Hello")
        #expect(element.rect == rect)
        #expect(element.confidence == 0.98)
    }

    @Test("TextElement Equatable — equal values")
    func textElementEqual() {
        let rect = CGRect(x: 0.0, y: 0.0, width: 1.0, height: 1.0)
        let a = TextElement(text: "Same", rect: rect, confidence: 1.0)
        let b = TextElement(text: "Same", rect: rect, confidence: 1.0)
        #expect(a == b)
    }

    @Test("TextElement Equatable — different values")
    func textElementNotEqual() {
        let rect = CGRect(x: 0.0, y: 0.0, width: 1.0, height: 1.0)
        let a = TextElement(text: "A", rect: rect, confidence: 1.0)
        let b = TextElement(text: "B", rect: rect, confidence: 1.0)
        #expect(a != b)
    }

    // MARK: - FrameMetadata

    @Test("FrameMetadata init with all fields")
    func frameMetadataAllFields() {
        let cursor = CGPoint(x: 0.5, y: 0.3)
        let meta = FrameMetadata(
            width: 3840,
            height: 2160,
            scale: 2.0,
            windowID: 12345,
            windowTitle: "Terminal",
            bundleID: "com.apple.Terminal",
            cursorPosition: cursor
        )

        #expect(meta.width == 3840)
        #expect(meta.height == 2160)
        #expect(meta.scale == 2.0)
        #expect(meta.windowID == 12345)
        #expect(meta.windowTitle == "Terminal")
        #expect(meta.bundleID == "com.apple.Terminal")
        #expect(meta.cursorPosition == cursor)
    }

    @Test("FrameMetadata optional fields default to nil")
    func frameMetadataDefaults() {
        let meta = FrameMetadata(width: 1920, height: 1080, scale: 1.0)

        #expect(meta.windowID == nil)
        #expect(meta.windowTitle == nil)
        #expect(meta.bundleID == nil)
        #expect(meta.cursorPosition == nil)
    }

    @Test("FrameMetadata Equatable")
    func frameMetadataEquatable() {
        let a = FrameMetadata(width: 1920, height: 1080, scale: 1.0)
        let b = FrameMetadata(width: 1920, height: 1080, scale: 1.0)
        let c = FrameMetadata(width: 3840, height: 2160, scale: 2.0)
        #expect(a == b)
        #expect(a != c)
    }

    // MARK: - Frame

    @Test("Frame init and properties")
    func frameInit() {
        let date = Date(timeIntervalSince1970: 1_715_000_000.123)
        let meta = FrameMetadata(width: 1920, height: 1080, scale: 1.0)
        let element = TextElement(
            text: "Test",
            rect: CGRect(x: 0.1, y: 0.2, width: 0.3, height: 0.04),
            confidence: 0.95
        )
        let frame = Frame(
            timestamp: date,
            sequenceNumber: 42,
            metadata: meta,
            textContent: [element]
        )

        #expect(frame.timestamp == date)
        #expect(frame.sequenceNumber == 42)
        #expect(frame.metadata == meta)
        #expect(frame.textContent.count == 1)
        #expect(frame.textContent[0].text == "Test")
    }

    @Test("Frame with empty textContent")
    func frameEmptyContent() {
        let frame = Frame(
            timestamp: Date(),
            sequenceNumber: 0,
            metadata: FrameMetadata(width: 800, height: 600, scale: 1.0),
            textContent: []
        )
        #expect(frame.textContent.isEmpty)
    }

    @Test("Frame Equatable")
    func frameEquatable() {
        let date = Date(timeIntervalSince1970: 1_000_000)
        let meta = FrameMetadata(width: 1920, height: 1080, scale: 1.0)
        let a = Frame(timestamp: date, sequenceNumber: 1, metadata: meta, textContent: [])
        let b = Frame(timestamp: date, sequenceNumber: 1, metadata: meta, textContent: [])
        let c = Frame(timestamp: date, sequenceNumber: 2, metadata: meta, textContent: [])
        #expect(a == b)
        #expect(a != c)
    }

    @Test("Frame Sendable — compiles across actor boundary")
    func frameSendable() async {
        let frame = Frame(
            timestamp: Date(),
            sequenceNumber: 0,
            metadata: FrameMetadata(width: 100, height: 100, scale: 1.0),
            textContent: []
        )
        let transferred = await Task { frame }.value
        #expect(transferred == frame)
    }
}
