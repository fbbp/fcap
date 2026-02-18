import Testing

@testable import FastCapCore

@Suite("CaptureError")
struct CaptureErrorTests {

    // MARK: - Init / case construction

    @Test("All cases can be constructed")
    func allCases() {
        _ = CaptureError.permissionDenied
        _ = CaptureError.displayNotFound(id: 1)
        _ = CaptureError.windowNotFound(id: 100)
        _ = CaptureError.applicationNotFound(bundleID: "com.example.app")
        _ = CaptureError.ocrFailed
        _ = CaptureError.streamFailed(description: "test")
    }

    // MARK: - Equatable

    @Test("Same cases are equal")
    func equalCases() {
        #expect(CaptureError.permissionDenied == .permissionDenied)
        #expect(CaptureError.displayNotFound(id: 1) == .displayNotFound(id: 1))
        #expect(CaptureError.windowNotFound(id: 42) == .windowNotFound(id: 42))
        #expect(
            CaptureError.applicationNotFound(bundleID: "com.example.app")
                == .applicationNotFound(bundleID: "com.example.app")
        )
        #expect(CaptureError.ocrFailed == .ocrFailed)
        #expect(
            CaptureError.streamFailed(description: "x")
                == .streamFailed(description: "x")
        )
    }

    @Test("Different cases are not equal")
    func differentCases() {
        #expect(CaptureError.permissionDenied != .displayNotFound(id: 1))
        #expect(CaptureError.ocrFailed != .windowNotFound(id: 1))
    }

    @Test("Same case with different associated values are not equal")
    func differentAssociatedValues() {
        #expect(CaptureError.displayNotFound(id: 1) != .displayNotFound(id: 2))
        #expect(CaptureError.windowNotFound(id: 1) != .windowNotFound(id: 2))
        #expect(
            CaptureError.applicationNotFound(bundleID: "com.a")
                != .applicationNotFound(bundleID: "com.b")
        )
        #expect(
            CaptureError.streamFailed(description: "A")
                != .streamFailed(description: "B")
        )
    }

    // MARK: - LocalizedError / errorDescription

    @Test("errorDescription — permissionDenied")
    func descriptionPermissionDenied() {
        #expect(
            CaptureError.permissionDenied.errorDescription
                == "Screen capture permission denied"
        )
    }

    @Test("errorDescription — displayNotFound")
    func descriptionDisplayNotFound() {
        #expect(CaptureError.displayNotFound(id: 2).errorDescription == "Display 2 not found")
    }

    @Test("errorDescription — windowNotFound")
    func descriptionWindowNotFound() {
        #expect(CaptureError.windowNotFound(id: 999).errorDescription == "Window 999 not found")
    }

    @Test("errorDescription — applicationNotFound")
    func descriptionApplicationNotFound() {
        #expect(
            CaptureError.applicationNotFound(bundleID: "com.example.app").errorDescription
                == "Application com.example.app not found or has no windows"
        )
    }

    @Test("errorDescription — ocrFailed")
    func descriptionOcrFailed() {
        #expect(CaptureError.ocrFailed.errorDescription == "OCR processing failed")
    }

    @Test("errorDescription — streamFailed includes description")
    func descriptionStreamFailed() {
        let error = CaptureError.streamFailed(description: "Connection interrupted")
        #expect(
            error.errorDescription
                == "Screen capture stream failed: Connection interrupted"
        )
    }
}
