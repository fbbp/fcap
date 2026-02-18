import Foundation

public enum CaptureError: Error, Sendable, Equatable, LocalizedError {
    case permissionDenied
    case displayNotFound
    case windowNotFound
    case applicationNotFound
    case ocrFailed
    case streamFailed(description: String)

    public var errorDescription: String? {
        switch self {
        case .permissionDenied: "Screen capture permission denied"
        case .displayNotFound: "Display not found"
        case .windowNotFound: "Window not found"
        case .applicationNotFound: "Application not found or has no windows"
        case .ocrFailed: "OCR processing failed"
        case .streamFailed(let description): "Screen capture stream failed: \(description)"
        }
    }
}
