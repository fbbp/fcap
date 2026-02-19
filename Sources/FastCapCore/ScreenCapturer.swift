import CoreGraphics
import CoreImage
import CoreMedia
import OSLog
import ScreenCaptureKit

// MARK: - Internal types

/// @unchecked Sendable: CGImage is immutable + atomic refcount.
/// OCREngine.recognizeText(in:) already crosses this boundary (OCREngine.swift:17).
struct CapturedImage: @unchecked Sendable {
    let image: CGImage
    let sequenceNumber: Int
    let timestamp: Date
    let width: Int
    let height: Int
    let scaleFactor: Double
    let cursorPosition: CGPoint?
}

/// Wraps a non-Sendable value for use in @Sendable closures.
/// Safety: SCStream is an Objective-C framework type with thread-safe stopCapture().
private struct UncheckedSendableBox<T>: @unchecked Sendable { let value: T }

// MARK: - StreamOutput (delegate — fleshed out in Step 3)

/// Serial delegate queue guarantees single-threaded access to mutable state (seq).
/// continuation (AsyncThrowingStream.Continuation) is Sendable and thread-safe.
final class StreamOutput: NSObject, SCStreamOutput, SCStreamDelegate, @unchecked Sendable {
    private static let logger = Logger(subsystem: "com.fcap", category: "StreamOutput")
    private let continuation: AsyncThrowingStream<CapturedImage, Error>.Continuation
    private let ciContext: CIContext
    private let displayBounds: CGRect
    private let scaleFactor: Double
    private var seq: Int = 0

    init(
        continuation: AsyncThrowingStream<CapturedImage, Error>.Continuation,
        displayBounds: CGRect,
        scaleFactor: Double
    ) {
        self.continuation = continuation
        self.ciContext = CIContext(options: [.cacheIntermediates: false])
        self.displayBounds = displayBounds
        self.scaleFactor = scaleFactor
    }

    func stream(
        _ stream: SCStream,
        didOutputSampleBuffer sampleBuffer: CMSampleBuffer,
        of type: SCStreamOutputType
    ) {
        guard type == .screen else { return }

        // W6: Only process complete frames
        guard let attachments = CMSampleBufferGetSampleAttachmentsArray(
            sampleBuffer, createIfNecessary: false
        ) as? [[SCStreamFrameInfo: Any]],
            let statusValue = attachments.first?[.status] as? Int,
            let status = SCFrameStatus(rawValue: statusValue),
            status == .complete else {
            return
        }

        // N5: CVPixelBuffer must not be held beyond callback.
        // CIContext.createCGImage copies to a new buffer.
        guard let pixelBuffer = sampleBuffer.imageBuffer else {
            Self.logger.warning("No image buffer in sample buffer")
            return
        }

        let ciImage = CIImage(cvPixelBuffer: pixelBuffer)
        guard let cgImage = ciContext.createCGImage(
            ciImage, from: ciImage.extent
        ) else {
            Self.logger.warning("CGImage conversion failed")
            return
        }

        seq += 1

        // C3, W11r3: Cursor normalization with displayBounds zero-size guard
        var cursorPosition: CGPoint?
        if let event = CGEvent(source: nil),
           displayBounds.width > 0, displayBounds.height > 0 {
            let cursor = event.location
            let nx = max(0, min(1,
                (cursor.x - displayBounds.origin.x) / displayBounds.width))
            let ny = max(0, min(1,
                (cursor.y - displayBounds.origin.y) / displayBounds.height))
            cursorPosition = CGPoint(x: nx, y: ny)
        }

        let captured = CapturedImage(
            image: cgImage,
            sequenceNumber: seq,
            timestamp: Date(),
            width: cgImage.width,
            height: cgImage.height,
            scaleFactor: scaleFactor,
            cursorPosition: cursorPosition
        )
        continuation.yield(captured)
    }

    func stream(_ stream: SCStream, didStopWithError error: Error) {
        continuation.finish(
            throwing: CaptureError.streamFailed(description: error.localizedDescription)
        )
    }
}

// MARK: - ScreenCapturer

public actor ScreenCapturer {

    private enum StreamState {
        case idle
        case active(AsyncThrowingStream<Frame, Error>.Continuation)
        case consumed
    }

    private var scStream: SCStream?
    private var streamOutput: StreamOutput?
    private var state: StreamState = .idle
    private let displayScale: Double
    private let displayBounds: CGRect
    private let contentFilter: SCContentFilter
    private let streamConfig: SCStreamConfiguration

    public init(config: CaptureConfig) async throws {
        let content: SCShareableContent
        do {
            content = try await SCShareableContent.excludingDesktopWindows(
                false, onScreenWindowsOnly: false
            )
        } catch {
            throw ScreenDiscovery.mapError(error)
        }

        let displays = content.displays

        let display: SCDisplay
        switch config.source {
        case .primaryDisplay:
            guard let main = displays.first(where: { CGDisplayIsMain($0.displayID) != 0 }) else {
                throw CaptureError.displayNotFound(id: CGMainDisplayID())
            }
            display = main
        case .display(let id):
            guard let found = displays.first(where: { $0.displayID == id }) else {
                throw CaptureError.displayNotFound(id: id)
            }
            display = found
        case .window(let id):
            throw CaptureError.windowNotFound(id: id)
        case .application(let bundleID):
            throw CaptureError.applicationNotFound(bundleID: bundleID)
        }

        let displayID = display.displayID

        // Build content filter
        self.contentFilter = SCContentFilter(
            display: display,
            excludingApplications: [],
            exceptingWindows: []
        )

        // Build stream configuration
        let cfg = SCStreamConfiguration()
        cfg.minimumFrameInterval = CMTime(
            value: Int64(exactly: config.frameInterval)!,
            timescale: 1
        )
        // V2: capturesCursor does not exist on macOS 15 SDK; showsCursor only
        cfg.showsCursor = true
        cfg.pixelFormat = kCVPixelFormatType_32BGRA
        cfg.width = CGDisplayPixelsWide(displayID)
        cfg.height = CGDisplayPixelsHigh(displayID)
        self.streamConfig = cfg

        // Store display metadata
        self.displayScale = Double(CGDisplayPixelsWide(displayID)) / Double(display.width)
        self.displayBounds = display.frame
    }

    /// W-1: Cleanup actor-isolated state from onTermination handler.
    private func markConsumed() {
        state = .consumed
        scStream = nil
        streamOutput = nil
    }

    public func frames() -> AsyncThrowingStream<Frame, Error> {
        // W15: Only allow single use; return empty stream if not idle
        guard case .idle = state else {
            return AsyncThrowingStream { $0.finish() }
        }

        // Stage 1: Raw stream — captures CGImages from SCStream delegate
        let (rawStream, rawContinuation) = AsyncThrowingStream<CapturedImage, Error>.makeStream(
            of: CapturedImage.self,
            bufferingPolicy: .bufferingNewest(1)
        )

        // Create StreamOutput delegate
        let streamOutput = StreamOutput(
            continuation: rawContinuation,
            displayBounds: displayBounds,
            scaleFactor: displayScale
        )
        self.streamOutput = streamOutput

        // W10: Create SCStream in frames(), not in init
        let scStream = SCStream(
            filter: contentFilter,
            configuration: streamConfig,
            delegate: streamOutput
        )
        self.scStream = scStream

        // C2: Dedicated serial queue for delegate callbacks
        let delegateQueue = DispatchQueue(label: "com.fcap.stream-output")
        do {
            try scStream.addStreamOutput(
                streamOutput, type: .screen, sampleHandlerQueue: delegateQueue
            )
        } catch {
            rawContinuation.finish(throwing: CaptureError.streamFailed(
                description: error.localizedDescription))
            state = .consumed
            self.scStream = nil
            self.streamOutput = nil
            let streamError = CaptureError.streamFailed(
                description: error.localizedDescription)
            return AsyncThrowingStream { $0.finish(throwing: streamError) }
        }

        // Stage 2: Frame stream — consumer-facing, delivers OCR-processed frames
        let (frameStream, frameContinuation) = AsyncThrowingStream<Frame, Error>.makeStream(
            of: Frame.self
        )

        // C6: Wrap SCStream for @Sendable closure / Task capture (non-Sendable)
        let streamBox = UncheckedSendableBox(value: scStream)

        // W-3: Set base cleanup handler before returning frameStream.
        // If consumer cancels before the inner Task runs, this ensures
        // rawStream termination and SCStream stop. innerTask doesn't exist
        // yet, but rawContinuation.finish() will naturally unblock it if created later.
        frameContinuation.onTermination = { @Sendable [weak self] _ in
            rawContinuation.finish()
            Task { try? await streamBox.value.stopCapture() }
            Task { await self?.markConsumed() }
        }

        // Start capture and inner pipeline in a Task
        // (frames() is synchronous from caller's perspective)
        Task { [streamBox] in
            do {
                try await streamBox.value.startCapture()
            } catch {
                // W8: startCapture failure → finish both continuations
                rawContinuation.finish(
                    throwing: CaptureError.streamFailed(
                        description: error.localizedDescription))
                frameContinuation.finish(
                    throwing: CaptureError.streamFailed(
                        description: error.localizedDescription))
                self.state = .consumed
                self.scStream = nil
                self.streamOutput = nil
                return
            }

            // R2: Task.detached — run on cooperative pool, not actor executor
            // V4: All captured values are Sendable
            let innerTask = Task.detached {
                do {
                    for try await captured in rawStream {
                        // W12r3: Check cancellation
                        if Task.isCancelled {
                            frameContinuation.finish()
                            return
                        }
                        let text = try? await OCREngine.recognizeText(
                            in: captured.image)
                        guard let text else { continue }
                        let frame = Frame(
                            timestamp: captured.timestamp,
                            sequenceNumber: captured.sequenceNumber,
                            metadata: FrameMetadata(
                                width: captured.width,
                                height: captured.height,
                                scale: captured.scaleFactor,
                                cursorPosition: captured.cursorPosition
                            ),
                            textContent: text
                        )
                        frameContinuation.yield(frame)
                    }
                    frameContinuation.finish()
                } catch {
                    // C7: Propagate stream errors to consumer
                    frameContinuation.finish(throwing: error)
                }
            }

            // C4, R3, W-1, W-3: Full cleanup handler with innerTask + actor state
            frameContinuation.onTermination = { @Sendable [weak self] _ in
                rawContinuation.finish()
                innerTask.cancel()
                Task { try? await streamBox.value.stopCapture() }
                Task { await self?.markConsumed() }
            }
        }

        state = .active(frameContinuation)

        return frameStream
    }
}
