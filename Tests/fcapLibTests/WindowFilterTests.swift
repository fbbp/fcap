import Testing

@testable import FastCapCore
@testable import fcapLib

@Suite("WindowFilter")
struct WindowFilterTests {

    @Test("applyDefault keeps onScreen windows with non-empty title")
    func keepsValidWindows() {
        let windows = [
            WindowInfo(id: 1, title: "Terminal", bundleID: "com.apple.Terminal", displayID: 1, isOnScreen: true),
            WindowInfo(id: 2, title: "Finder", bundleID: "com.apple.finder", displayID: 1, isOnScreen: true),
        ]
        let result = WindowFilter.applyDefault(windows)
        #expect(result.count == 2)
        #expect(result[0].id == 1)
        #expect(result[1].id == 2)
    }

    @Test("applyDefault excludes nil title, empty title, offscreen")
    func excludesInvalid() {
        let windows = [
            WindowInfo(id: 1, title: nil, bundleID: "com.a", displayID: 1, isOnScreen: true),
            WindowInfo(id: 2, title: "", bundleID: "com.b", displayID: 1, isOnScreen: true),
            WindowInfo(id: 3, title: "Offscreen", bundleID: "com.c", displayID: 1, isOnScreen: false),
            WindowInfo(id: 4, title: "Valid", bundleID: "com.d", displayID: 1, isOnScreen: true),
        ]
        let result = WindowFilter.applyDefault(windows)
        #expect(result.count == 1)
        #expect(result[0].id == 4)
    }

    @Test("applyDefault returns empty when all excluded")
    func returnsEmpty() {
        let windows = [
            WindowInfo(id: 1, title: nil, bundleID: "com.a", displayID: 1, isOnScreen: true),
            WindowInfo(id: 2, title: "", bundleID: "com.b", displayID: 1, isOnScreen: false),
        ]
        let result = WindowFilter.applyDefault(windows)
        #expect(result.isEmpty)
    }
}
