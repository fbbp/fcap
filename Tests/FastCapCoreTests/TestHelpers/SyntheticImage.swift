import CoreGraphics
import CoreText

/// Create a synthetic CGImage with black text on a white background for OCR testing.
///
/// - Parameters:
///   - text: Text to render. Empty string produces a blank white image.
///   - fontSize: Font size in points (default 48, reliable for Vision at 800x600).
///   - size: Image dimensions (default 800x600).
///   - textOrigin: Position to draw text. Defaults to vertically centered.
/// - Returns: A CGImage suitable for `OCREngine.recognizeText(in:)`.
func createTestImage(
    text: String,
    fontSize: CGFloat = 48,
    size: CGSize = CGSize(width: 800, height: 600),
    textOrigin: CGPoint? = nil
) -> CGImage {
    let width = Int(size.width)
    let height = Int(size.height)
    let colorSpace = CGColorSpaceCreateDeviceRGB()

    let context = CGContext(
        data: nil,
        width: width,
        height: height,
        bitsPerComponent: 8,
        bytesPerRow: width * 4,
        space: colorSpace,
        bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue
    )!

    // White background
    context.setFillColor(CGColor(red: 1, green: 1, blue: 1, alpha: 1))
    context.fill(CGRect(x: 0, y: 0, width: width, height: height))

    guard !text.isEmpty else {
        return context.makeImage()!
    }

    // Black text
    let font = CTFontCreateWithName("Helvetica" as CFString, fontSize, nil)
    let attributes: [String: Any] = [
        kCTFontAttributeName as String: font,
        kCTForegroundColorFromContextAttributeName as String: true,
    ]

    let lines = text.components(separatedBy: "\n")
    let lineHeight = fontSize * 1.2

    // Set text fill color to black
    context.setFillColor(CGColor(red: 0, green: 0, blue: 0, alpha: 1))

    for (index, line) in lines.enumerated() {
        let attributedString = CFAttributedStringCreate(
            nil,
            line as CFString,
            attributes as CFDictionary
        )!
        let ctLine = CTLineCreateWithAttributedString(attributedString)

        // CoreGraphics uses bottom-left origin
        let origin: CGPoint
        if let textOrigin {
            // textOrigin is in top-left coordinate space; convert to CG bottom-left
            let cgY = CGFloat(height) - textOrigin.y - fontSize - CGFloat(index) * lineHeight
            origin = CGPoint(x: textOrigin.x, y: cgY)
        } else {
            // Default: horizontally left-padded, vertically centered
            let totalTextHeight = CGFloat(lines.count) * lineHeight
            let startY = (CGFloat(height) + totalTextHeight) / 2 - fontSize
            let cgY = startY - CGFloat(index) * lineHeight
            origin = CGPoint(x: 20, y: cgY)
        }

        context.textPosition = origin
        CTLineDraw(ctLine, context)
    }

    return context.makeImage()!
}
