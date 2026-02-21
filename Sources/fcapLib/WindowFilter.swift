import FastCapCore

enum WindowFilter {
    static func applyDefault(_ windows: [WindowInfo]) -> [WindowInfo] {
        windows.filter { $0.isOnScreen && !($0.title?.isEmpty ?? true) }
    }
}
