import Testing

@testable import FastCapCore

@Suite("CaptureError")
struct CaptureErrorTests {

    // MARK: - Init / case construction

    @Test("All cases can be constructed")
    func allCases() {
        _ = CaptureError.permissionDenied
        _ = CaptureError.displayNotFound
        _ = CaptureError.windowNotFound
        _ = CaptureError.applicationNotFound
        _ = CaptureError.ocrFailed
        _ = CaptureError.streamFailed(description: "test")
    }

    // MARK: - Equatable

    @Test("Same cases are equal")
    func equalCases() {
        #expect(CaptureError.permissionDenied == .permissionDenied)
        #expect(CaptureError.displayNotFound == .displayNotFound)
        #expect(CaptureError.windowNotFound == .windowNotFound)
        #expect(CaptureError.applicationNotFound == .applicationNotFound)
        #expect(CaptureError.ocrFailed == .ocrFailed)
        #expect(
            CaptureError.streamFailed(description: "x")
                == .streamFailed(description: "x")
        )
    }

    @Test("Different cases are not equal")
    func differentCases() {
        #expect(CaptureError.permissionDenied != .displayNotFound)
        #expect(CaptureError.ocrFailed != .windowNotFound)
    }

    @Test("streamFailed with different descriptions are not equal")
    func streamFailedDescriptions() {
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
        #expect(CaptureError.displayNotFound.errorDescription == "Display not found")
    }

    @Test("errorDescription — windowNotFound")
    func descriptionWindowNotFound() {
        #expect(CaptureError.windowNotFound.errorDescription == "Window not found")
    }

    @Test("errorDescription — applicationNotFound")
    func descriptionApplicationNotFound() {
        #expect(
            CaptureError.applicationNotFound.errorDescription
                == "Application not found or has no windows"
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
