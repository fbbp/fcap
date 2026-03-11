import CoreGraphics
import Testing

@testable import OCRKit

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
        let image = createTestImage(
            text: "Top",
            textOrigin: CGPoint(x: 20, y: 20)
        )
        let results = try await OCREngine.recognizeText(in: image)

        #expect(!results.isEmpty)
        let topElement = results.min(by: { $0.rect.origin.y < $1.rect.origin.y })!
        #expect(topElement.rect.origin.y < 0.3)
    }

    @Test("bounding box within expected tolerance")
    func boundingBox() async throws {
        let image = createTestImage(
            text: "Test",
            fontSize: 48,
            size: CGSize(width: 800, height: 600),
            textOrigin: CGPoint(x: 100, y: 100)
        )
        let results = try await OCREngine.recognizeText(in: image)

        #expect(!results.isEmpty)
        let rect = results.min(by: { $0.rect.origin.y < $1.rect.origin.y })!.rect

        #expect(rect.origin.x >= 0.0 && rect.origin.x <= 0.275)
        #expect(rect.origin.y >= 0.0 && rect.origin.y <= 0.317)
        #expect(rect.width > 0 && rect.width <= 1.0)
        #expect(rect.height > 0 && rect.height <= 1.0)
    }
}
