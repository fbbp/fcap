import CoreGraphics

public struct DisplayInfo: Sendable, Equatable {
    public let id: CGDirectDisplayID
    public let width: Int
    public let height: Int
    public let scale: Double
    public let isMain: Bool

    public init(
        id: CGDirectDisplayID,
        width: Int,
        height: Int,
        scale: Double,
        isMain: Bool
    ) {
        self.id = id
        self.width = width
        self.height = height
        self.scale = scale
        self.isMain = isMain
    }
}

public struct WindowInfo: Sendable, Equatable {
    public let id: CGWindowID
    public let title: String?
    public let bundleID: String?
    public let displayID: CGDirectDisplayID
    public let isOnScreen: Bool

    public init(
        id: CGWindowID,
        title: String?,
        bundleID: String?,
        displayID: CGDirectDisplayID,
        isOnScreen: Bool
    ) {
        self.id = id
        self.title = title
        self.bundleID = bundleID
        self.displayID = displayID
        self.isOnScreen = isOnScreen
    }
}
