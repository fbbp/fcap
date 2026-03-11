import CoreGraphics
import FastCapCore
import OSLog
import Vision

private let logger = Logger(subsystem: "com.fcap", category: "OCREngine")

/// OCR engine — extracted from ScreenCapturer for testability and concurrency safety.
/// Methods marked `@concurrent` run on the cooperative thread pool, not on any actor's serial executor.
/// Testable with synthetic CGImage on headless CI (no display/TCC needed).
public enum OCREngine {

    /// Perform OCR on a CGImage and return recognized text elements.
    ///
    /// Coordinates are normalized (0.0-1.0) and converted to top-left origin via manual y-flip.
    /// Returns an empty array when no text is detected (does not throw).
    /// Throws `CaptureError.ocrFailed` when the Vision request itself fails.
    @concurrent
    public static func recognizeText(in image: CGImage) async throws -> [TextElement] {
        let request = VNRecognizeTextRequest()
        request.recognitionLevel = .accurate

        let handler = VNImageRequestHandler(cgImage: image)

        do {
            // perform(_:) is synchronous and blocks the current thread.
            // Acceptable for Phase 1 single-consumer design (one OCR at a time).
            try handler.perform([request])
        } catch {
            logger.error("OCR failed: \(error.localizedDescription)")
            throw CaptureError.ocrFailed
        }

        guard let observations = request.results else {
            return []
        }

        return observations.compactMap { observation -> TextElement? in
            guard let candidate = observation.topCandidates(1).first else {
                return nil
            }

            let box = observation.boundingBox
            // Vision returns bottom-left origin normalized coordinates.
            // Convert to top-left origin: flip y axis.
            let rect = CGRect(
                x: box.origin.x,
                y: 1.0 - box.origin.y - box.height,
                width: box.width,
                height: box.height
            )

            return TextElement(
                text: candidate.string,
                rect: rect,
                confidence: candidate.confidence
            )
        }
    }
}
