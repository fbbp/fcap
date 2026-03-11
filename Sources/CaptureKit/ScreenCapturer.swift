import CoreGraphics
import CoreImage
import CoreMedia
import FastCapCore
import Foundation
import OSLog
import ScreenCaptureKit

// MARK: - CapturedImage

/// Raw screen capture output before OCR processing.
/// @unchecked Sendable: CGImage is immutable + atomic refcount.
/// OCREngine.recognizeText(in:) already crosses this boundary (OCREngine.swift:17).
package struct CapturedImage: @unchecked Sendable {
    package let image: CGImage
    package let sequenceNumber: Int
    package let timestamp: Date
    package let width: Int
    package let height: Int
    package let scaleFactor: Double
    package let cursorPosition: CGPoint?
    package let windowID: CGWindowID?
    package let windowTitle: String?
    package let bundleID: String?

    package init(
        image: CGImage,
        sequenceNumber: Int,
        timestamp: Date,
        width: Int,
        height: Int,
        scaleFactor: Double,
        cursorPosition: CGPoint?,
        windowID: CGWindowID?,
        windowTitle: String?,
        bundleID: String?
    ) {
        self.image = image
        self.sequenceNumber = sequenceNumber
        self.timestamp = timestamp
        self.width = width
        self.height = height
        self.scaleFactor = scaleFactor
        self.cursorPosition = cursorPosition
        self.windowID = windowID
        self.windowTitle = windowTitle
        self.bundleID = bundleID
    }
}

/// Wraps a non-Sendable value for use in @Sendable closures.
/// Safety: SCStream is an Objective-C framework type with thread-safe stopCapture().
private struct UncheckedSendableBox<T>: @unchecked Sendable { let value: T }

// MARK: - ResolvedCapture

private struct ResolvedCapture {
    let contentFilter: SCContentFilter
    let streamWidth: Int
    let streamHeight: Int
    let displayScale: Double
    let normalizationBounds: CGRect
    let windowID: CGWindowID?
    let windowTitle: String?
    let bundleID: String?

    /// DRY helper for .primaryDisplay and .display(id:) modes.
    static func from(
        display: SCDisplay,
        excludingApplications: [SCRunningApplication] = [],
        exceptingWindows: [SCWindow] = []
    ) -> ResolvedCapture {
        let displayID = display.displayID
        return ResolvedCapture(
            contentFilter: SCContentFilter(
                display: display,
                excludingApplications: excludingApplications,
                exceptingWindows: exceptingWindows
            ),
            streamWidth: CGDisplayPixelsWide(displayID),
            streamHeight: CGDisplayPixelsHigh(displayID),
            displayScale: Double(CGDisplayPixelsWide(displayID)) / Double(display.width),
            normalizationBounds: display.frame,
            windowID: nil,
            windowTitle: nil,
            bundleID: nil
        )
    }
}

// MARK: - StreamOutput (delegate — fleshed out in Step 3)

/// Serial delegate queue guarantees single-threaded access to mutable state (seq).
/// continuation (AsyncThrowingStream.Continuation) is Sendable and thread-safe.
final class StreamOutput: NSObject, SCStreamOutput, SCStreamDelegate, @unchecked Sendable {
    private static let logger = Logger(subsystem: "com.fcap", category: "StreamOutput")
    private let continuation: AsyncThrowingStream<CapturedImage, Error>.Continuation
    private let ciContext: CIContext
    private let normalizationBounds: CGRect
    private let scaleFactor: Double
    private let windowID: CGWindowID?
    private let windowTitle: String?
    private let bundleID: String?
    private var seq: Int = 0

    init(
        continuation: AsyncThrowingStream<CapturedImage, Error>.Continuation,
        normalizationBounds: CGRect,
        scaleFactor: Double,
        windowID: CGWindowID? = nil,
        windowTitle: String? = nil,
        bundleID: String? = nil
    ) {
        self.continuation = continuation
        self.ciContext = CIContext(options: [.cacheIntermediates: false])
        self.normalizationBounds = normalizationBounds
        self.scaleFactor = scaleFactor
        self.windowID = windowID
        self.windowTitle = windowTitle
        self.bundleID = bundleID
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

        // C3, W11r3: Cursor normalization with normalizationBounds zero-size guard
        var cursorPosition: CGPoint?
        if let event = CGEvent(source: nil),
           normalizationBounds.width > 0, normalizationBounds.height > 0 {
            let cursor = event.location
            let nx = max(0, min(1,
                (cursor.x - normalizationBounds.origin.x) / normalizationBounds.width))
            let ny = max(0, min(1,
                (cursor.y - normalizationBounds.origin.y) / normalizationBounds.height))
            cursorPosition = CGPoint(x: nx, y: ny)
        }

        let captured = CapturedImage(
            image: cgImage,
            sequenceNumber: seq,
            timestamp: Date(),
            width: cgImage.width,
            height: cgImage.height,
            scaleFactor: scaleFactor,
            cursorPosition: cursorPosition,
            windowID: windowID,
            windowTitle: windowTitle,
            bundleID: bundleID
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
        case active(AsyncThrowingStream<CapturedImage, Error>.Continuation)
        case consumed
    }

    private var scStream: SCStream?
    private var streamOutput: StreamOutput?
    private var state: StreamState = .idle
    private let displayScale: Double
    private let normalizationBounds: CGRect
    private let captureWindowID: CGWindowID?
    private let captureWindowTitle: String?
    private let captureBundleID: String?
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

        // [W-3] Compute exclusion data (used only for display modes)
        let terminalBundleIDs: Set<String> = config.autoExcludeTerminal
            ? TerminalExclusion.detectTerminalBundleIDs()
            : []
        let excludedWindows = TerminalExclusion.windowsToExclude(
            terminalBundleIDs: terminalBundleIDs, from: content.windows
        )
        let excludedApps = TerminalExclusion.applicationsToExclude(
            bundleIDs: config.excludeBundleIDs, from: content.applications
        )

        let resolved: ResolvedCapture

        switch config.source {
        case .primaryDisplay:
            guard let main = displays.first(where: { CGDisplayIsMain($0.displayID) != 0 }) else {
                throw CaptureError.displayNotFound(id: CGMainDisplayID())
            }
            resolved = ResolvedCapture.from(
                display: main,
                excludingApplications: excludedApps,
                exceptingWindows: excludedWindows
            )

        case .display(let id):
            guard let found = displays.first(where: { $0.displayID == id }) else {
                throw CaptureError.displayNotFound(id: id)
            }
            resolved = ResolvedCapture.from(
                display: found,
                excludingApplications: excludedApps,
                exceptingWindows: excludedWindows
            )

        case .window(let id):
            guard let targetWindow = content.windows.first(where: { $0.windowID == id }) else {
                throw CaptureError.windowNotFound(id: id)
            }
            // [W-1] Derive displayScale from containing display
            let containingDisplayID = ScreenDiscovery.resolveDisplayID(
                for: targetWindow, displays: displays
            )
            guard let containingDisplay = displays.first(where: {
                $0.displayID == containingDisplayID
            }) else {
                throw CaptureError.displayNotFound(id: containingDisplayID)
            }
            let windowDisplayScale = Double(CGDisplayPixelsWide(containingDisplayID))
                / Double(containingDisplay.width)
            resolved = ResolvedCapture(
                contentFilter: SCContentFilter(desktopIndependentWindow: targetWindow),
                streamWidth: Int((targetWindow.frame.width * windowDisplayScale).rounded()),
                streamHeight: Int((targetWindow.frame.height * windowDisplayScale).rounded()),
                displayScale: windowDisplayScale,
                // [C-1] normalizationBounds = targetWindow.frame (NOT display frame)
                normalizationBounds: targetWindow.frame,
                windowID: targetWindow.windowID,
                windowTitle: targetWindow.title,
                bundleID: targetWindow.owningApplication?.bundleIdentifier
            )

        case .application(let bundleID):
            guard let app = content.applications.first(where: {
                $0.bundleIdentifier == bundleID
            }) else {
                throw CaptureError.applicationNotFound(bundleID: bundleID)
            }
            let appWindows = content.windows.filter {
                $0.owningApplication?.bundleIdentifier == bundleID
            }
            guard !appWindows.isEmpty else {
                throw CaptureError.applicationNotFound(bundleID: bundleID)
            }
            // [C-2] Resolve display: prefer on-screen windows
            let referenceWindow = appWindows.first(where: { $0.isOnScreen }) ?? appWindows[0]
            let displayID = ScreenDiscovery.resolveDisplayID(
                for: referenceWindow, displays: displays
            )
            guard let display = displays.first(where: { $0.displayID == displayID }) else {
                throw CaptureError.displayNotFound(id: displayID)
            }
            // [W-3] No terminal exclusion for .application mode
            resolved = ResolvedCapture(
                contentFilter: SCContentFilter(
                    display: display,
                    including: [app],
                    exceptingWindows: []
                ),
                streamWidth: CGDisplayPixelsWide(displayID),
                streamHeight: CGDisplayPixelsHigh(displayID),
                displayScale: Double(CGDisplayPixelsWide(displayID)) / Double(display.width),
                normalizationBounds: display.frame,
                windowID: nil,
                windowTitle: nil,
                bundleID: bundleID
            )
        }

        // Common setup from resolved
        self.contentFilter = resolved.contentFilter
        self.normalizationBounds = resolved.normalizationBounds
        self.displayScale = resolved.displayScale
        self.captureWindowID = resolved.windowID
        self.captureWindowTitle = resolved.windowTitle
        self.captureBundleID = resolved.bundleID

        let cfg = SCStreamConfiguration()
        cfg.minimumFrameInterval = CMTime(seconds: config.frameInterval, preferredTimescale: 1000)
        cfg.showsCursor = true
        cfg.pixelFormat = kCVPixelFormatType_32BGRA
        cfg.width = resolved.streamWidth
        cfg.height = resolved.streamHeight
        self.streamConfig = cfg
    }

    /// W-1: Cleanup actor-isolated state from onTermination handler.
    private func markConsumed() {
        state = .consumed
        scStream = nil
        streamOutput = nil
    }

    /// Returns a stream of raw captured images (Stage 1 only).
    /// OCR processing is handled downstream by CapturePipeline (fcapLib).
    package func capturedImages() -> AsyncThrowingStream<CapturedImage, Error> {
        // W15: Only allow single use; return empty stream if not idle
        guard case .idle = state else {
            return AsyncThrowingStream { $0.finish() }
        }

        let (imageStream, imageContinuation) = AsyncThrowingStream<CapturedImage, Error>.makeStream(
            of: CapturedImage.self,
            bufferingPolicy: .bufferingNewest(1)
        )

        // Create StreamOutput delegate
        let streamOutput = StreamOutput(
            continuation: imageContinuation,
            normalizationBounds: normalizationBounds,
            scaleFactor: displayScale,
            windowID: captureWindowID,
            windowTitle: captureWindowTitle,
            bundleID: captureBundleID
        )
        self.streamOutput = streamOutput

        // W10: Create SCStream in capturedImages(), not in init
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
            imageContinuation.finish(throwing: CaptureError.streamFailed(
                description: error.localizedDescription))
            state = .consumed
            self.scStream = nil
            self.streamOutput = nil
            let streamError = CaptureError.streamFailed(
                description: error.localizedDescription)
            return AsyncThrowingStream { $0.finish(throwing: streamError) }
        }

        // C6: Wrap SCStream for @Sendable closure / Task capture (non-Sendable)
        let streamBox = UncheckedSendableBox(value: scStream)

        // W-3: Cleanup handler — stop SCStream and mark consumed on termination.
        // INVARIANT: All operations in onTermination handlers MUST be idempotent.
        imageContinuation.onTermination = { @Sendable [weak self] _ in
            Task { try? await streamBox.value.stopCapture() }
            Task { await self?.markConsumed() }
        }

        // Start capture in a Task (capturedImages() is synchronous from caller's perspective)
        Task { [streamBox] in
            do {
                try await streamBox.value.startCapture()
            } catch {
                // W8: startCapture failure → finish continuation
                imageContinuation.finish(
                    throwing: CaptureError.streamFailed(
                        description: error.localizedDescription))
                self.state = .consumed
                self.scStream = nil
                self.streamOutput = nil
            }
        }

        state = .active(imageContinuation)

        return imageStream
    }
}
