import CoreGraphics
import Testing

@testable import FastCapCore

@Suite("OCREngine")
struct OCREngineTests {

    @Test("recognizes text in synthetic image")
    func basicRecognition() async throws {
        let image = createTestImage(text: "Hello World")
        let results = try await OCREngine.recognizeText(in: image)

        let allText = results.map(\.text).joined(separator: " ")
        #expect(allText.contains("Hello"))
    }

    @Test("returns empty array for blank image")
    func emptyImage() async throws {
        let image = createTestImage(text: "")
        let results = try await OCREngine.recognizeText(in: image)

        #expect(results.isEmpty)
    }

    @Test("confidence exceeds threshold for clear text")
    func confidence() async throws {
        let image = createTestImage(text: "Hello World")
        let results = try await OCREngine.recognizeText(in: image)

        #expect(!results.isEmpty)
        for element in results {
            #expect(element.confidence > 0.5)
        }
    }

    @Test("recognizes multiple lines")
    func multipleLines() async throws {
        let image = createTestImage(text: "Line1\nLine2")
        let results = try await OCREngine.recognizeText(in: image)

        #expect(results.count >= 2)
    }

    @Test("coordinates use top-left origin (y=0 is top)")
    func topLeftOrigin() async throws {
        // Draw text near the top of the image
        let image = createTestImage(
            text: "Top",
            textOrigin: CGPoint(x: 20, y: 20)
        )
        let results = try await OCREngine.recognizeText(in: image)

        #expect(!results.isEmpty)
        // In top-left origin, text near the top should have small y values.
        // Use min(by:) since Vision does not guarantee observation ordering.
        let topElement = results.min(by: { $0.rect.origin.y < $1.rect.origin.y })!
        #expect(topElement.rect.origin.y < 0.3)
    }

    @Test("bounding box within expected tolerance")
    func boundingBox() async throws {
        // Place text at a known position: top-left area
        let image = createTestImage(
            text: "Test",
            fontSize: 48,
            size: CGSize(width: 800, height: 600),
            textOrigin: CGPoint(x: 100, y: 100)
        )
        let results = try await OCREngine.recognizeText(in: image)

        #expect(!results.isEmpty)
        // Single word image; use min(by:) to avoid relying on Vision ordering.
        let rect = results.min(by: { $0.rect.origin.y < $1.rect.origin.y })!.rect

        // Expected normalized position: x ≈ 100/800 = 0.125, y ≈ 100/600 = 0.167
        // Tolerance ±0.15 for font rendering differences
        #expect(rect.origin.x >= 0.0 && rect.origin.x <= 0.275)
        #expect(rect.origin.y >= 0.0 && rect.origin.y <= 0.317)
        #expect(rect.width > 0 && rect.width <= 1.0)
        #expect(rect.height > 0 && rect.height <= 1.0)
    }
}
