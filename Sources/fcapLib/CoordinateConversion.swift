import CoreGraphics

struct PixelRect: Equatable {
    let x: Int
    let y: Int
    let w: Int
    let h: Int
}

struct PixelPoint: Equatable {
    let x: Int
    let y: Int
}

enum CoordinateConversion {
    static func toPixelPoint(_ point: CGPoint, width: Int, height: Int) -> PixelPoint {
        PixelPoint(
            x: max(0, Int((point.x * Double(width)).rounded(.down))),
            y: max(0, Int((point.y * Double(height)).rounded(.down)))
        )
    }

    static func toPixelRect(_ rect: CGRect, width: Int, height: Int) -> PixelRect {
        PixelRect(
            x: max(0, Int((rect.origin.x * Double(width)).rounded(.down))),
            y: max(0, Int((rect.origin.y * Double(height)).rounded(.down))),
            w: max(0, Int((rect.size.width * Double(width)).rounded(.down))),
            h: max(0, Int((rect.size.height * Double(height)).rounded(.down)))
        )
    }
}
