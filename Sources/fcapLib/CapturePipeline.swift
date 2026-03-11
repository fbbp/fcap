import CaptureKit
import FastCapCore
import OCRKit

/// Converts a stream of raw captured images into OCR-processed Frames.
///
/// Migrated from ScreenCapturer Stage 2. Owns the OCR 3-consecutive-failure
/// abort policy: if OCR fails 3 times in a row, the stream terminates with
/// `CaptureError.ocrFailed`.
enum CapturePipeline {

    /// Transform a `CapturedImage` stream into a `Frame` stream via OCR.
    ///
    /// - Parameter imageStream: Raw captured images from `ScreenCapturer.capturedImages()`.
    /// - Returns: An `AsyncThrowingStream` of OCR-processed `Frame` values.
    static func frames(
        from imageStream: AsyncThrowingStream<CapturedImage, Error>
    ) -> AsyncThrowingStream<Frame, Error> {
        AsyncThrowingStream<Frame, Error> { continuation in
            // Task.detached: run on cooperative pool, not caller's isolation.
            // Under NonisolatedNonsendingByDefault, plain Task { } inherits
            // caller isolation and deadlocks when the consumer blocks on the same context.
            let task = Task.detached {
                // [C-3] OCR failure counter: 3 consecutive failures → terminate
                var consecutiveOCRFailures = 0

                do {
                    for try await captured in imageStream {
                        if Task.isCancelled {
                            continuation.finish()
                            return
                        }

                        do {
                            let text = try await OCREngine.recognizeText(
                                in: captured.image)
                            consecutiveOCRFailures = 0
                            // text may be [] for blank screens — valid, emit frame
                            let frame = Frame(
                                timestamp: captured.timestamp,
                                sequenceNumber: captured.sequenceNumber,
                                metadata: FrameMetadata(
                                    width: captured.width,
                                    height: captured.height,
                                    scale: captured.scaleFactor,
                                    windowID: captured.windowID,
                                    windowTitle: captured.windowTitle,
                                    bundleID: captured.bundleID,
                                    cursorPosition: captured.cursorPosition
                                ),
                                textContent: text
                            )
                            continuation.yield(frame)
                        } catch {
                            consecutiveOCRFailures += 1
                            if consecutiveOCRFailures >= 3 {
                                continuation.finish(
                                    throwing: CaptureError.ocrFailed)
                                return
                            }
                            continue  // skip frame, seq gap signals consumer
                        }
                    }
                    continuation.finish()
                } catch {
                    // Propagate stream errors to consumer
                    continuation.finish(throwing: error)
                }
            }

            continuation.onTermination = { @Sendable _ in
                task.cancel()
            }
        }
    }
}
