import Darwin
import Foundation
import ScreenCaptureKit

enum TerminalExclusion {

    static let knownTerminals: [String: String] = [
        "Apple_Terminal": "com.apple.Terminal",
        "iTerm.app": "com.googlecode.iterm2",
        "vscode": "com.microsoft.VSCode",
        "Alacritty": "io.alacritty",
        "ghostty": "com.mitchellh.ghostty",
    ]

    /// Detect terminal bundle IDs that should be excluded from capture.
    /// Returns empty set if detection fails (silently skip — spec §3.1).
    static func detectTerminalBundleIDs() -> Set<String> {
        var result = Set<String>()

        // Layer 1: $TERM_PROGRAM → known bundle ID (O(1))
        if let termProgram = ProcessInfo.processInfo.environment["TERM_PROGRAM"],
           let bundleID = knownTerminals[termProgram] {
            result.insert(bundleID)
        }

        // Layer 2: Process tree walk → nearest .app ancestor → bundle ID
        if let ancestorBundleID = findAncestorAppBundleID() {
            result.insert(ancestorBundleID)
        }

        return result
    }

    /// Walk process tree via sysctl to find nearest .app ancestor's bundle ID.
    private static func findAncestorAppBundleID() -> String? {
        var pid = getpid()

        // Walk up to 20 ancestors (safety limit)
        for _ in 0..<20 {
            pid = parentPID(of: pid)
            if pid <= 1 { break }  // reached launchd/init

            guard let path = processPath(of: pid) else { continue }

            // Find .app bundle in path: /path/to/Foo.app/Contents/MacOS/Foo
            // Walk path components to find the .app directory
            let url = URL(fileURLWithPath: path)
            var current = url.deletingLastPathComponent()
            while current.path != "/" {
                if current.pathExtension == "app" {
                    if let bundle = Bundle(url: current) {
                        return bundle.bundleIdentifier
                    }
                }
                current = current.deletingLastPathComponent()
            }
        }

        return nil
    }

    /// Get parent PID via sysctl KERN_PROC.
    private static func parentPID(of pid: pid_t) -> pid_t {
        var info = kinfo_proc()
        var size = MemoryLayout<kinfo_proc>.size
        var mib: [Int32] = [CTL_KERN, KERN_PROC, KERN_PROC_PID, pid]
        let result = sysctl(&mib, UInt32(mib.count), &info, &size, nil, 0)
        guard result == 0 else { return 0 }
        return info.kp_eproc.e_ppid
    }

    /// Get process executable path via proc_pidpath.
    /// [W-2] Buffer via withUnsafeTemporaryAllocation, size 4*MAXPATHLEN (4096).
    /// Note: PROC_PIDPATHINFO_MAXSIZE C macro is unavailable in Swift; use literal.
    private static let pidPathMaxSize = 4 * Int(MAXPATHLEN)  // 4096

    private static func processPath(of pid: pid_t) -> String? {
        withUnsafeTemporaryAllocation(byteCount: pidPathMaxSize, alignment: 1) {
            buffer in
            let length = proc_pidpath(pid, buffer.baseAddress!, UInt32(buffer.count))
            guard length > 0 else { return nil }
            return String(cString: buffer.baseAddress!.assumingMemoryBound(to: CChar.self))
        }
    }

    /// Collect SCWindow objects to exclude based on terminal bundle IDs.
    /// Used for display-mode captures to pass to `exceptingWindows:`.
    static func windowsToExclude(
        terminalBundleIDs: Set<String>,
        from windows: [SCWindow]
    ) -> [SCWindow] {
        guard !terminalBundleIDs.isEmpty else { return [] }
        return windows.filter { window in
            guard let bundleID = window.owningApplication?.bundleIdentifier else { return false }
            return terminalBundleIDs.contains(bundleID)
        }
    }

    /// Collect SCRunningApplication objects to exclude based on bundle IDs.
    /// Used for `excludingApplications:` parameter.
    static func applicationsToExclude(
        bundleIDs: Set<String>,
        from applications: [SCRunningApplication]
    ) -> [SCRunningApplication] {
        guard !bundleIDs.isEmpty else { return [] }
        return applications.filter { app in
            bundleIDs.contains(app.bundleIdentifier)
        }
    }
}
