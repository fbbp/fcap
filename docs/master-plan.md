# fcap Master Plan

## Milestone

**v0.1 — Screen OCR CLI**

fcap コマンドが macOS 上で動作し、画面 OCR → NDJSON ストリームを stdout に出力できる状態。CI で unit test が green。

## PR Dependency Graph

```
PR-0 (docs + rules + master plan) ← コードなし
  │
  ▼
PR-1 (scaffold + value types)
  │     Closes #7, #8, #9, #10, #11, #12, #13
  │
  ├──────────┐
  ▼          ▼
PR-2 (OCR)  PR-3 (NDJSONWriter)  ← 並行可能
  │ #14-16   │ #17-20
  ├──────────┘
  ▼
PR-4 (ScreenDiscovery + ScreenCapturer) #21-27  ← 2 sessions, 1 PR
  │
  ▼
PR-5 (CLI integration) #29-33
  │
  ▼
PR-5b (Output format redesign)
  │
  ▼
PR-6 (Integration/E2E tests) #28, #34
  │
  ▼
PR-7 (CI finalization) #35
```

Distribution (#36-40) は Core 完了後の別フェーズ。

## PR Definitions

### PR-0: Design Foundation

コードなし。設計レビュー結果の確定 + 実装ルール + マスタープラン。

- **Branch**: `docs/design-review-v2`
- **Files**:
  - `docs/architecture-supplement.md` — レビュー反映 (OCREngine 分離, AsyncThrowingStream, signal handling)
  - `docs/remarks.md` — 設計判断 9 件追加
  - `docs/requirements.md` — OCREngine 参照更新, WindowInfo スキーマ更新
  - `docs/master-plan.md` — 本ファイル
  - `.claude/rules/implementation-workflow.md` — PR 駆動開発ルール
- **Acceptance**: ドキュメントがレビュー反映済み、ワークフロー定義済み

---

### PR-1: Project Scaffold + Value Types

Package.swift + 全 value types + ScreenPermission。全後続 PR の基盤。

- **Branch**: `feat/scaffold-value-types`
- **Issues**: Closes #7, #8, #9, #10, #11, #12, #13
- **Depends on**: PR-0
- **Scope**:
  - Package.swift — 5 targets (FastCapCore, fcapLib, fcap, FastCapCoreTests, fcapLibTests)
  - `Frame`, `FrameMetadata`, `TextElement` — OCR 結果。Sendable + Equatable
  - `CaptureConfig`, `CaptureSource` — キャプチャ設定。precondition(frameInterval > 0)
  - `CaptureError` — Error + Sendable + Equatable + LocalizedError。streamFailed(description: String)
  - `DisplayInfo`, `WindowInfo` — Discovery 結果。title/bundleID は String?
  - `ScreenPermission` — CGPreflightScreenCaptureAccess wrapper。Bool
  - Sources/fcapLib/, Sources/fcap/Main.swift — placeholder
  - Tests/FastCapCoreTests/ — value type unit tests
- **Design notes**:
  - 全 struct: let フィールドのみ、Sendable + Equatable (auto-synthesized)
  - CaptureError.streamFailed: description: String (not Error) — Sendable safety
  - WindowInfo.title/bundleID: String? — SCWindow API に忠実、nil → key 省略
  - ScreenPermission: コンパイルチェックのみ (TCC 状態依存のため CI テスト不可)
- **Acceptance**: swift build green, swift test green (ローカル検証。macOS CI は PR-7 で追加)

---

### PR-2: OCR Engine

OCREngine static method + 合成画像テスト。PR-3 と並行可能。

- **Branch**: `feat/ocr-engine`
- **Issues**: Closes #14, #15, #16
- **Depends on**: PR-1
- **Scope**:
  - `OCREngine` — enum, `static func recognizeText(in: CGImage) async throws -> [TextElement]`
  - 合成画像テストヘルパー (CoreGraphics で白背景に黒テキスト描画)
  - OCR unit tests (基本認識, bounding box, 空画像, top-left origin)
- **Design notes**:
  - enum static method — cooperative thread pool で実行 (actor serial executor を占有しない)
  - VNRecognizeTextRequest (.accurate)
  - 座標変換: `toImageCoordinates(origin: .upperLeft)` で top-left origin
  - テキスト未検出 → 空配列 (throw しない)
  - VNRequest 失敗 → throw CaptureError.ocrFailed
- **Acceptance**: 合成画像で OCR 認識成功、座標 top-left origin、CI green

---

### PR-3: NDJSONWriter

Frame/Discovery/Error のシリアライズ。PR-2 と並行可能。

- **Branch**: `feat/ndjson-writer`
- **Issues**: Closes #17, #18, #19, #20
- **Depends on**: PR-1
- **Scope**:
  - `NDJSONWriter` — enum, serialize(Frame), serialize([DisplayInfo]), serialize([WindowInfo]), serializeError, serializeInternalError
  - Tests/fcapLibTests/NDJSONWriterTests.swift — 全出力パターン
- **Design notes**:
  - 手書きシリアライズ (JSONEncoder 不使用) — フィールド順序固定
  - Frame 出力順: t → seq → type → meta → content
  - optional (windowID, windowTitle, bundleID, cursor): nil → key 省略
  - Discovery: isMain → `"main"`, isOnScreen → `"onScreen"`。false → key absent
  - WindowInfo.title/bundleID: String? → nil 時 key 省略
  - JSON 特殊文字エスケープ必須
  - 全 7 エラーコード + fix フィールド (user-actionable のみ)
- **Acceptance**: requirements.md §4 スキーマ完全一致、カバレッジ 100%

---

### PR-4: ScreenDiscovery + ScreenCapturer

Discovery（ディスプレイ/ウィンドウ列挙）+ Capturer（画面キャプチャ → OCR → Frame ストリーム）。
全て CI テスト不可（TCC + 実ディスプレイ必要）。2 セッションに分けて 1 PR に積む。

- **Branch**: `feat/screen-capture`
- **Issues**: Closes #21, #22, #23, #24, #25, #26, #27
- **Depends on**: PR-2, PR-3
- **Scope**:
  - `ScreenDiscovery` — enum, `displays() async throws -> [DisplayInfo]`, `windows() async throws -> [WindowInfo]`
  - `ScreenCapturer` — actor
    - `init(config:) async throws` — SCShareableContent → SCContentFilter → SCStreamConfiguration (SCStream は frames() で生成)
    - `frames() -> AsyncThrowingStream<Frame, Error>` — single-use, .bufferingNewest(1)
  - SCContentFilter construction: 4 パターン (primaryDisplay/display/window/application)
  - autoExcludeTerminal: `$TERM_PROGRAM` + process tree walk → terminal window IDs → exceptingWindows
  - OCR failure: 単発 → skip (seq gap), 3 連続 → finish(throwing: .ocrFailed)
- **Design notes**:
  - ScreenDiscovery: SCShareableContent enumeration → DisplayInfo/WindowInfo マッピング
  - ScreenDiscovery: SCShareableContent 取得失敗 → CaptureError.permissionDenied
  - ScreenCapturer: **AsyncThrowingStream** (not AsyncStream) — エラー伝搬可能
  - ScreenCapturer: **onTermination** で SCStream.stopCapture() 自動呼び出し — stop() 削除
  - onTermination は @Sendable 同期クロージャ → `Task { [weak self] in try? await self?.stream?.stopCapture() }` (fire-and-forget)
  - OCR failure counter は ScreenCapturer 内部管理
  - seq 番号: OCR 前に採番。スキップ時もインクリメント済み → 消費者がギャップ検知
  - .application の display 解決: frontmost window → 所属 display 特定
- **Session plan**:
  - Session 1: ScreenDiscovery + ScreenCapturer core (primaryDisplay + display, 基本パイプライン) → 手動検証
  - Session 2: 残り CaptureSource (window/application) + autoExcludeTerminal + OCR failure counter → 手動検証 → PR 作成
- **Acceptance**: ローカルで display/window リスト取得、Frame 生成確認、メモリ膨張なし、autoExcludeTerminal 動作

---

### PR-5: CLI Integration

全コンポーネント接続。ArgumentParser + シグナル処理 + パイプ処理。

- **Branch**: `feat/cli-integration`
- **Issues**: Closes #29, #30, #31, #32, #33
- **Depends on**: PR-4
- **Scope**:
  - `FcapCommand: AsyncParsableCommand` — flags, validate(), run()
  - `ListTarget` enum (displays/windows)
  - Sources/fcap/Main.swift — `FcapCommand.main()`
  - stdout setup, signal handling, permission check, capture loop
- **Design notes**:
  - **validate()**: --every >= 1, --count >= 1
  - **setlinebuf(stdout)** — パイプ時の行バッファ保証
  - **signal(SIGPIPE, SIG_IGN)** — 下流切断時のクラッシュ防止
  - **SIGINT/SIGTERM**: DispatchSource.makeSignalSource + TaskGroup "first to finish wins"
  - **awaitTerminationSignal**: `OSAllocatedUnfairLock<State>` で double-resume 防止
  - **withTaskCancellationHandler** で DispatchSource リーク防止
  - **writeLine()** + ferror(stdout) で EPIPE 検出 → clean exit
  - Flag priority: Discovery (-l) > Capture (-n / continuous)
  - Target priority: --app > --window > --display > primaryDisplay
- **Acceptance**: 全モード動作、SIGINT/SIGTERM graceful stop、SIGPIPE clean exit

---

### PR-6: Integration / E2E Tests

ローカル検証スクリプト + integration test code。CI テスト不可。

- **Branch**: `feat/integration-tests`
- **Issues**: Closes #28, #34
- **Depends on**: PR-5
- **Scope**:
  - Tests/FastCapCoreTests/LocalIntegrationTests.swift — ScreenCapturer integration (CI skip)
  - E2E test scripts — `fcap -n 1 | jq .`, `fcap -l displays`, `fcap | head -n 3`
- **Design notes**:
  - LocalIntegrationTests: `#if !CI` ガードまたは test plan で CI skip
  - E2E: shell script で自動化、ローカル実行のみ
- **Acceptance**: ローカルで全テスト pass

---

### PR-7: CI Finalization

macOS CI (swift build + swift test) の追加 + パイプライン最終調整。コスト対効果を評価の上、導入判断。

- **Branch**: `feat/ci-finalization`
- **Issues**: Closes #35
- **Depends on**: PR-6
- **Scope**:
  - .github/workflows/ci.yml 最終版
  - PR check + main push trigger
  - macOS runner, swift build + swift test
  - LocalIntegrationTests skip 設定
- **Acceptance**: CI green on all test targets

---

### PR-5b: Output Format Redesign

LLM 最適化テキストフォーマットをデフォルトに。JSON を `--json` でオプション提供。座標を整数ピクセルに変更。

- **Branch**: `feat/output-format-redesign`
- **Issues**: Epic #53, Closes #54, #55, #56, #57, #58
- **Depends on**: PR-5
- **Scope**:
  - `OutputFormat` enum — フォーマット選択 (text/textVerbose/textOnly/json/jsonVerbose)
  - `TextFormatter` — テキストフォーマット出力 (frame, discovery, error)
  - `NDJSONWriter` 更新 — 整数ピクセル座標、confidence 省略
  - `FcapCommand` — `--json`, `--verbose`, `--text-only`, `--all` フラグ追加
  - Windows フィルタ — デフォルト: onScreen + 非空タイトル
  - 全テスト更新・追加
- **Design notes**:
  - 座標: 正規化 [0,1] → 整数ピクセル (FrameMetadata.width/height で変換)
  - テキスト default: `[x,y] text` + confidence <1.0 のみタブ区切り
  - テキスト verbose: `[x,y,w,h] text\tconfidence` + scale
  - text-only: テキストのみ、座標なし
  - JSON default: `[x,y,w,h]` 整数px、confidence <1.0 のみ
  - JSON verbose: confidence 常時 + scale
  - Discovery text: `@displays` / `@windows` フォーマット
  - Error text: `@error code=... msg="..."`
  - フレーム間デリミタ: 空行 (`\n\n`)
  - Flag validation: `--text-only` と `--verbose`/`--json` は排他
- **Acceptance**: 全フォーマット出力、フラグ排他バリデーション、swift build + swift test green

---

### Distribution (別フェーズ)

Core (PR-0〜7) 完了後に着手。外部セットアップ (Developer ID 証明書, Homebrew tap リポジトリ) が前提。

| PR | Scope | Issues |
|----|-------|--------|
| PR-8 | Code signing | #36 |
| PR-9 | Notarization | #37 |
| PR-10 | Universal Binary | #38 |
| PR-11 | Homebrew tap | #39 |
| PR-12 | Release automation | #40 |

## Design Review Changes

設計レビュー (3 ラウンド) で確定した変更。全て docs/ に反映済み。

| ID | Change | Affected PRs |
|----|--------|-------------|
| C1 | recognizeText → OCREngine enum static method | PR-2 |
| C2 | signal handler → DispatchSource + TaskGroup | PR-5 |
| C3 | stop() 削除 → frames() onTermination 自動管理 | PR-4 |
| W1 | 全 value types に Equatable 追加 | PR-1 |
| W2 | CaptureError に LocalizedError 追加 | PR-1 |
| W3 | WindowInfo.title/bundleID → String? | PR-1, PR-3 |
| W6 | --count >= 1 validation 追加 | PR-5 |
| R2-W6 | AsyncStream → AsyncThrowingStream | PR-4 |
| R2-W5 | OCR failure counter 所在を明記 | PR-4 |
| R2-W1 | awaitTerminationSignal double-resume 防止 | PR-5 |
| R3 | continuation leak 防止 (shared State tuple) | PR-5 |
