import ArgumentParser
import CaptureKit
import CoreGraphics
import Dispatch
import FastCapCore
import Foundation
import os

enum ListTarget: String, ExpressibleByArgument, CaseIterable {
    case displays
    case windows
}

public struct FcapCommand: AsyncParsableCommand {
    public static let configuration = CommandConfiguration(
        commandName: "fcap",
        abstract: "Screen OCR stream for AI agents",
        discussion: """
            Captures macOS screen content via ScreenCaptureKit, extracts text \
            with Vision OCR, and streams results to stdout. Designed as a \
            pipeline input source for CLI-based AI agents.

            Output formats:
              (default)    LLM-optimized text with [x,y] positions
              --json       NDJSON for programmatic consumers (jq, scripts)
              --text-only  Text only — no coordinates or confidence
              --verbose    Add [x,y,w,h], confidence, and scale

            Target priority: --app > --window > --display > primary display

            Signals: SIGINT/SIGTERM → graceful exit (exit 0). \
            Errors are written to stdout in the active format.

            Exit codes: 0 normal, 1 runtime error, 2 usage error.

            Examples:
              fcap                          Continuous stream (every 1s)
              fcap -n 1                     Single frame snapshot
              fcap -n 1 --json              Single frame as NDJSON
              fcap -l displays              List available displays
              fcap -l windows               List visible windows
              fcap -l windows --all         List all windows (unfiltered)
              fcap --app com.apple.Safari   Capture Safari windows
              fcap -n 10 -e 2               10 frames, every 2 seconds
              fcap --json | jq .            Pipe NDJSON to jq
            """
    )

    @Option(help: ArgumentHelp("Capture specific display.", valueName: "id"))
    var display: UInt32?

    @Option(help: ArgumentHelp("Capture specific window.", valueName: "id"))
    var window: UInt32?

    @Option(help: ArgumentHelp("Capture all windows of an application.", valueName: "bundle-id"))
    var app: String?

    @Option(name: [.short, .long], help: ArgumentHelp(
        "List available targets and exit.",
        valueName: "displays|windows"
    ))
    var list: ListTarget?

    @Option(name: [.customShort("n"), .long], help: ArgumentHelp(
        "Number of frames to capture (default: continuous).",
        valueName: "n"
    ))
    var count: Int?

    @Option(name: [.customShort("e"), .long], help: ArgumentHelp(
        "Seconds between frames (minimum 1).",
        valueName: "seconds"
    ))
    var every: Int = 1

    @Flag(help: "Output as NDJSON instead of text.")
    var json = false

    @Flag(help: "Show full coordinates [x,y,w,h], confidence, and scale.")
    var verbose = false

    @Flag(help: "Output text only — no coordinates, confidence, or cursor.")
    var textOnly = false

    @Flag(help: "Show all windows in discovery (skip default filter).")
    var all = false

    var resolvedOutputFormat: OutputFormat {
        OutputFormat.resolve(json: json, verbose: verbose, textOnly: textOnly)
    }

    public init() {}

    public mutating func validate() throws {
        guard every >= 1 else {
            throw ValidationError("--every must be at least 1 second")
        }
        if let count {
            guard count >= 1 else {
                throw ValidationError("--count must be at least 1")
            }
        }
        if textOnly && verbose {
            throw ValidationError("--text-only and --verbose cannot be combined")
        }
        if textOnly && json {
            throw ValidationError("--text-only and --json cannot be combined")
        }
    }

    public func run() async throws {
        // Line-buffered stdout for pipe consumers (default is full-buffered when piped)
        setlinebuf(stdout)

        // Ignore SIGPIPE: when downstream pipe closes, print() fails silently
        // and ferror(stdout) detects the broken pipe for clean exit.
        signal(SIGPIPE, SIG_IGN)

        // Ignore SIGINT/SIGTERM at process level so DispatchSource can handle them.
        // This is process-global, acceptable for a single-command CLI.
        signal(SIGINT, SIG_IGN)
        signal(SIGTERM, SIG_IGN)

        // Extract option values to avoid capturing non-Sendable `self` (@Option
        // property wrappers) in sending closures required by addTask.
        let list = self.list
        let app = self.app
        let window = self.window
        let display = self.display
        let every = self.every
        let count = self.count
        let format = resolvedOutputFormat
        let showAll = self.all

        try await withThrowingTaskGroup(of: Void.self) { group in
            group.addTask {
                try await Self.captureLoop(
                    list: list, app: app, window: window,
                    display: display, every: every, count: count,
                    format: format, showAll: showAll
                )
            }
            group.addTask { await Self.awaitTerminationSignal() }
            try await group.next()
            group.cancelAll()
        }
    }

    private static func awaitTerminationSignal() async {
        let src1 = DispatchSource.makeSignalSource(signal: SIGINT)
        let src2 = DispatchSource.makeSignalSource(signal: SIGTERM)

        typealias State = (continuation: CheckedContinuation<Void, Never>?, resumed: Bool)
        let state = OSAllocatedUnfairLock(initialState: State(continuation: nil, resumed: false))

        // @Sendable local function: resumes continuation exactly once and cancels sources.
        // Double-resume is prevented by the `resumed` flag under lock.
        @Sendable func finish() {
            let cont: CheckedContinuation<Void, Never>? = state.withLock { s in
                guard !s.resumed else { return nil }
                s.resumed = true
                let c = s.continuation
                s.continuation = nil
                return c
            }
            cont?.resume()
            // Cancelling an inactive (not yet resumed) DispatchSource is safe — defined behavior.
            src1.cancel()
            src2.cancel()
        }

        await withTaskCancellationHandler {
            await withCheckedContinuation { continuation in
                let shouldResumeImmediately = state.withLock { s -> Bool in
                    if s.resumed { return true }
                    s.continuation = continuation
                    return false
                }
                if shouldResumeImmediately {
                    continuation.resume()
                    return
                }
                src1.setEventHandler { finish() }
                src2.setEventHandler { finish() }
                src1.resume()
                src2.resume()
            }
        } onCancel: {
            finish()
        }
    }

    private static func captureLoop(
        list: ListTarget?,
        app: String?,
        window: UInt32?,
        display: UInt32?,
        every: Int,
        count: Int?,
        format: OutputFormat,
        showAll: Bool
    ) async throws {
        // Priority 0: Permission check (before any ScreenCaptureKit operation)
        guard ScreenPermission.isAuthorized() else {
            switch format {
            case .json, .jsonVerbose:
                writeLine(NDJSONWriter.serializeError(.permissionDenied))
            case .text, .textVerbose, .textOnly:
                writeLine(TextFormatter.formatError(.permissionDenied))
            }
            throw ExitCode(1)
        }

        // Priority 1: Discovery (-l takes precedence over capture options)
        if let list {
            do {
                switch list {
                case .displays:
                    let displays = try await ScreenDiscovery.displays()
                    switch format {
                    case .json, .jsonVerbose:
                        writeLine(NDJSONWriter.serialize(displays))
                    case .text, .textVerbose, .textOnly:
                        writeLine(TextFormatter.formatDisplays(displays))
                    }
                case .windows:
                    let allWindows = try await ScreenDiscovery.windows()
                    let windows = showAll ? allWindows : WindowFilter.applyDefault(allWindows)
                    switch format {
                    case .json, .jsonVerbose:
                        writeLine(NDJSONWriter.serialize(windows))
                    case .text, .textVerbose, .textOnly:
                        writeLine(TextFormatter.formatWindows(windows, showAll: showAll))
                    }
                }
            } catch let error as CaptureError {
                switch format {
                case .json, .jsonVerbose:
                    writeLine(NDJSONWriter.serializeError(error))
                case .text, .textVerbose, .textOnly:
                    writeLine(TextFormatter.formatError(error))
                }
                throw ExitCode(1)
            } catch {
                switch format {
                case .json, .jsonVerbose:
                    writeLine(NDJSONWriter.serializeInternalError(error))
                case .text, .textVerbose, .textOnly:
                    writeLine(TextFormatter.formatInternalError(error))
                }
                throw ExitCode(1)
            }
            return
        }

        // Priority 2: Capture (--app > --window > --display > primaryDisplay)
        let source: CaptureSource = if let app { .application(bundleID: app) }
            else if let window { .window(id: CGWindowID(window)) }
            else if let display { .display(id: CGDirectDisplayID(display)) }
            else { .primaryDisplay }

        let config = CaptureConfig(source: source, frameInterval: TimeInterval(every))

        do {
            let capturer = try await ScreenCapturer(config: config)
            let frameStream = CapturePipeline.frames(
                from: await capturer.capturedImages()
            )

            if let count {
                for try await frame in frameStream.prefix(count) {
                    guard emitFrame(frame, format: format) else { break }
                }
            } else {
                for try await frame in frameStream {
                    guard emitFrame(frame, format: format) else { break }
                }
            }
        } catch let error as CaptureError {
            switch format {
            case .json, .jsonVerbose:
                writeLine(NDJSONWriter.serializeError(error))
            case .text, .textVerbose, .textOnly:
                writeLine(TextFormatter.formatError(error))
            }
            throw ExitCode(1)
        } catch is CancellationError {
            // SIGINT/SIGTERM → graceful exit
            return
        } catch {
            switch format {
            case .json, .jsonVerbose:
                writeLine(NDJSONWriter.serializeInternalError(error))
            case .text, .textVerbose, .textOnly:
                writeLine(TextFormatter.formatInternalError(error))
            }
            throw ExitCode(1)
        }
    }

    /// Format and write a frame, adding a blank line delimiter for text formats.
    /// Returns false on stdout error (e.g. broken pipe).
    private static func emitFrame(_ frame: Frame, format: OutputFormat) -> Bool {
        let line: String
        switch format {
        case .text:
            line = TextFormatter.formatFrame(frame)
        case .textVerbose:
            line = TextFormatter.formatFrame(frame, verbose: true)
        case .textOnly:
            line = TextFormatter.formatTextOnly(frame)
        case .json:
            line = NDJSONWriter.serialize(frame)
        case .jsonVerbose:
            line = NDJSONWriter.serialize(frame, verbose: true)
        }
        guard writeLine(line) else { return false }
        switch format {
        case .text, .textVerbose, .textOnly:
            guard writeLine("") else { return false }
        case .json, .jsonVerbose:
            break
        }
        return true
    }

    /// Write a line to stdout. Returns false on stdout error (e.g. broken pipe).
    /// Relies on setlinebuf(stdout) being called in run() — no explicit fflush needed.
    @discardableResult
    private static func writeLine(_ line: String) -> Bool {
        print(line)
        return ferror(stdout) == 0
    }
}
