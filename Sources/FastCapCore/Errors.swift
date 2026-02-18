import CoreGraphics
import Foundation

public enum CaptureError: Error, Sendable, Equatable, LocalizedError {
    case permissionDenied
    case displayNotFound(id: CGDirectDisplayID)
    case windowNotFound(id: CGWindowID)
    case applicationNotFound(bundleID: String)
    case ocrFailed
    case streamFailed(description: String)

    public var errorDescription: String? {
        switch self {
        case .permissionDenied: "Screen capture permission denied"
        case .displayNotFound(let id): "Display \(id) not found"
        case .windowNotFound(let id): "Window \(id) not found"
        case .applicationNotFound(let bundleID):
            "Application \(bundleID) not found or has no windows"
        case .ocrFailed: "OCR processing failed"
        case .streamFailed(let description): "Screen capture stream failed: \(description)"
        }
    }
}
