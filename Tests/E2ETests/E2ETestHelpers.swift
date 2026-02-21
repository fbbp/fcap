import Foundation
import os

// MARK: - ProcessResult

struct ProcessResult: Sendable {
    let stdout: String
    let stderr: String
    let exitCode: Int32
}

// MARK: - ProcessRunner

enum ProcessRunner {
    /// Resolved path to the fcap binary.
    /// Override: FCAP_BINARY env var. Primary: #filePath-relative resolution.
    static var binaryPath: String {
        if let override = ProcessInfo.processInfo.environment["FCAP_BINARY"] {
            guard FileManager.default.isExecutableFile(atPath: override) else {
                preconditionFailure(
                    "FCAP_BINARY override not executable at \(override)."
                )
            }
            return override
        }
        // #filePath → Tests/E2ETests/E2ETestHelpers.swift
        // Walk up to project root → .build/debug/fcap
        let thisFile = URL(fileURLWithPath: #filePath)
        let projectRoot = thisFile
            .deletingLastPathComponent() // E2ETests/
            .deletingLastPathComponent() // Tests/
            .deletingLastPathComponent() // project root
        let path = projectRoot.appendingPathComponent(".build/debug/fcap").path
        guard FileManager.default.isExecutableFile(atPath: path) else {
            preconditionFailure(
                "fcap binary not found at \(path). Run 'swift build' first."
            )
        }
        return path
    }

    /// Run fcap to completion with timeout.
    static func run(_ args: [String], timeout: TimeInterval = 10) throws -> ProcessResult {
        let process = Process()
        process.executableURL = URL(fileURLWithPath: binaryPath)
        process.arguments = args

        let stdoutPipe = Pipe()
        let stderrPipe = Pipe()
        process.standardOutput = stdoutPipe
        process.standardError = stderrPipe

        try process.run()

        // Read stdout/stderr concurrently to avoid pipe deadlock
        let stdoutLock = OSAllocatedUnfairLock(initialState: Data())
        let stderrLock = OSAllocatedUnfairLock(initialState: Data())
        let group = DispatchGroup()

        group.enter()
        DispatchQueue.global().async {
            let data = stdoutPipe.fileHandleForReading.readDataToEndOfFile()
            stdoutLock.withLock { $0 = data }
            group.leave()
        }

        group.enter()
        DispatchQueue.global().async {
            let data = stderrPipe.fileHandleForReading.readDataToEndOfFile()
            stderrLock.withLock { $0 = data }
            group.leave()
        }

        // Wait for process with timeout
        let deadline = DispatchTime.now() + timeout
        let timedOut: Bool = {
            while process.isRunning {
                if DispatchTime.now() >= deadline {
                    return true
                }
                Thread.sleep(forTimeInterval: 0.1)
            }
            return false
        }()

        if timedOut {
            // Close pipe read ends to unblock readDataToEndOfFile()
            stdoutPipe.fileHandleForReading.closeFile()
            stderrPipe.fileHandleForReading.closeFile()
            process.terminate()
            let killDeadline = DispatchTime.now() + .seconds(2)
            while process.isRunning && DispatchTime.now() < killDeadline {
                Thread.sleep(forTimeInterval: 0.1)
            }
            if process.isRunning {
                kill(process.processIdentifier, SIGKILL)
            }
            process.waitUntilExit()
            _ = group.wait(timeout: .now() + 1.0)
            throw ProcessRunnerError.timeout
        }

        // Wait for pipe reads to complete
        _ = group.wait(timeout: .now() + 2.0)

        let stdoutData: Data = stdoutLock.withLock { buffer in buffer }
        let stderrData: Data = stderrLock.withLock { buffer in buffer }

        return ProcessResult(
            stdout: String(data: stdoutData, encoding: .utf8) ?? "",
            stderr: String(data: stderrData, encoding: .utf8) ?? "",
            exitCode: process.terminationStatus
        )
    }

    /// Start fcap as an interactive subprocess (for SIGINT/SIGPIPE tests).
    static func start(_ args: [String]) throws -> RunningProcess {
        try RunningProcess(args: args)
    }
}

// MARK: - RunningProcess

/// Interactive subprocess handle for SIGINT/SIGPIPE tests.
/// Thread-safe via OSAllocatedUnfairLock for buffers.
final class RunningProcess: @unchecked Sendable {
    private let process: Process
    private let stdoutPipe: Pipe
    private let stderrPipe: Pipe
    private let stdoutBuffer: OSAllocatedUnfairLock<Data>
    private let stderrBuffer: OSAllocatedUnfairLock<Data>
    private let eofGroup: DispatchGroup
    private let eofReceived: OSAllocatedUnfairLock<Bool>

    init(args: [String]) throws {
        let process = Process()
        process.executableURL = URL(fileURLWithPath: ProcessRunner.binaryPath)
        process.arguments = args

        let stdoutPipe = Pipe()
        let stderrPipe = Pipe()
        process.standardOutput = stdoutPipe
        process.standardError = stderrPipe

        self.process = process
        self.stdoutPipe = stdoutPipe
        self.stderrPipe = stderrPipe
        self.stdoutBuffer = OSAllocatedUnfairLock(initialState: Data())
        self.stderrBuffer = OSAllocatedUnfairLock(initialState: Data())
        self.eofGroup = DispatchGroup()
        self.eofReceived = OSAllocatedUnfairLock(initialState: false)

        // Track stdout EOF
        eofGroup.enter()

        stdoutPipe.fileHandleForReading.readabilityHandler = { [stdoutBuffer, eofGroup, eofReceived] handle in
            let data = handle.availableData
            if data.isEmpty {
                // EOF — guard against double-leave
                let shouldLeave = eofReceived.withLock { received -> Bool in
                    guard !received else { return false }
                    received = true
                    return true
                }
                if shouldLeave {
                    eofGroup.leave()
                }
            } else {
                stdoutBuffer.withLock { $0.append(data) }
            }
        }

        stderrPipe.fileHandleForReading.readabilityHandler = { [stderrBuffer] handle in
            let data = handle.availableData
            if !data.isEmpty {
                stderrBuffer.withLock { $0.append(data) }
            }
        }

        try process.run()
    }

    /// Read stdout accumulated so far (non-blocking, thread-safe).
    func currentStdout() -> String {
        let data: Data = stdoutBuffer.withLock { buffer in buffer }
        return String(data: data, encoding: .utf8) ?? ""
    }

    /// Send a POSIX signal to the process via kill().
    func signal(_ sig: Int32) {
        kill(process.processIdentifier, sig)
    }

    /// Close the stdout pipe's read end (triggers EPIPE on next write).
    /// Handler nil BEFORE closeFile to prevent handler firing on invalidated fd.
    func closeStdoutReadEnd() {
        stdoutPipe.fileHandleForReading.readabilityHandler = nil
        stdoutPipe.fileHandleForReading.closeFile()
    }

    /// Wait for process exit with timeout.
    /// After process exits, waits on eofGroup to ensure all pipe data
    /// has been read by readabilityHandler before returning.
    func waitForExit(timeout: TimeInterval = 10) throws -> ProcessResult {
        let deadline = DispatchTime.now() + timeout
        while process.isRunning {
            if DispatchTime.now() >= deadline {
                terminateIfRunning()
                throw ProcessRunnerError.timeout
            }
            Thread.sleep(forTimeInterval: 0.1)
        }

        // Wait for EOF on stdout to ensure all data is read
        _ = eofGroup.wait(timeout: .now() + 1.0)

        // Clear handlers
        stdoutPipe.fileHandleForReading.readabilityHandler = nil
        stderrPipe.fileHandleForReading.readabilityHandler = nil

        let stdoutData: Data = stdoutBuffer.withLock { buffer in buffer }
        let stderrData: Data = stderrBuffer.withLock { buffer in buffer }

        return ProcessResult(
            stdout: String(data: stdoutData, encoding: .utf8) ?? "",
            stderr: String(data: stderrData, encoding: .utf8) ?? "",
            exitCode: process.terminationStatus
        )
    }

    /// Terminate if still running (cleanup).
    /// Clears readabilityHandlers before termination, then balances eofGroup.
    func terminateIfRunning() {
        stdoutPipe.fileHandleForReading.readabilityHandler = nil
        stderrPipe.fileHandleForReading.readabilityHandler = nil
        // Balance eofGroup if EOF handler never fired (prevents waitForExit hang)
        let shouldLeave = eofReceived.withLock { received -> Bool in
            guard !received else { return false }
            received = true
            return true
        }
        if shouldLeave {
            eofGroup.leave()
        }
        if process.isRunning { process.terminate() }
    }

    deinit {
        terminateIfRunning()
    }
}

// MARK: - Polling Helper

/// Poll `currentStdout()` until it contains the target string.
func waitForOutput(
    from proc: RunningProcess,
    containing target: String,
    timeout: TimeInterval = 5,
    pollInterval: TimeInterval = 0.1
) -> Bool {
    let deadline = DispatchTime.now() + timeout
    while DispatchTime.now() < deadline {
        if proc.currentStdout().contains(target) {
            return true
        }
        Thread.sleep(forTimeInterval: pollInterval)
    }
    return false
}

// MARK: - ProcessRunnerError

enum ProcessRunnerError: Error {
    case timeout
}

// MARK: - JSON Helpers

func parseJSON(_ string: String) throws -> Any {
    let data = string.data(using: .utf8) ?? Data()
    return try JSONSerialization.jsonObject(with: data)
}

func parseJSONObject(_ string: String) throws -> [String: Any] {
    guard let obj = try parseJSON(string) as? [String: Any] else {
        throw JSONParseError.unexpectedType
    }
    return obj
}

func parseJSONArray(_ string: String) throws -> [[String: Any]] {
    guard let arr = try parseJSON(string) as? [[String: Any]] else {
        throw JSONParseError.unexpectedType
    }
    return arr
}

enum JSONParseError: Error {
    case unexpectedType
}
