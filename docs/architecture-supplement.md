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
public struct CaptureConfig: Sendable, Equatable {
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
        precondition(frameInterval > 0, "frameInterval must be positive")
        self.source = source
        self.frameInterval = frameInterval
        self.excludeBundleIDs = excludeBundleIDs
        self.autoExcludeTerminal = autoExcludeTerminal
    }
}

public enum CaptureSource: Sendable, Equatable {
    case primaryDisplay
    case display(id: CGDirectDisplayID)
    case window(id: CGWindowID)
    case application(bundleID: String)
    // Note: .application uses SCContentFilter(display:includingApplications:exceptingWindows:)
    // which requires a display parameter. ScreenCapturer resolves this internally by
    // finding the display containing the app's frontmost window via SCShareableContent.
    // All windows of the app on that display are captured (not just frontmost).
}

public struct Frame: Sendable, Equatable {
    public let timestamp: Date
    public let sequenceNumber: Int
    public let metadata: FrameMetadata
    public let textContent: [TextElement]
}

/// All fields are pixel-level / normalized values. Optional fields are nil when not applicable
/// (e.g. windowID is nil in display/app capture mode). CLI layer omits nil keys from JSON output.
/// All coordinates use top-left origin (x=0 left, y=0 top).
/// Vision Framework returns bottom-left origin normalized coordinates (0.0-1.0);
/// OCREngine converts to top-left origin via manual y-flip:
/// CGRect(x: box.origin.x, y: 1.0 - box.origin.y - box.height, width: box.width, height: box.height)
public struct FrameMetadata: Sendable, Equatable {
    public let width: Int               // Pixel dimensions of captured buffer
    public let height: Int              // Pixel dimensions of captured buffer
    public let scale: Double            // Display scale factor (logical = px / scale)
    public let windowID: CGWindowID?    // Captured window ID (nil in display/app mode)
    public let windowTitle: String?     // Window title (nil in display/app mode)
    public let bundleID: String?        // Application bundle ID (nil in display mode)
    public let cursorPosition: CGPoint? // Normalized (0.0-1.0), top-left origin
}

public struct TextElement: Sendable, Equatable {
    public let text: String
    public let rect: CGRect          // Normalized (0.0 - 1.0), top-left origin
    public let confidence: Float
}

/// OCR engine — extracted from ScreenCapturer for testability and concurrency safety.
/// Static methods run on the cooperative thread pool, not on any actor's serial executor.
/// Testable with synthetic CGImage on headless CI (no display/TCC needed).
public enum OCREngine {
    /// Perform OCR on a CGImage and return recognized text elements.
    /// Coordinates are normalized (0.0-1.0) and converted to top-left origin via manual y-flip:
    /// CGRect(x: box.origin.x, y: 1.0 - box.origin.y - box.height, width: box.width, height: box.height)
    public static func recognizeText(in image: CGImage) async throws -> [TextElement]
}

public actor ScreenCapturer {
    /// SCShareableContent の取得が async のため async throws。
    public init(config: CaptureConfig) async throws

    /// バッファリングポリシー: .bufferingNewest(1)
    /// OCR 処理が frameInterval を超えた場合、最新フレームのみ保持し古いフレームを破棄。
    /// メモリ膨張を防止しつつ、常に最新の画面状態を返す。
    ///
    /// エラー伝搬: AsyncThrowingStream により、ストリーム中のエラー
    /// (CaptureError.ocrFailed on 3 consecutive failures, .streamFailed on SCStream error)
    /// を consumer に throw する。consumer の `for try await` ループで自然にキャッチ可能。
    ///
    /// OCR failure counter: ScreenCapturer 内部で管理。単発 OCR 失敗はフレームスキップ
    /// (seq gap で検知可能)。3連続失敗で continuation.finish(throwing: .ocrFailed)。
    ///
    /// ライフサイクル: frames() は single-use。内部で SCStream を管理し、
    /// ストリーム終了時（consumer cancel / stream finish）に onTermination で
    /// SCStream.stopCapture() を自動呼び出しする。consumer が明示的に stop() を呼ぶ必要はない。
    /// 2回目の呼び出しは既に finish 済みの空ストリームを返す。
    ///
    /// onTermination と actor: onTermination は @Sendable 同期クロージャのため
    /// actor method を await できない。実装では Task { [weak self] in try? await self?.stream?.stopCapture() }
    /// による fire-and-forget を採用する。プロセス終了直前のため完了保証は不要。
    public func frames() -> AsyncThrowingStream<Frame, Error>
}

/// Discovery: enumerate available capture targets
public enum ScreenDiscovery {
    public static func displays() async throws -> [DisplayInfo]
    public static func windows() async throws -> [WindowInfo]
}

public struct DisplayInfo: Sendable, Equatable {
    public let id: CGDirectDisplayID
    public let width: Int
    public let height: Int
    public let scale: Double
    public let isMain: Bool
}

public struct WindowInfo: Sendable, Equatable {
    public let id: CGWindowID
    public let title: String?       // SCWindow.title is String?; nil preserved as-is
    public let bundleID: String?    // SCWindow.owningApplication?.bundleIdentifier; nil for system windows
    public let displayID: CGDirectDisplayID
    public let isOnScreen: Bool
}

public enum CaptureError: Error, Sendable, Equatable, LocalizedError {
    case permissionDenied
    case displayNotFound(id: CGDirectDisplayID)
    case windowNotFound(id: CGWindowID)
    case applicationNotFound(bundleID: String)
    case ocrFailed
    /// underlying の description を String で保持。
    /// Error 型は Sendable 準拠が保証されないため、actor 境界を越える安全性を優先。
    case streamFailed(description: String)

    public var errorDescription: String? {
        switch self {
        case .permissionDenied: "Screen capture permission denied"
        case .displayNotFound(let id): "Display \(id) not found"
        case .windowNotFound(let id): "Window \(id) not found"
        case .applicationNotFound(let bundleID):
            "Application \(bundleID) not found or has no windows"
        case .ocrFailed: "OCR processing failed"
        case .streamFailed(let description): "Screen capture stream failed: \(description)"
        }
    }
}

public enum ScreenPermission: Sendable {
    /// CGPreflightScreenCaptureAccess() のラッパー。
    /// true: Screen Recording 権限あり。false: 未許可または未確認。
    /// macOS の CGPreflight API は denied と notDetermined を区別しないため Bool で返す。
    /// CLI は false 時に CaptureError.permissionDenied を JSON 出力して exit(1)。
    nonisolated public static func isAuthorized() -> Bool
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
        if let count {
            guard count >= 1 else {
                throw ValidationError("--count must be at least 1")
            }
        }
    }

    public func run() async throws {
        // Setup: line-buffered stdout for pipe consumers, ignore SIGPIPE
        setlinebuf(stdout)
        signal(SIGPIPE, SIG_IGN)

        // SIGINT/SIGTERM: DispatchSource + TaskGroup for graceful cancellation.
        // C signal() cannot capture Swift objects (compile error).
        // DispatchSource.makeSignalSource is async-signal-safe and integrates
        // with structured concurrency via TaskGroup.
        signal(SIGINT, SIG_IGN)
        signal(SIGTERM, SIG_IGN)

        try await withThrowingTaskGroup(of: Void.self) { group in
            group.addTask { try await self.captureLoop() }
            group.addTask { await self.awaitTerminationSignal() }
            try await group.next()  // first to finish wins
            group.cancelAll()
        }
    }

    private func awaitTerminationSignal() async {
        // Shared state: continuation + resumed flag accessible from both
        // event handlers and onCancel. OSAllocatedUnfairLock guards against
        // double-resume (simultaneous SIGINT+SIGTERM) and the race between
        // onCancel firing before/after continuation is stored.
        let src1 = DispatchSource.makeSignalSource(signal: SIGINT)
        let src2 = DispatchSource.makeSignalSource(signal: SIGTERM)

        typealias State = (continuation: CheckedContinuation<Void, Never>?, resumed: Bool)
        let state = OSAllocatedUnfairLock(initialState: State(continuation: nil, resumed: false))

        func finish() {
            let cont: CheckedContinuation<Void, Never>? = state.withLock { s in
                guard !s.resumed else { return nil }
                s.resumed = true
                let c = s.continuation
                s.continuation = nil
                return c
            }
            cont?.resume()
            src1.cancel()
            src2.cancel()
        }

        await withTaskCancellationHandler {
            await withCheckedContinuation { continuation in
                let shouldResumeImmediately = state.withLock { s -> Bool in
                    if s.resumed { return true }  // onCancel already fired
                    s.continuation = continuation
                    return false
                }
                if shouldResumeImmediately {
                    continuation.resume()
                    return
                }
                src1.setEventHandler { finish() }
                src2.setEventHandler { finish() }
                src1.resume()
                src2.resume()
            }
        } onCancel: {
            finish()  // resume continuation + cancel sources
        }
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
                for try await frame in capturer.frames().prefix(count) {
                    guard writeLine(NDJSONWriter.serialize(frame)) else { break }
                }
            } else {
                for try await frame in capturer.frames() {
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

- `validate()`: `--every >= 1`, `--count >= 1` のバリデーション（ArgumentParser が exit code 2 で処理）
- `setlinebuf(stdout)`: パイプ接続時のフルバッファリングを行バッファリングに変更（リアルタイム配信保証）
- `signal(SIGPIPE, SIG_IGN)`: 下流パイプ切断時のクラッシュを防止
- SIGINT/SIGTERM: `DispatchSource.makeSignalSource` + `TaskGroup` による graceful stop。C の `signal()` は Swift クロージャキャプチャ不可のため DispatchSource を使用
- `writeLine()`: `ferror(stdout)` で EPIPE 検出 → broken pipe 時に即座に exit 0
- `ScreenPermission.isAuthorized()`: TCC 権限の事前チェック（全 ScreenCaptureKit 操作の前に実行）
- ArgumentParser → CaptureConfig への変換
- CaptureSource の解決（--app, --window, --display, default）
- フラグ優先順位の解決（Discovery > Capture）
- フレーム数制限（`-n`）の適用
- Discovery (`-l`) の処理
- OutputFormatter（TextFormatter / NDJSONWriter）による多フォーマット出力ルーティング（デフォルトはテキスト、`--json` 指定時に JSON）
- エラー出力: デフォルトはテキスト (`@error`) + exit code、`--json` 指定時のみ JSON エラー出力 + exit code

### OutputFormatter (NDJSONWriter → 多フォーマット対応)

`Sources/fcapLib/` — CLI 層に属する出力フォーマッタ。FastCapCore の型をテキストまたは JSON 文字列に変換する唯一の場所。

#### OutputFormat enum

```swift
/// 出力フォーマットの選択。FcapCommand のフラグから構築。
enum OutputFormat {
    case text          // デフォルト: [x,y] 座標、confidence <1.0 のみ
    case textVerbose   // --verbose: [x,y,w,h]、confidence 常時、scale
    case textOnly      // --text-only: 座標なし
    case json          // --json: NDJSON、[x,y,w,h] 整数px、confidence <1.0 のみ
    case jsonVerbose   // --json --verbose: confidence 常時、scale
}
```

#### NDJSONWriter (JSON フォーマット)

既存の NDJSONWriter を拡張。座標を正規化 float → 整数ピクセルに変換。

```swift
enum NDJSONWriter {
    static func serialize(_ frame: Frame, verbose: Bool = false) -> String
    static func serialize(_ displays: [DisplayInfo]) -> String
    static func serialize(_ windows: [WindowInfo]) -> String
    static func serializeError(_ error: CaptureError) -> String
    static func serializeInternalError(_ error: Error) -> String
}
```

変更点:
- 座標: `FrameMetadata.width/height` を使って正規化 [0,1] → 整数ピクセル変換
- `cursor`: `[Int, Int]` 整数ピクセル
- `rect`: `[Int, Int, Int, Int]` 整数ピクセル [x, y, w, h]
- `confidence`: デフォルトで 1.0 時は key 省略。`verbose: true` で常時出力
- `scale`: デフォルトで省略。`verbose: true` で出力

#### TextFormatter (テキストフォーマット)

新規追加。テキストフォーマットの出力を担当。

```swift
enum TextFormatter {
    static func formatFrame(_ frame: Frame, verbose: Bool = false) -> String
    static func formatTextOnly(_ frame: Frame) -> String
    static func formatDisplays(_ displays: [DisplayInfo]) -> String
    static func formatWindows(_ windows: [WindowInfo]) -> String
    static func formatError(_ error: CaptureError) -> String
    static func formatInternalError(_ error: Error) -> String
}
```

責務:
- `@frame` ヘッダ行生成: `seq`, `t` (ms精度), 解像度, `cursor` (整数px)
- content 行生成: `[x,y] text` (default) / `[x,y,w,h] text\tconfidence` (verbose) / `text` (text-only)
- `@displays`, `@windows` テキスト出力
- `@error` テキスト出力
- 正規化座標 → 整数ピクセル変換

**FastCapCore の Frame 型はシリアライズメソッドを持たない。** これにより:
- GateKeeper adapter は `Frame → ChangeEvent` 独自変換を定義できる
- テストは Frame を直接 assert できる（JSON パース不要）
- 将来の別フォーマット出力（delta, AX 統合等）は新たなフォーマッタを追加するだけ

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
| `FastCapCoreTests` | Frame, CaptureConfig, TextElement, CaptureError, OCREngine (`recognizeText`) |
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
