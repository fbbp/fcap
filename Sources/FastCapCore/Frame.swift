import CoreGraphics
import Foundation

public struct Frame: Sendable, Equatable {
    public let timestamp: Date
    public let sequenceNumber: Int
    public let metadata: FrameMetadata
    public let textContent: [TextElement]

    public init(
        timestamp: Date,
        sequenceNumber: Int,
        metadata: FrameMetadata,
        textContent: [TextElement]
    ) {
        self.timestamp = timestamp
        self.sequenceNumber = sequenceNumber
        self.metadata = metadata
        self.textContent = textContent
    }
}

public struct FrameMetadata: Sendable, Equatable {
    public let width: Int
    public let height: Int
    public let scale: Double
    public let windowID: CGWindowID?
    public let windowTitle: String?
    public let bundleID: String?
    public let cursorPosition: CGPoint?

    public init(
        width: Int,
        height: Int,
        scale: Double,
        windowID: CGWindowID? = nil,
        windowTitle: String? = nil,
        bundleID: String? = nil,
        cursorPosition: CGPoint? = nil
    ) {
        self.width = width
        self.height = height
        self.scale = scale
        self.windowID = windowID
        self.windowTitle = windowTitle
        self.bundleID = bundleID
        self.cursorPosition = cursorPosition
    }
}

public struct TextElement: Sendable, Equatable {
    public let text: String
    public let rect: CGRect
    public let confidence: Float

    public init(text: String, rect: CGRect, confidence: Float) {
        self.text = text
        self.rect = rect
        self.confidence = confidence
    }
}
