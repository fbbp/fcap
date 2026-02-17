# fcap Architecture Supplement

※ 要件定義書と併読のこと。本文書はアーキテクチャ骨格のみ扱う。
※ fcap は GateKeeper パイプラインの入力ソース（リソース生成機）。GateKeeper の仕様は別途参照。

## Package 構成

library (FastCapCore) と executable (fcap) を分離する。
fcap CLI は FastCapCore の薄いラッパー。将来 GateKeeper adapter から `import FastCapCore` で再利用する前提。

```swift
// Package.swift
let package = Package(
    name: "fast-cap",
    platforms: [.macOS(.v15)],
    products: [
        .library(name: "FastCapCore", targets: ["FastCapCore"]),
        .executable(name: "fcap", targets: ["fcap"]),
    ],
    dependencies: [
        .package(url: "https://github.com/apple/swift-argument-parser", from: "1.3.0"),
    ],
    targets: [
        .target(name: "FastCapCore"),
        .target(name: "fcapLib", dependencies: [
            "FastCapCore",
            .product(name: "ArgumentParser", package: "swift-argument-parser"),
        ]),
        .executableTarget(name: "fcap", dependencies: ["fcapLib"]),
        .testTarget(name: "FastCapCoreTests", dependencies: ["FastCapCore"]),
        .testTarget(name: "fcapLibTests", dependencies: ["fcapLib"]),
    ]
)
```

## ディレクトリ構成

```
fcap/
├── Package.swift
├── Sources/
│   ├── FastCapCore/
│   │   ├── ScreenCapturer.swift
│   │   ├── OCREngine.swift
│   │   ├── CaptureConfig.swift
│   │   ├── Frame.swift
│   │   ├── ScreenPermission.swift
│   │   └── Errors.swift
│   ├── fcapLib/
│   │   ├── FcapCommand.swift
│   │   └── NDJSONWriter.swift
│   └── fcap/
│       └── Main.swift
├── Tests/
│   ├── FastCapCoreTests/
│   └── fcapLibTests/
├── docs/
└── scripts/
```

fcap/ には Main.swift のみ。FcapCommand は fcapLib に定義（`@main` 属性なし。`@main` は executable target にしか置けないため）。エントリポイントは以下:

```swift
// Sources/fcap/Main.swift
import fcapLib

FcapCommand.main()
```

## FastCapCore 設計原則

1. **No I/O**: stdout/stderr/ファイルに直接書かない。出力はCLI層の責任。
2. **Sendable-first**: 全 public 型は Sendable 準拠。
3. **Actor-based**: ScreenCapturer は actor。
4. **Throws, not exits**: エラーは throw。exit() しない。
5. **Config as Value Type**: 設定は CaptureConfig struct。CLI フラグに依存しない。
6. **Input Abstraction**: Phase 1 は ScreenCaptureKit 固定。将来の入力ソース差し替え（stdin, ファイル等）を阻害しない設計とする。

## フレームタイミング

fcap の想定キャプチャ間隔 (1-5秒) は OCR パイプライン用途であり、全ディスプレイのリフレッシュレートより十分低い。このため DisplayLink による明示的な vsync 管理は不要で、ScreenCaptureKit の `minimumFrameInterval` に委譲する。

**前提**: ScreenCaptureKit の `minimumFrameInterval` 実装が、ProMotion 可変レートおよび複数ディスプレイの異なるリフレッシュレート環境で期待通り動作すること。

**Phase 1 検証項目**: 早期に 3 画面環境（ProMotion 含む）で実動作検証を行い、`minimumFrameInterval` が低 FPS 設定で安定動作することを確認する。

## FastCapCore Public API

```swift
public struct CaptureConfig: Sendable {
    public let source: CaptureSource
    public let frameInterval: TimeInterval
    public let excludeBundleIDs: Set<String>
    public let autoExcludeTerminal: Bool

    public init(
        source: CaptureSource = .primaryDisplay,
        frameInterval: TimeInterval = 1.0,
        excludeBundleIDs: Set<String> = [],
        autoExcludeTerminal: Bool = true
    ) {
        self.source = source
        self.frameInterval = frameInterval
        self.excludeBundleIDs = excludeBundleIDs
        self.autoExcludeTerminal = autoExcludeTerminal
    }
}

public enum CaptureSource: Sendable {
    case primaryDisplay
    case display(id: CGDirectDisplayID)
    case window(id: CGWindowID)
    case application(bundleID: String)
    // Note: .application uses SCContentFilter(display:includingApplications:exceptingWindows:)
    // which requires a display parameter. ScreenCapturer resolves this internally by
    // finding the display containing the app's frontmost window via SCShareableContent.
    // All windows of the app on that display are captured (not just frontmost).
}

public struct Frame: Sendable {
    public let timestamp: Date
    public let sequenceNumber: Int
    public let metadata: FrameMetadata
    public let textContent: [TextElement]
}

/// All fields are pixel-level / normalized values. Optional fields are nil when not applicable
/// (e.g. windowID is nil in display capture mode). CLI layer omits nil keys from JSON output.
/// All coordinates use top-left origin (x=0 left, y=0 top).
/// Vision Framework returns bottom-left origin; ScreenCapturer converts internally
/// using observation.boundingBox.toImageCoordinates(imageSize, origin: .upperLeft) (macOS 15+).
public struct FrameMetadata: Sendable {
    public let width: Int               // Pixel dimensions of captured buffer
    public let height: Int              // Pixel dimensions of captured buffer
    public let scale: Double            // Display scale factor (logical = px / scale)
    public let windowID: CGWindowID?    // Captured window ID (nil in display mode)
    public let windowTitle: String?     // Window title (nil in display mode)
    public let bundleID: String?        // Application bundle ID (nil in display mode)
    public let cursorPosition: CGPoint? // Normalized (0.0-1.0), top-left origin
}

public struct TextElement: Sendable {
    public let text: String
    public let rect: CGRect          // Normalized (0.0 - 1.0), top-left origin
    public let confidence: Float
}

public actor ScreenCapturer {
    /// SCShareableContent の取得が async のため async throws。
    public init(config: CaptureConfig) async throws

    /// バッファリングポリシー: .bufferingNewest(1)
    /// OCR 処理が frameInterval を超えた場合、最新フレームのみ保持し古いフレームを破棄。
    /// メモリ膨張を防止しつつ、常に最新の画面状態を返す。
    public func frames() -> AsyncStream<Frame>

    /// stop は best-effort。SCStream.stopCapture() の失敗はログ出力のみ。
    public func stop()

    // Internal — extracted for testability (see Section 7.1 Test Strategy)
    // Testable with synthetic CGImage on headless CI (no display/TCC needed)
    internal func recognizeText(in image: CGImage) async throws -> [TextElement]
}

/// Discovery: enumerate available capture targets
public enum ScreenDiscovery {
    public static func displays() async throws -> [DisplayInfo]
    public static func windows() async throws -> [WindowInfo]
}

public struct DisplayInfo: Sendable {
    public let id: CGDirectDisplayID
    public let width: Int
    public let height: Int
    public let scale: Double
    public let isMain: Bool
}

public struct WindowInfo: Sendable {
    public let id: CGWindowID
    public let title: String
    public let bundleID: String
    public let displayID: CGDirectDisplayID
    public let isOnScreen: Bool
}

public enum CaptureError: Error, Sendable {
    case permissionDenied
    case displayNotFound
    case windowNotFound
    case applicationNotFound
    case ocrFailed
    /// underlying の description を String で保持。
    /// Error 型は Sendable 準拠が保証されないため、actor 境界を越える安全性を優先。
    case streamFailed(description: String)
}

public enum ScreenPermission {
    /// CGPreflightScreenCaptureAccess() のラッパー。
    /// true: Screen Recording 権限あり。false: 未許可または未確認。
    /// macOS の CGPreflight API は denied と notDetermined を区別しないため Bool で返す。
    /// CLI は false 時に CaptureError.permissionDenied を JSON 出力して exit(1)。
    public static func isAuthorized() -> Bool
}
```

## CLI 層の責任境界

fcap CLI は以下**だけ**を担う：

```swift
enum ListTarget: String, ExpressibleByArgument {
    case displays
    case windows
}

public struct FcapCommand: AsyncParsableCommand {
    // Capture target
    @Option var display: UInt32?
    @Option var window: UInt32?
    @Option var app: String?

    // Discovery (highest priority)
    @Option(name: [.short, .long]) var list: ListTarget?

    // Capture control
    @Option(name: [.customShort("n"), .long]) var count: Int?  // nil = continuous
    @Option(name: [.customShort("e"), .long]) var every: Int = 1  // seconds between frames

    public func validate() throws {
        guard every >= 1 else {
            throw ValidationError("--every must be at least 1 second")
        }
    }

    public func run() async throws {
        // Setup: line-buffered stdout for pipe consumers, ignore SIGPIPE
        setlinebuf(stdout)
        signal(SIGPIPE, SIG_IGN)

        // SIGINT/SIGTERM: graceful stop via task cancellation
        let task = Task { try await captureLoop() }
        for sig in [SIGINT, SIGTERM] {
            signal(sig) { _ in task.cancel() }
        }

        try await task.value
    }

    private func captureLoop() async throws {
        // Priority 0: Permission check (before any ScreenCaptureKit operation)
        guard ScreenPermission.isAuthorized() else {
            writeLine(NDJSONWriter.serializeError(.permissionDenied))
            throw ExitCode(1)
        }

        // Priority 1: Discovery
        if let list {
            do {
                switch list {
                case .displays:
                    let displays = try await ScreenDiscovery.displays()
                    writeLine(NDJSONWriter.serialize(displays))
                case .windows:
                    let windows = try await ScreenDiscovery.windows()
                    writeLine(NDJSONWriter.serialize(windows))
                }
            } catch let error as CaptureError {
                writeLine(NDJSONWriter.serializeError(error))
                throw ExitCode(1)
            } catch {
                writeLine(NDJSONWriter.serializeInternalError(error))
                throw ExitCode(1)
            }
            return
        }

        // Priority 2: Capture
        let source: CaptureSource = if let app { .application(bundleID: app) }
            else if let window { .window(id: CGWindowID(window)) }
            else if let display { .display(id: CGDirectDisplayID(display)) }
            else { .primaryDisplay }

        let config = CaptureConfig(source: source, frameInterval: TimeInterval(every))

        do {
            let capturer = try await ScreenCapturer(config: config)

            if let count {
                for await frame in capturer.frames().prefix(count) {
                    guard writeLine(NDJSONWriter.serialize(frame)) else { break }
                }
            } else {
                for await frame in capturer.frames() {
                    guard writeLine(NDJSONWriter.serialize(frame)) else { break }
                }
            }
        } catch let error as CaptureError {
            writeLine(NDJSONWriter.serializeError(error))
            throw ExitCode(1)
        } catch is CancellationError {
            // SIGINT/SIGTERM → graceful exit
            return
        } catch {
            writeLine(NDJSONWriter.serializeInternalError(error))
            throw ExitCode(1)
        }
    }

    /// Write a line to stdout. Returns false on EPIPE (broken pipe → clean exit).
    @discardableResult
    private func writeLine(_ line: String) -> Bool {
        print(line)
        return !ferror(stdout)
    }
}
```

- `validate()`: `--every >= 1` のバリデーション（ArgumentParser が exit code 2 で処理）
- `setlinebuf(stdout)`: パイプ接続時のフルバッファリングを行バッファリングに変更（リアルタイム配信保証）
- `signal(SIGPIPE, SIG_IGN)`: 下流パイプ切断時のクラッシュを防止
- SIGINT/SIGTERM ハンドラ: Task.cancel() によるキャプチャループの graceful stop
- `writeLine()`: `ferror(stdout)` で EPIPE 検出 → broken pipe 時に即座に exit 0
- `ScreenPermission.isAuthorized()`: TCC 権限の事前チェック（全 ScreenCaptureKit 操作の前に実行）
- ArgumentParser → CaptureConfig への変換
- CaptureSource の解決（--app, --window, --display, default）
- フラグ優先順位の解決（Discovery > Capture）
- フレーム数制限（`-n`）の適用
- Discovery (`-l`) の処理
- NDJSONWriter による全出力のシリアライズ（Frame, Discovery 結果）
- エラー → JSON エラー出力 + exit code

### NDJSONWriter

`Sources/fcapLib/NDJSONWriter.swift` — CLI 層に属するシリアライザ。FastCapCore の型を NDJSON 文字列に変換する唯一の場所。

```swift
/// FastCapCore は出力形式を一切知らない。
/// NDJSON スキーマの全判断（フィールド名略称、optional 省略）はここに集約。
/// 安定したフィールド順序のため JSONEncoder ではなく手書きシリアライズを採用。
/// Note: 座標変換 (Vision bottom-left → top-left) は FastCapCore 側で実施済み。
/// NDJSONWriter は変換済み座標をそのまま出力する。
enum NDJSONWriter {
    static func serialize(_ frame: Frame) -> String
    static func serialize(_ displays: [DisplayInfo]) -> String
    static func serialize(_ windows: [WindowInfo]) -> String
    static func serializeError(_ error: CaptureError) -> String
    static func serializeInternalError(_ error: Error) -> String
}
```

責務:
- `Frame.timestamp: Date` → `"t": UnixDouble` 変換
- `FrameMetadata.width/height` → `"w"/"h"` 略称マッピング
- `FrameMetadata.cursorPosition: CGPoint?` → `"cursor": [x, y]` 配列変換
- optional フィールド（`windowID`, `windowTitle`, `bundleID`）の nil 時 key 省略
- Discovery キーマッピング: `DisplayInfo.isMain` → `"main"`, `WindowInfo.isOnScreen` → `"onScreen"`（Swift は `is` prefix が慣例、JSON は compact key を採用）
- Discovery 結果の JSON シリアライズ
- `CaptureError` → JSON エラー行 (`{"type":"error","code":"...","message":"..."}`) のシリアライズ
- 任意 `Error` → `internal_error` JSON エラー行のシリアライズ

**FastCapCore の Frame 型はシリアライズメソッドを持たない。** これにより:
- GateKeeper adapter は `Frame → ChangeEvent` 独自変換を定義できる
- テストは Frame を直接 assert できる（JSON パース不要）
- 将来の別フォーマット出力（CSV, protobuf 等）は新たなシリアライザを追加するだけ

## テスト構成

NDJSONWriter は `fcap` executable target に属するため、`FastCapCoreTests` から直接 import できない。

対応方針: NDJSONWriter を fcapLib library target に配置し、`@testable import fcapLib` でテストする。
executable target の `@testable import` は SPM の制約上不安定なため、中間 library target で回避。

```swift
// Package.swift に追加
.testTarget(name: "fcapLibTests", dependencies: ["fcapLib"]),
```

テスト対象の配置:

| Target | テスト対象 |
|--------|----------|
| `FastCapCoreTests` | Frame, CaptureConfig, TextElement, CaptureError, OCR pipeline (`recognizeText`) |
| `fcapLibTests` | NDJSONWriter (全出力パターン), エラー JSON 出力 |

## GateKeeper 統合パス

Phase 1 では fcap は standalone CLI。将来の GateKeeper 統合では FastCapCore を adapter として利用：

```swift
// GateKeeper adapter (将来実装)
struct FCaptureAdapter: GateKeeperSource {
    var sourceType: String { "fcap" }

    func changes() -> AsyncStream<ChangeEvent> {
        // FastCapCore.ScreenCapturer.frames() を ChangeEvent に変換
        // perceptual hash は Swift adapter 層で計算（パフォーマンスクリティカル）
        // OCR テキストを ChangePayload.text に格納
        // GateKeeper JSCore にはテキストデータのみ渡す
    }
}
```

FastCapCore の Frame → GateKeeper の ChangeEvent 変換は adapter 層の責任。FastCapCore 自体は GateKeeper に依存しない。

## TCC エラーハンドリングの層分離

- **FastCapCore**: `throw CaptureError.permissionDenied`
- **fcap CLI**: catch して `{"type":"error","code":"permission_denied","fix":"System Settings → ..."}` を stdout に出力し `exit(1)`
