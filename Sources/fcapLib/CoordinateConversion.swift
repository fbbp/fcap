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
            x: max(0, min(width, Int((point.x * Double(width)).rounded(.toNearestOrAwayFromZero)))),
            y: max(0, min(height, Int((point.y * Double(height)).rounded(.toNearestOrAwayFromZero))))
        )
    }

    static func toPixelRect(_ rect: CGRect, width: Int, height: Int) -> PixelRect {
        PixelRect(
            x: max(0, min(width, Int((rect.origin.x * Double(width)).rounded(.toNearestOrAwayFromZero)))),
            y: max(0, min(height, Int((rect.origin.y * Double(height)).rounded(.toNearestOrAwayFromZero)))),
            w: max(0, min(width, Int((rect.size.width * Double(width)).rounded(.toNearestOrAwayFromZero)))),
            h: max(0, min(height, Int((rect.size.height * Double(height)).rounded(.toNearestOrAwayFromZero))))
        )
    }
}
