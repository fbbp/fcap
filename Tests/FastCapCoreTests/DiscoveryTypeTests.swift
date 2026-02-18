import CoreGraphics
import Testing

@testable import FastCapCore

@Suite("DisplayInfo and WindowInfo")
struct DiscoveryTypeTests {

    // MARK: - DisplayInfo

    @Test("DisplayInfo init and properties")
    func displayInfoInit() {
        let info = DisplayInfo(id: 1, width: 3840, height: 2160, scale: 2.0, isMain: true)

        #expect(info.id == 1)
        #expect(info.width == 3840)
        #expect(info.height == 2160)
        #expect(info.scale == 2.0)
        #expect(info.isMain == true)
    }

    @Test("DisplayInfo isMain false")
    func displayInfoNotMain() {
        let info = DisplayInfo(id: 2, width: 1920, height: 1080, scale: 1.0, isMain: false)
        #expect(info.isMain == false)
    }

    @Test("DisplayInfo Equatable")
    func displayInfoEquatable() {
        let a = DisplayInfo(id: 1, width: 3840, height: 2160, scale: 2.0, isMain: true)
        let b = DisplayInfo(id: 1, width: 3840, height: 2160, scale: 2.0, isMain: true)
        let c = DisplayInfo(id: 2, width: 1920, height: 1080, scale: 1.0, isMain: false)
        #expect(a == b)
        #expect(a != c)
    }

    // MARK: - WindowInfo

    @Test("WindowInfo init with all fields")
    func windowInfoAllFields() {
        let info = WindowInfo(
            id: 12345,
            title: "Terminal — zsh",
            bundleID: "com.apple.Terminal",
            displayID: 1,
            isOnScreen: true
        )

        #expect(info.id == 12345)
        #expect(info.title == "Terminal — zsh")
        #expect(info.bundleID == "com.apple.Terminal")
        #expect(info.displayID == 1)
        #expect(info.isOnScreen == true)
    }

    @Test("WindowInfo with nil title and bundleID")
    func windowInfoNilOptionals() {
        let info = WindowInfo(
            id: 999,
            title: nil,
            bundleID: nil,
            displayID: 1,
            isOnScreen: false
        )

        #expect(info.title == nil)
        #expect(info.bundleID == nil)
        #expect(info.isOnScreen == false)
    }

    @Test("WindowInfo Equatable")
    func windowInfoEquatable() {
        let a = WindowInfo(id: 1, title: "A", bundleID: "com.a", displayID: 1, isOnScreen: true)
        let b = WindowInfo(id: 1, title: "A", bundleID: "com.a", displayID: 1, isOnScreen: true)
        let c = WindowInfo(id: 2, title: "B", bundleID: "com.b", displayID: 1, isOnScreen: false)
        #expect(a == b)
        #expect(a != c)
    }

    @Test("WindowInfo Equatable — nil vs non-nil")
    func windowInfoNilComparison() {
        let a = WindowInfo(id: 1, title: nil, bundleID: nil, displayID: 1, isOnScreen: true)
        let b = WindowInfo(id: 1, title: "X", bundleID: nil, displayID: 1, isOnScreen: true)
        #expect(a != b)
    }
}
