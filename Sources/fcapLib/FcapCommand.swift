import ArgumentParser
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
        abstract: "Screen OCR to NDJSON stream"
    )

    @Option var display: UInt32?
    @Option var window: UInt32?
    @Option var app: String?
    @Option(name: [.short, .long]) var list: ListTarget?
    @Option(name: [.customShort("n"), .long]) var count: Int?
    @Option(name: [.customShort("e"), .long]) var every: Int = 1
    @Flag var json = false
    @Flag var verbose = false
    @Flag var textOnly = false
    @Flag var all = false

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

        try await withThrowingTaskGroup(of: Void.self) { group in
            group.addTask {
                try await Self.captureLoop(
                    list: list, app: app, window: window,
                    display: display, every: every, count: count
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
        count: Int?
    ) async throws {
        // Priority 0: Permission check (before any ScreenCaptureKit operation)
        guard ScreenPermission.isAuthorized() else {
            writeLine(NDJSONWriter.serializeError(.permissionDenied))
            throw ExitCode(1)
        }

        // Priority 1: Discovery (-l takes precedence over capture options)
        if let list {
            do {
                switch list {
                case .displays:
                    let displays = try await ScreenDiscovery.displays()
                    writeLine(NDJSONWriter.serialize(displays))
                case .windows:
                    let windows = try await ScreenDiscovery.windows()
                    writeLine(NDJSONWriter.serialize(windows))
                }
            } catch let error as CaptureError {
                writeLine(NDJSONWriter.serializeError(error))
                throw ExitCode(1)
            } catch {
                writeLine(NDJSONWriter.serializeInternalError(error))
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

            if let count {
                for try await frame in await capturer.frames().prefix(count) {
                    guard writeLine(NDJSONWriter.serialize(frame)) else { break }
                }
            } else {
                for try await frame in await capturer.frames() {
                    guard writeLine(NDJSONWriter.serialize(frame)) else { break }
                }
            }
        } catch let error as CaptureError {
            writeLine(NDJSONWriter.serializeError(error))
            throw ExitCode(1)
        } catch is CancellationError {
            // SIGINT/SIGTERM → graceful exit
            return
        } catch {
            writeLine(NDJSONWriter.serializeInternalError(error))
            throw ExitCode(1)
        }
    }

    /// Write a line to stdout. Returns false on stdout error (e.g. broken pipe).
    /// Relies on setlinebuf(stdout) being called in run() — no explicit fflush needed.
    @discardableResult
    private static func writeLine(_ line: String) -> Bool {
        print(line)
        return ferror(stdout) == 0
    }
}
