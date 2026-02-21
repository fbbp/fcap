import CoreGraphics
import Testing

@testable import fcapLib

@Suite("CoordinateConversion")
struct CoordinateConversionTests {
    @Test("toPixelRect converts normalized rect to integer pixel rect")
    func toPixelRect() {
        let normalized = CGRect(x: 0.1, y: 0.2, width: 0.3, height: 0.4)
        let result = CoordinateConversion.toPixelRect(normalized, width: 1920, height: 1080)
        #expect(result.x == 192)
        #expect(result.y == 216)
        #expect(result.w == 576)
        #expect(result.h == 432)
    }

    @Test("toPixelRect clamps negative values to 0")
    func toPixelRectClampsNegative() {
        let normalized = CGRect(x: -0.1, y: -0.2, width: 0.3, height: 0.4)
        let result = CoordinateConversion.toPixelRect(normalized, width: 1920, height: 1080)
        #expect(result.x == 0)
        #expect(result.y == 0)
    }

    @Test("toPixelPoint converts normalized point to integer pixel point")
    func toPixelPoint() {
        let normalized = CGPoint(x: 0.5, y: 0.25)
        let result = CoordinateConversion.toPixelPoint(normalized, width: 1920, height: 1080)
        #expect(result.x == 960)
        #expect(result.y == 270)
    }

    @Test("toPixelPoint clamps negative values to 0")
    func toPixelPointClampsNegative() {
        let normalized = CGPoint(x: -0.1, y: -0.1)
        let result = CoordinateConversion.toPixelPoint(normalized, width: 1920, height: 1080)
        #expect(result.x == 0)
        #expect(result.y == 0)
    }

    @Test("toPixelPoint clamps values exceeding 1.0 to dimension")
    func toPixelPointClampsUpperBound() {
        let normalized = CGPoint(x: 1.001, y: 1.005)
        let result = CoordinateConversion.toPixelPoint(normalized, width: 1920, height: 1080)
        #expect(result.x == 1920)
        #expect(result.y == 1080)
    }

    @Test("toPixelRect clamps values exceeding 1.0 to dimension")
    func toPixelRectClampsUpperBound() {
        let normalized = CGRect(x: 1.001, y: 1.001, width: 1.001, height: 1.001)
        let result = CoordinateConversion.toPixelRect(normalized, width: 1920, height: 1080)
        #expect(result.x == 1920)
        #expect(result.y == 1080)
        #expect(result.w == 1920)
        #expect(result.h == 1080)
    }
}
