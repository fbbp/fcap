import FastCapCore

enum ErrorMapping {
    struct ErrorInfo {
        let code: String
        let fix: String?
    }

    static func map(_ error: CaptureError) -> ErrorInfo {
        switch error {
        case .permissionDenied:
            ErrorInfo(
                code: "permission_denied",
                fix: "Open System Settings -> Privacy & Security -> Screen Recording and grant access"
            )
        case .displayNotFound:
            ErrorInfo(
                code: "display_not_found",
                fix: "Run 'fcap -l displays' to list available displays"
            )
        case .windowNotFound:
            ErrorInfo(
                code: "window_not_found",
                fix: "Run 'fcap -l windows' to list available windows"
            )
        case .applicationNotFound:
            ErrorInfo(
                code: "application_not_found",
                fix: "Verify the bundle ID and ensure the application is running"
            )
        case .ocrFailed:
            ErrorInfo(code: "ocr_failed", fix: nil)
        case .streamFailed:
            ErrorInfo(code: "stream_failed", fix: nil)
        }
    }
}
