# Discovery: ax-tree-channel

> **Status:** Exit Criteria 達成。Prerequisites 全完了 (Swift 6.2: PR #71, modularize: PR #76)。2026-03-24: Round 3 (4 モデル) + Round 4 (GPT-5.4 Pro ×3 + 5 モデルクロスバリデーション) の全 findings を反映。実装準備完了。

## 1. Context

| Item | Content |
|------|---------|
| **What** | macOS Accessibility API (AXUIElement) を使って UI ツリー構造・操作可否状態・操作可能アクションを取得する新チャネルを独立した AXTreeKit モジュールとして追加し、fcap の出力に統合する。同時にモジュール構造を module-first に再編し、FastCapCore を廃止して各 Kit が型を自己所有する形に移行する |
| **Why** | 現在の fcap は OCR のみで「画面を読んでいる」状態。AX tree を加えることで「画面を理解している」状態になる。UI 要素のロール・ラベル・操作可否状態 (enabled/focused/selected/expanded)・操作可能アクションは OCR では取得不可能な構造情報。全ての UI 自動化エージェントの前提条件であり、Peekaboo との差別化の核 |
| **Who** | AI エージェント (消費者)、fcap CLI (プロデューサー)、macOS Accessibility API (外部依存)、TCC サブシステム (権限)。GateKeeper は別リポ・別プロセスとして fcap の NDJSON 出力を消費 (JSON スキーマが契約、Swift 型の共有なし) |

**出典:** `notes/fcap next req.md` #1 (Tier S, ★★★★★), v1.0 スコープ

## 2. Scope

| Category | Items |
|----------|-------|
| **In** | AXTreeKit モジュール新設 (独立 library product、他 Kit 依存ゼロ・外部 SPM 依存なし — ApplicationServices は macOS 標準)、AXUIElement ツリー走査 (`AXTreeEngine` static enum、**BFS 幅優先**)、`AXNode` ツリー型 (role/subrole/name/value/actions/state/frame/children、AXTreeKit 所有 — 詳細は §AXNode 情報設計)、`AXSnapshot` (root: AXNode + truncated + errors、AXTreeKit 所有)、`AXTreeError` 型 (AXTreeKit 所有、※旧名 AXError から改名 — ApplicationServices 同名型との衝突回避)、`AccessibilityPermission` (AXTreeKit 所有、protocol 化して DI 可)、`AXTreeConfig` (maxDepth/maxElements/timeout/maxValueLength、AXTreeKit 所有)、FastCapCore 廃止 (型を各 Kit に分配)、`TextElement` を OCRKit に移動、`OCRError` 新設 (OCRKit 所有)、`CaptureConfig` / `DisplayInfo` / `WindowInfo` / `ScreenPermission` / `CaptureError` を CaptureKit に移動、`Frame` / `FrameContent` enum を fcapLib に配置、エラー統合マッピング `UnifiedError` (fcapLib) + exit code 完全マッピング、`ProcessResolver` (bundleID ↔ pid_t 双方向解決、fcapLib)、`AXPipeline` (fcapLib)、権限ベース自動判定 CLI (v1.0: AX 優先)、`--ax-only` / `--ocr-only` override (排他)、`--app` / `--pid` (排他) / デフォルト=フォアグラウンド、Package.swift に AXTreeKit / OCRKit / CaptureKit を library product として公開、NDJSON 出力に `schemaVersion: 1`、ユニットテスト + TCC テスト (`FCAP_AX_TCC_TESTS` env var) |
| **Out** | AXObserver (変更通知/リアルタイム監視) — 将来の delta streaming で導入、ax-role-prefix-format — 別 PR、delta-text-format — 別 PR、non-text-element-description — 別 PR、AX 経由の操作実行 (PerformAction) — 読み取り専用に限定、OCR + AX の重複排除/融合 — GateKeeper (別リポ) の責務、共有 protocol による DI — クロージャ注入で代替、FastCapCore の library product 維持 — 廃止する、`--combined` フラグ — v2.0 GateKeeper が fcap を subprocess として呼ぶ際の IF (v1.0 スコープ外) |

### モジュール構造 (実装後)

```text
AXTreeKit/   (独立 product, ApplicationServices のみ)
├── AXTreeEngine.swift
├── AXNode.swift
├── AXSnapshot.swift
├── AXTreeConfig.swift
├── AccessibilityPermission.swift
└── AXTreeError.swift

OCRKit/      (独立 product, Vision のみ)
├── OCREngine.swift
├── TextElement.swift         ← FastCapCore から移動
└── OCRError.swift            ← CaptureError.ocrFailed を分離

CaptureKit/  (独立 product, ScreenCaptureKit のみ)
├── ScreenCapturer.swift
├── CapturedImage.swift       (package access 維持)
├── ScreenDiscovery.swift
├── CaptureConfig.swift       ← FastCapCore から移動
├── DisplayInfo.swift         ← FastCapCore から移動
├── WindowInfo.swift          ← FastCapCore から移動
├── ScreenPermission.swift    ← FastCapCore から移動
├── TerminalExclusion.swift
└── CaptureError.swift        ← permissionDenied, streamFailed 等

FastCapCore/ → 廃止 (全型を上記 3 Kit に分配)

fcapLib/     (統合層, 全 Kit を import)
├── Frame.swift               Frame, FrameMetadata, FrameContent enum
├── CapturePipeline.swift
├── AXPipeline.swift          NEW
├── UnifiedError.swift        各 Kit エラー → CLI 出力マッピング
├── FcapCommand.swift
├── NDJSONWriter.swift
├── TextFormatter.swift
└── ...
```

```text
依存グラフ:

CaptureKit    OCRKit    AXTreeKit
    ↑           ↑          ↑
    └────── fcapLib ───────┘  (+ArgumentParser)
                ↑
              fcap
```

各 Kit は相互依存なし、共通親モジュールなし。消費者は必要な Kit だけ `import` できる。

### AXNode 情報設計

```swift
struct AXNode: Sendable, Codable {
    let role: String
    let subrole: String?          // kAXSubroleAttribute (secure text 判定、ボタン種別等)
    let name: String?             // 正規化: AXTitle ?? AXDescription ?? text(AXTitleUIElement)
    let value: AXValuePayload?    // role 依存の値
    let actions: [String]
    let state: AXNodeState
    let frame: AXRect?            // kAXPositionAttribute + kAXSizeAttribute (グローバル座標)
    let children: [AXNode]
}

enum AXValuePayload: Sendable, Codable {
    case string(String)
    case number(Double)
    case bool(Bool)
}

struct AXNodeState: Sendable, Codable {
    let focused: Bool?            // kAXFocusedAttribute (focusable element のみ)
    let enabled: Bool?            // kAXEnabledAttribute (interactable element のみ)
    let selected: Bool?           // kAXSelectedAttribute
    let expanded: Bool?           // kAXExpandedAttribute
    let main: Bool?               // kAXMainAttribute (window のみ)
    let minimized: Bool?          // kAXMinimizedAttribute (window のみ)
    let modal: Bool?              // kAXModalAttribute (window のみ)
}

struct AXRect: Sendable, Codable {
    let x: Double
    let y: Double
    let width: Double
    let height: Double
}
```

**設計判断:**
- **`name` (旧 `label`)**: raw AX 属性は `AXTitle`/`AXDescription`/`AXTitleUIElement` と複数ある。`name` フィールドに正規化して出力。優先順: `AXTitle ?? AXDescription ?? text(AXTitleUIElement)`。フィールド名を `name` にすることで「正規化済み」であることを明示
- **`value: AXValuePayload?`**: `kAXValueAttribute` は role 依存 (text field→string, checkbox→bool, slider→number)。`String?` では checkbox/slider の状態が落ちる。後から型を変えると schema break
- **`subrole`**: secure text 判定は `subrole == "AXSecureTextField"` で行う (role ではない)。ボタン種別 (close/minimize/toolbar) の識別にも有用
- **状態属性 `Bool?`**: `nil` = unsupported/not applicable、`false` = 実際に false。非 optional `Bool` だと「unsupported」と「false」が区別できず嘘データになる。後から `Bool?` に変えると wire break
- **`frame`**: `kAXPositionAttribute` (グローバル座標) + `kAXSizeAttribute`。Screen Understanding を名乗る以上、座標は基本情報。OCR は既に bounding box を出力しており、AX で座標なしは情報の後退。max 2000 ノードで +127KB (GateKeeper が最適化)
- **window 状態 (main/minimized/modal)**: agent が「どの window が操作対象か」を判断するのに必須。minimized window に操作を試みる、modal を見逃す等の誤動作を防止

**secure text マスク**: `subrole == "AXSecureTextField"` の場合、`value` を `.string("••••••")` にマスク

### Package.swift products

```swift
products: [
    .library(name: "AXTreeKit", targets: ["AXTreeKit"]),
    .library(name: "OCRKit", targets: ["OCRKit"]),
    .library(name: "CaptureKit", targets: ["CaptureKit"]),
    .executable(name: "fcap", targets: ["fcap"]),
]
```

## 3. Flows

### 正常系: デフォルト (AX 優先)

```mermaid
sequenceDiagram
    actor Agent as AI Agent
    participant CLI as FcapCommand
    participant TCC as TCC Subsystem
    participant AXE as AXTreeEngine

    Agent->>CLI: fcap --app com.apple.Safari
    CLI->>TCC: AXIsProcessTrusted()
    TCC-->>CLI: true
    Note over CLI: AX 優先 → AX-only モード

    CLI->>AXE: snapshot(pid:config:)
    AXE-->>CLI: AXNode tree
    CLI->>CLI: Frame(.ax(snapshot)) → serialize
    CLI-->>Agent: stdout { "channel": "ax", ... }
```

### 正常系: OCR フォールバック (Accessibility 権限なし)

```mermaid
sequenceDiagram
    actor Agent as AI Agent
    participant CLI as FcapCommand
    participant TCC as TCC Subsystem
    participant SC as ScreenCapturer
    participant OCR as OCREngine

    Agent->>CLI: fcap --app com.apple.Safari
    CLI->>TCC: AXIsProcessTrusted() → false
    CLI->>TCC: ScreenPermission.isAuthorized() → true
    Note over CLI: AX 不可 → OCR フォールバック

    CLI->>SC: frames()
    SC-->>CLI: CapturedImage
    CLI->>OCR: recognizeText(image)
    OCR-->>CLI: [TextElement]
    CLI->>CLI: Frame(.ocr(elements)) → serialize
    CLI-->>Agent: stdout { "channel": "ocr", ... }
```

### 正常系: 明示 OCR-only (Phase 1 互換)

```mermaid
sequenceDiagram
    actor Agent as AI Agent
    participant CLI as FcapCommand
    participant SC as ScreenCapturer
    participant OCR as OCREngine

    Agent->>CLI: fcap --ocr-only
    CLI->>SC: frames()
    SC-->>CLI: CapturedImage
    CLI->>OCR: recognizeText(image)
    OCR-->>CLI: [TextElement]
    CLI->>CLI: Frame(.ocr(elements)) → serialize
    CLI-->>Agent: stdout { "channel": "ocr", ... }
```

### 参考 (v2.0): combined (GateKeeper — 別プロセス、本 Discovery の実装対象外)

```mermaid
sequenceDiagram
    actor Agent as AI Agent
    participant GK as GateKeeper (別リポ/別プロセス)
    participant CLI as fcap
    participant AXE as AXTreeEngine
    participant OCR as OCREngine

    Agent->>GK: subscribe
    GK->>CLI: fcap --combined --app com.apple.Safari (subprocess)
    par AX パイプライン
        CLI->>AXE: snapshot(pid:config:)
        AXE-->>CLI: AXNode tree
    and OCR パイプライン
        CLI->>OCR: recognizeText(image)
        OCR-->>CLI: [TextElement]
    end
    CLI-->>GK: stdout NDJSON (JSON スキーマが契約)
    Note over GK: 重複排除・トークン最適化・70%+ フィルタ
    GK-->>Agent: optimized stream
```

### 異常系: Accessibility 権限なし (--ax-only 指定時)

```mermaid
sequenceDiagram
    actor Agent as AI Agent
    participant CLI as FcapCommand
    participant TCC as TCC Subsystem

    Agent->>CLI: fcap --ax-only
    CLI->>TCC: AXIsProcessTrusted() → false
    Note over CLI: AXTreeError.permissionDenied
    CLI-->>Agent: stderr: error + fix hint (System Settings > Privacy > Accessibility)
    Note over CLI: exit code 2
```

### 異常系: 両方の権限なし

```mermaid
sequenceDiagram
    actor Agent as AI Agent
    participant CLI as FcapCommand
    participant TCC as TCC Subsystem

    Agent->>CLI: fcap
    CLI->>TCC: AXIsProcessTrusted() → false
    CLI->>TCC: ScreenPermission.isAuthorized() → false
    Note over CLI: 両権限なし → エラー
    CLI-->>Agent: stderr: error + fix hint (both permissions)
    Note over CLI: exit code 2
```

### 異常系: 対象アプリが終了/応答なし

```mermaid
sequenceDiagram
    actor Agent as AI Agent
    participant CLI as FcapCommand
    participant AXE as AXTreeEngine
    participant AX as AXUIElement API

    Agent->>CLI: fcap --ax-only --app com.example.App
    CLI->>AXE: snapshot(pid:config:)
    AXE->>AX: AXUIElementCopyAttributeValue(...)
    AX-->>AXE: kAXErrorCannotComplete / kAXErrorInvalidUIElement
    Note over AXE: エラーハンドリング: propagate
    AXE--xCLI: AXTreeError.treeFailed(description)
    CLI-->>Agent: error output
```

### 異常系: ターゲット解決失敗 (アプリ未起動/無効PID)

```mermaid
sequenceDiagram
    actor Agent as AI Agent
    participant CLI as FcapCommand
    participant Resolver as ProcessResolver (fcapLib)

    Agent->>CLI: fcap --app com.example.NotRunning
    CLI->>Resolver: resolve(bundleID:)
    Resolver-->>CLI: nil (アプリ未起動)
    CLI-->>Agent: stderr: "No running application with bundle ID: com.example.NotRunning"
    Note over CLI: exit code 1
```

**解決失敗ケース一覧:**

| 入力 | 失敗条件 | エラー | exit code |
|------|---------|--------|-----------|
| `--app <bundleID>` | 未起動 | applicationNotFound | 1 |
| `--app <bundleID>` | 複数インスタンス | `NSRunningApplication.runningApplications(withBundleIdentifier:)` の `.first` を使用 (任意だが決定的。99% は単一インスタンス) | — |
| `--pid <pid>` | 無効 PID (プロセス不在) | applicationNotFound | 1 |
| デフォルト (フォアグラウンド) | フォアグラウンドアプリなし (ログイン画面等) | noForegroundApp | 1 |

### 正常系: デフォルト (フラグなし、v1.0)

```mermaid
sequenceDiagram
    actor Agent as AI Agent
    participant CLI as FcapCommand
    participant Resolver as ProcessResolver
    participant TCC as TCC Subsystem
    participant AXE as AXTreeEngine

    Agent->>CLI: fcap
    CLI->>Resolver: foregroundApp()
    Resolver-->>CLI: pid_t (フォアグラウンドアプリ)
    CLI->>TCC: AXIsProcessTrusted()
    alt AX 権限あり
        TCC-->>CLI: true
        CLI->>AXE: snapshot(pid:config:)
        AXE-->>CLI: AXNode tree
        CLI-->>Agent: stdout { "channel": "ax", ... }
    else AX 権限なし → OCR フォールバック
        TCC-->>CLI: false
        Note over CLI: OCR フォールバック (Screen Recording 権限チェック → OCR)
        CLI-->>Agent: stdout { "channel": "ocr", ... }
    end
```

**フォールバック方針 (v1.0):** 権限ベースのみ。AX 権限あり + AX 実行時エラー (cannotComplete 等) の場合は OCR にフォールバックせずエラーを返す。実行時フォールバックは v2.0 GateKeeper の責務。

**OCR フォールバック時のターゲット:** OCR フォールバック発生時、`--app`/`--pid` のターゲット指定は CaptureKit の window filter に引き継がれる。`ProcessResolver` が `pid_t ↔ bundleID` を双方向解決し、CaptureKit は bundleID で window filter を適用する。ターゲットアプリの画面のみが OCR 対象となる。

### AX 属性取得のエラーポリシー

| レベル | 条件 | 対応 |
|--------|------|------|
| **Root 到達失敗** | `AXUIElementCreateApplication` → 属性取得で kAXErrorCannotComplete / kAXErrorInvalidUIElement | fatal: `AXTreeError.treeFailed` を throw |
| **個別属性欠損** | 特定 attribute が unsupported / 型不一致 / 値なし | 正規化: role→`"AXUnknown"`, name→`nil`, value→`nil`, actions→`[]`, bool属性→`nil` |
| **Subtree 走査失敗** | children 取得中にエラー (子要素が stale 等) | skip: 該当ノードを省略、`AXSnapshot.errors` にエラー内容を記録して続行 |

### 異常系: --ocr-only + Screen Recording 権限なし

```mermaid
sequenceDiagram
    actor Agent as AI Agent
    participant CLI as FcapCommand
    participant TCC as TCC Subsystem

    Agent->>CLI: fcap --ocr-only
    CLI->>TCC: ScreenPermission.isAuthorized() → false
    Note over CLI: CaptureError.permissionDenied
    CLI-->>Agent: stderr: error + fix hint (System Settings > Privacy > Screen Recording)
    Note over CLI: exit code 2
```

### Exit Code マッピング (完全)

| exit code | 条件 | UnifiedError |
|-----------|------|-------------|
| 0 | 正常終了 | — |
| 1 | ターゲット解決失敗 (未起動/無効PID/フォアグラウンドなし) | `.targetNotFound` |
| 2 | 権限不足 (AX / Screen Recording / 両方) | `.permissionDenied` |
| 3 | ランタイムエラー (AX treeFailed / capture streamFailed / OCR failure) | `.runtimeError` |

### 異常系: AX tree 走査制限到達

```mermaid
sequenceDiagram
    actor Agent as AI Agent
    participant CLI as FcapCommand
    participant AXE as AXTreeEngine
    participant AX as AXUIElement API

    Agent->>CLI: fcap --ax-only --app com.apple.Safari
    CLI->>AXE: snapshot(pid:config:)
    AXE->>AX: 再帰走査 (巨大 DOM)
    Note over AXE: BFS 走査: maxDepth:20 or maxElements:2000 に到達
    AXE-->>CLI: AXSnapshot (root: AXNode, truncated: true, errors: [])
    CLI-->>Agent: output with "truncated": true
```

**網羅チェック:**
- [x] 全 actor のフローが描かれている (v1.0 + v2.0 GateKeeper)
- [x] 各フローに正常系がある (AX 優先、OCR フォールバック、OCR-only、combined)
- [x] 各フローに異常系がある (権限なし×3パターン、アプリ終了、走査制限、ターゲット解決失敗)
- [x] エラーハンドリング戦略が明記されている (権限: abort、アプリ終了: propagate、走査制限: partial result、属性欠損: 正規化、subtree失敗: skip)
- [x] exit code マッピングが完全 (0/1/2/3)
- [x] OCR フォールバック時のターゲット引き継ぎが定義されている
- [x] actor 間の境界が明確
- [x] GateKeeper はプロセス境界 (NDJSON) で分離

## 4. Constraints

| Category | Constraint |
|----------|-----------|
| **Performance** | AX tree 走査は OCR より桁違いに高速 (C 関数ベースのシステムコール)。ただし巨大アプリ (Safari 100+ タブ) では走査に数百ms かかる可能性。AXUIElementSetMessagingTimeout + 深度/要素数制限でガード |
| **Platform** | macOS 15+ (Sequoia)。Swift 6.2 (Xcode 26)。ApplicationServices フレームワーク (macOS 標準、追加依存なし) |
| **Compatibility** | 既存の OCR パイプラインを壊さない。`--ocr-only` で Phase 1 **additive schema 互換** (既存フィールド不変、`channel: "ocr"` が新規追加される)。Frame 型は enum 化するが既存テストは全て移行 |
| **Concurrency** | Swift 6.2 strict concurrency + `NonisolatedNonsendingByDefault`。`@concurrent` で AX 走査をバックグラウンド実行。**AXUIElement は `snapshot()` 関数内ローカルに限定し、Task 境界を越えない。** `AXNode` (値型) と `AXSnapshot` のみ Sendable。AsyncThrowingStream の producer は `Task.detached` を使用 (nonsending デフォルトにより `Task {}` は caller の isolation を継承し、consumer と同一 executor でデッドロック。`@concurrent` + 構造化 Task が基本、stream producer のみ detached) |
| **TCC** | Accessibility 権限は Screen Recording 権限とは別。`AXIsProcessTrusted()` で事前チェック。AX-only モードは Screen Recording 不要。**テスト戦略:** `FCAP_AX_TCC_TESTS` 環境変数で AX 権限必須テストをゲート (既存 `FCAP_TCC_TESTS` と同パターン)。`AccessibilityPermission` は protocol 化して DI、権限チェックロジックは mock で unit test 化 |
| **Security** | AX API は `kAXValueAttribute` でテキスト内容を返す。**`subrole == kAXSecureTextFieldSubrole`** (パスワードフィールド) の場合、value を `"••••••"` にマスク (※ role ではなく subrole で判定 — Apple 公式定義)。`AXTreeConfig.maxValueLength` (デフォルト 10KB) で巨大テキスト値を truncate (suffix `…`)。PII フィルタリングは GateKeeper (v2.0) の責務、v1.0 は raw output (パスワードマスクのみ)。README に明記 |
| **Module Independence** | 各 Kit (AXTreeKit, OCRKit, CaptureKit) は相互依存なし・共通親なし。Kit 間で共有する概念はゼロ (v1.0 時点で検証済み)。将来 phantom-type-coordinates で共有モジュールが必要になる可能性があるが、v1.0 スコープ外 |

## 5. Dependencies

| Direction | Item | Status |
|-----------|------|--------|
| **Requires** | Phase 1 完了 (PR-0~7) | ✅ ready (merge 済み) |
| **Requires** | Swift 6.2 移行 | ✅ ready (PR #71 merge 済み) |
| **Requires** | modularize-fastcapcore | ✅ ready (PR #76 merge 済み, 166 tests) |
| **Requires** | ApplicationServices framework | ✅ ready (macOS 標準) |
| **Requires** | TCC Accessibility 権限 (テスト環境) | ✅ ready (開発マシンで許可すれば可) |
| **Blocks** | ax-role-prefix-format (#15) | — |
| **Blocks** | delta-text-format AX 対応 (#4) | — |
| **Blocks** | non-text-element-description (#14) | — |
| **External** | AXUIElement C API (ApplicationServices) | macOS 10.2+ で安定 |

## 6. Trade-offs (確定)

| # | Decision | Chosen | Alternatives Considered | Rationale |
|---|----------|--------|------------------------|-----------|
| 1 | **パッケージ戦略** | A: 同一 Package.swift に複数 library product | B: ローカルパッケージ, C: 別リポ, D: サブディレクトリ | SPM は product 単位で依存解決。消費者は必要な Kit だけビルド。clone は全体だが 240KB 未満で問題なし。個人+AI チームにマルチリポは過剰。独立バージョニングが必要になったら切り出し (機械的作業) |
| 2 | **Kit 間の依存関係** | 完全独立 (共通親モジュールなし) | A: FastCapCore に型集約, B: 共有型パッケージ, C: 一方向依存 | 各 Kit が型を自己所有。FastCapCore を廃止。Kit 間の共有概念はゼロ (v1.0 時点で全型の生産者・消費者を追跡し検証済み)。消費者が必要な Kit だけ import でき、不要なフレームワークがリンクされない → 不要な権限の話自体が消える |
| 3 | **Frame / FrameContent の配置** | fcapLib (統合層) | A: FastCapCore (旧案), B: 新設 FrameKit, C: Protocol/existential | fcapLib だけが全 Kit を知る唯一のモジュール。FrameContent enum の全ケースを一箇所に列挙できる。GateKeeper は別リポ (JSON 境界) なので Frame を library product にする必要なし。型安全性 ("Make illegal states unrepresentable") を維持 |
| 4 | **CLI デフォルト動作** | AX 優先、OCR フォールバック | A: `--ax` フラグ, B: `--channel`, C: サブコマンド, D: 権限ベースで combined, E: プロファイル | **v1.0:** AX があれば AX、なければ OCR。combined は GateKeeper (別リポ) 担当。`--ocr-only` / `--ax-only` で override |
| 5 | **OCR+AX 同時取得** | v1.0: AX 優先 (combined なし)。v2.0: GateKeeper 経由で combined | B: 常に両方, C: AX 優先, D: 権限自動, E: 排他 | AX 導入後、OCR テキストは AX の劣化コピー。重複排除なしの combined は冗長 (トークン浪費)。GateKeeper が融合・最適化を担当 |
| 6 | **走査制限** | D: 深度 + 要素数の組み合わせ + **BFS** | A: 固定深度, B: 要素数, C: タイムアウト, E: 適応的, F: ユーザー指定, G: DFS | 消費者ファースト: 見えるべきものが見えない方が致命的。maxDepth:20 + maxElements:2000。**BFS (幅優先) 走査**: 同一深度の sibling を公平に走査してから子に入る。DFS だと巨大 subtree (Safari 100+タブの DOM) が先行 sibling のバジェットを食い尽くし、ツールバー・アドレスバー・ナビボタンが消える。AI agent にとって浅い操作可能要素 (メニュー、ボタン、入力欄) は深い DOM 構造より重要。`AXSnapshot.truncated: Bool` で通知 (v1.0 は理由区別なし、Bool で十分) |
| 7 | **実装パターン** | B: Static enum (`AXTreeEngine`) | A: Actor, C: Struct, D: Class | ステートレスなスナップショット操作。OCREngine と一貫。Swift 6.2 で `@concurrent` 適用。将来 AXObserver 必要時に別途 Actor 導入 |
| 8 | **PID 取得** | F: 3方式全部 | A: `--app` のみ, B: フォアグラウンド, C: `--pid`, D: window 逆引き, E: 全アプリ | 消費者ファースト: `--app` (bundleID 既知)、`--pid` (スクリプト)、デフォルト=フォアグラウンド (最も自然)。`ProcessResolver` が **bundleID ↔ pid_t を双方向解決** (NSRunningApplication 経由)。AXTreeKit は pid_t を受け取り、CaptureKit は bundleID を受け取る。OCR フォールバック時は `ProcessResolver` が pid_t → bundleID に逆変換し、CaptureKit の window filter に渡す。ターゲット解決は channel 選択より前に完了する |
| 9 | **AX-only モード** | A: サポート | B: 非サポート, C: 自動判定 | 権限ハードル低減 (Screen Recording 不要)。AX だけで十分なユースケースが多い。module-first により `import AXTreeKit` のみで完結 (ScreenCaptureKit リンク不要) |
| 10 | **出力スキーマ** | C: チャネルフィールド | A: フィールド追加, B: 新 type, D: マルチチャネル | `{ "type": "frame", "channel": "ax" \| "ocr" \| "combined", ... }` 統一的、拡張性。GateKeeper はこの JSON スキーマを契約として消費。AX 出力例は下記参照 |
| 11 | **AXNode モデル** | B: ツリー構造 | A: フラット配列, C: 隣接リスト, D: インデント付きテキスト | UI 構造が自然に表現される。`children: [AXNode]` で再帰型。`AXSnapshot { root: AXNode, truncated: Bool }` でメタデータ分離 |
| 12 | **GateKeeper の配置** | 別リポ・別プロセス | A: 同一リポ内モジュール, B: 同一リポ内サブパッケージ | 責務が完全に異なる (fcap = 生データ取得、GK = 融合・最適化)。プロセス境界 (NDJSON stdout) で分離することで、fcap は library product 不要、モジュール構造が大幅に簡素化。リリースサイクル独立 |
| 13 | **エラー型の分割** | Kit ごとに独立エラー型 | A: 共有 CaptureError (旧), B: エラー Protocol | 各 Kit が自己完結。fcapLib の `UnifiedError` で CLI 出力にマッピング。enum exhaustiveness はコンパイル時に検出されない (default ケース) が、Kit 数 3-4 で管理可能。テストでカバー |
| 14 | **DI / テスタビリティ** | クロージャ注入 | A: 共有 Protocol, B: Protocol in Kit, C: なし (直呼び) | 共有モジュールなしで Protocol を置く自然な場所がない。クロージャ `(CGImage) async throws -> [TextElement]` で OCREngine を差し替え可能。abort policy (3連続失敗) のユニットテストが可能になる |
| 15 | **FastCapCore 廃止** | 廃止して各 Kit に分配 | A: 維持 (全チャネル型集約), B: リネームして維持 | Kit 間の共有概念がゼロ (全型の生産者・消費者追跡で検証済み)。廃止することで各 Kit が独立 product として成立。将来 phantom-type-coordinates で軽量共有モジュール (1ファイル20行) を追加する可能性あり |

### AX 出力スキーマ例

```json
{
  "type": "frame",
  "channel": "ax",
  "schemaVersion": 1,
  "timestamp": 1741824000.123,
  "content": {
    "role": "AXApplication",
    "subrole": null,
    "name": "Safari",
    "value": null,
    "actions": [],
    "state": { "focused": true, "enabled": true },
    "frame": { "x": 0, "y": 25, "width": 1440, "height": 875 },
    "children": [
      {
        "role": "AXWindow",
        "subrole": "AXStandardWindow",
        "name": "Apple",
        "value": null,
        "actions": ["AXRaise"],
        "state": { "focused": true, "enabled": true, "main": true, "minimized": false, "modal": false },
        "frame": { "x": 0, "y": 25, "width": 1440, "height": 875 },
        "children": [
          {
            "role": "AXTextField",
            "subrole": null,
            "name": "Address and Search",
            "value": { "string": "https://apple.com" },
            "actions": ["AXConfirm"],
            "state": { "focused": false, "enabled": true },
            "frame": { "x": 200, "y": 52, "width": 600, "height": 28 },
            "children": []
          },
          {
            "role": "AXButton",
            "subrole": null,
            "name": "Back",
            "value": null,
            "actions": ["AXPress"],
            "state": { "focused": false, "enabled": false },
            "frame": { "x": 60, "y": 52, "width": 32, "height": 28 },
            "children": []
          }
        ]
      }
    ]
  },
  "truncated": false,
  "errors": []
}
```

**シリアライズ方式:** `FrameContent.ax(AXSnapshot)` を NDJSONWriter で **custom encode して flatten** する。`content` には `AXSnapshot.root` (AXNode) を直接配置し、`truncated`/`errors` は Frame トップレベルに展開する。Codable 自動合成ではなく明示的なエンコード。

**注記:** `schemaVersion: 1` は全チャネル共通 (OCR 出力にも付与)。`state` の各フィールドは `Bool?` — `null` は属性未サポート、`false` は実際に false。window ノードのみ `main`/`minimized`/`modal` を含む。`value` は tagged union (`string`/`number`/`bool`)。`subrole == "AXSecureTextField"` の場合、`value` を `{"string": "••••••"}` にマスク。`value` が `maxValueLength` (10KB) を超える場合は truncate + suffix `…`。`frame` はグローバル座標 (points)。`name` は `AXTitle ?? AXDescription ?? text(AXTitleUIElement)` の正規化結果。

## 7. Open Questions

(全て解消済み — Exit Criteria 達成)

## 8. Design Insights (議論で得られた知見)

### Module-first アーキテクチャ

modularize-fastcapcore (PR #76) で CaptureKit/OCRKit/FastCapCore に分割した結果、FastCapCore の全型が「1つの Kit だけが生産し、fcapLib だけが消費する」パターンであることが判明。Kit 間で共有される型はゼロ。

これを踏まえ、FastCapCore を廃止して各 Kit が型を自己所有する module-first 構造に移行する。各 Kit は独立した SPM library product として公開され、消費者は必要な Kit だけ import できる:

```swift
import AXTreeKit   // → ApplicationServices のみリンク、Accessibility 権限のみ
import OCRKit      // → Vision のみリンク、権限不要 (CGImage を渡すだけ)
import CaptureKit  // → ScreenCaptureKit のみリンク、Screen Recording 権限
```

不要なフレームワークがリンクされないため、不要な権限の話自体が存在しない。

### GateKeeper 分離の効果

GateKeeper を別リポ・別プロセスに確定したことで、以下の設計制約が解消された:

- Frame を public library product にする必要がなくなった → fcapLib 内部に配置可能
- FastCapCore を維持する理由がなくなった → 各 Kit の独立性を最大化
- JSON スキーマが唯一の契約 → Swift 型の共有による密結合を回避

```text
v1.0:  fcap (AX 優先 / OCR フォールバック) ──stdout NDJSON──→ AI Agent
v2.0:  fcap (AX + OCR) ──stdout NDJSON──→ GateKeeper (別プロセス) ──→ AI Agent
```

### チャネル間の役割分担

AX 導入後、OCR の「テキスト抽出」としての価値は低下する。AX が UI 要素のテキストを正確かつ高速に提供するため、OCR テキストは同一 UI 要素に対して劣化コピーとなる。

| チャネル | v1.0 での役割 | v2.0+ での役割 |
|---------|-------------|---------------|
| **AX** | 主チャネル (UI 構造・テキスト・状態・アクション) | GateKeeper の主入力 |
| **OCR** | フォールバック (AX 権限なし時) + `--ocr-only` 互換 | AX 死角の補完 (Canvas/WebGL/画像内テキスト)。GateKeeper が重複排除 |

### OCR の独自価値 (AX にできないこと)

- **Canvas/WebGL/画像内テキスト** — AX では取得不可能
- **レンダリング検証** — AX はアプリの自己申告。OCR は実際の描画を読む
- **`boundingBox(for: Range<String.Index>)`** — word 単位の部分矩形取得が可能 (未実装、別 PR で改善候補)

### OCR recognition level の制約

- `.fast`: 英語/Latin のみ、日本語非対応。ベンチマーク結果 0 observations (ターミナル画面)
- `.accurate`: 日本語対応、word 精度の bounding box。787ms (ベンチマーク実測)
- `.accurate` の char-level boundingBox は非対応 (Range 指定しても word 全体の矩形が返る)
- level 最適化は独立したベンチマーク課題 (minimumTextHeight, recognitionLanguages, usesLanguageCorrection, 入力解像度)

### 既知の構造的リスク (CONs)

module-first で FastCapCore を廃止する際の既知リスク:

| リスク | 重さ | 対処 |
|--------|:----:|------|
| bundleID ↔ pid_t 解決が CaptureKit/AXTreeKit で重複しうる | 中 | ProcessResolver (fcapLib) が双方向解決を一元化。各 Kit は自然な IF (AX=pid_t, Capture=bundleID) を維持 |
| エラー断片化 (Kit 追加時に default ケースに落ちる) | 中 | Kit 数 3-4 で管理可能。テストでカバー |
| 将来の共有概念出現時に共有モジュール追加が必要 | 中 | phantom-type-coordinates が唯一の候補 (v1.1+)。出たら軽量モジュール追加 |
| version coupling (全 Kit が同一 semver) | 軽 | 安定 Kit なら実害なし。必要時に別パッケージ切り出し |

## 9. References

- Apple Developer Docs: `~/refs/apple-developer-docs/applicationservices/` (17 files)
- Obsidian: `notes/fcap next req.md` — 全 49 要件の詳細サマリー
- 既存仕様: `docs/requirements.md`
- Swift 6.2 concurrency: Xcode AI docs (`Swift-Concurrency-Updates.md`)
- Swift 6.2 concurrency traps: `memory/project_swift62-concurrency-traps.md`
- OCR boundingBox ベンチマーク: `Benchmarks/ocr-bbox-range.swift`
- tech-debt: `memory/project_tech-debt-post-modularize.md`

## 10. Implementation Plan

4 PR に分割。各 PR が明確な不変条件を持ち、green → green で遷移する。

```text
PR 1: refactor: module-first restructure    PR 3: feat: AXTreeKit (PR1 と並行可)
  ↓ merge                                     ↓ merge
PR 2: refactor: FrameContent enum化           │
  ↓ merge                                     │
  └──────────── both PR2 + PR3 merged ───────┘
                    ↓
PR 4: feat: AX channel integration + hardening
```

### PR 1: `refactor: module-first restructure`

**目的:** FastCapCore 廃止。各 Kit が型を自己所有。振る舞い変更ゼロ。

| 操作 | 詳細 |
|------|------|
| Frame, FrameMetadata → fcapLib | fcapLib は OCRKit を import 済み。TextElement 参照が切れない |
| TextElement → OCRKit + OCRError 新設 | Frame が fcapLib に移った後なら安全 (循環なし) |
| CaptureConfig, CaptureSource, DisplayInfo, WindowInfo, ScreenPermission, CaptureError → CaptureKit | CaptureKit 内で完結 |
| UnifiedError 新設 (fcapLib) | 各 Kit エラー → CLI 出力マッピング + exit code (0/1/2/3) |
| FastCapCore target 削除 | 空になったら削除 |
| Package.swift product 追加 | OCRKit, CaptureKit を library product に (AXTreeKit は PR 3 で target と同時追加) |
| テスト移動 | FastCapCoreTests → 各 KitTests + fcapLibTests に再配置 |

**不変条件:** 出力バイト列不変。テスト全 pass。FastCapCore 消滅。
**型移動の順序制約:** Frame → fcapLib が先 (TextElement 参照のため)。その後 TextElement → OCRKit。
**見積:** ~400-600 行 diff。機械的。

### PR 2: `refactor: FrameContent enum化`

**目的:** Frame の内部構造を enum に変更。AX 追加の準備。出力形式は不変。

```swift
// Before
struct Frame { let textContent: [TextElement]; let metadata: FrameMetadata }
// After
enum FrameContent { case ocr([TextElement]) }
struct Frame { let content: FrameContent; let metadata: FrameMetadata }
```

| 操作 | 詳細 |
|------|------|
| FrameContent enum 新設 | `.ocr` case のみ。`.ax` は PR 4 |
| Frame 構造変更 | `textContent` → `content: FrameContent` |
| CapturePipeline, NDJSONWriter, TextFormatter 更新 | switch on FrameContent |
| 全テスト更新 | Frame 生成箇所を新 API に移行 |

**不変条件:** 出力バイト列不変。テスト全 pass。`channel` フィールドはまだ追加しない。
**分離理由:** Frame 構造変更は既存テスト全体に波及。AXTreeKit と混ぜると障害切り分けが困難。
**見積:** ~200-300 行 diff。

### PR 3: `feat(axtreekit): AX tree snapshot engine`

**目的:** AXTreeKit モジュール新設。fcapLib への統合なし。

| ファイル | 内容 |
|---------|------|
| AXTreeEngine.swift | `@concurrent static func snapshot(pid:config:) async throws -> AXSnapshot`。**BFS 走査**。AXUIElement は関数内ローカル限定 (Task 境界を越えない)。`AXUIElementCopyMultipleAttributeValues` で batch fetch (IPC 往復削減) |
| AXSnapshot.swift | `struct AXSnapshot { let root: AXNode; let truncated: Bool; let errors: [String] }` Sendable, Codable |
| AXNode.swift | §AXNode 情報設計 参照。role/subrole/name/value(AXValuePayload)/actions/state(AXNodeState)/frame(AXRect?)/children。Sendable, Codable |
| AXNodeState.swift | focused/enabled/selected/expanded/main/minimized/modal — 全 `Bool?` |
| AXValuePayload.swift | `string \| number \| bool` tagged enum |
| AXRect.swift | x/y/width/height (グローバル座標 points) |
| AXTreeConfig.swift | maxDepth (20), maxElements (2000), timeout, maxValueLength (10KB) |
| AccessibilityPermission.swift | `AXIsProcessTrusted()` wrapper。protocol 化して DI 可能に |
| AXTreeError.swift | permissionDenied, treeFailed, invalidApplication (AX 走査時の pid 無効) |
| Package.swift | AXTreeKit を library product として追加 |

**不変条件:** 既存テスト全 pass。AXTreeKit 単体テスト green。
**並行:** PR 1 と並行着手可能 (モジュール間依存なし。Package.swift conflict は PR merge 時に機械的解消)。PR 2 とも並行可能。
**見積:** ~300-400 行。TDD (vertical slicing)。

### PR 4: `feat(cli): integrate AX channel`

**目的:** AXTreeKit を fcap CLI に統合。v1.0 AX 機能の完成。

| 操作 | 詳細 |
|------|------|
| FrameContent に `.ax(AXSnapshot)` case 追加 | AXSnapshot が root + truncated を保持 |
| AXPipeline 新設 | pid_t → AXTreeEngine.snapshot → Frame |
| FcapCommand 拡張 | `--ax-only`, `--ocr-only`, `--app`, `--pid` |
| ProcessResolver 新設 | bundleID ↔ pid_t **双方向解決**、フォアグラウンドアプリ取得。NSRunningApplication。fcapLib 内。ターゲット解決は channel 選択より前に完了 |
| 権限ベース自動判定 | AXIsProcessTrusted → AX、else → OCR (権限ベースのみ、実行時フォールバックなし)。OCR フォールバック時は ProcessResolver が pid→bundleID 逆変換して window filter 適用 |
| NDJSONWriter AX 対応 | `channel` フィールド追加、AXNode シリアライズ |
| TextFormatter AX 対応 | AX ノードのテキスト表現 |
| UnifiedError + exit code | 完全マッピング (0/1/2/3)。全 Kit エラー → exit code テスト |
| E2E テスト | --ax-only, --ocr-only, フォールバック, --ocr-only + 権限なし。`FCAP_AX_TCC_TESTS` でゲート |
| Hardening | 走査制限 (BFS truncation)、アプリ終了、権限なし、属性欠損正規化、maxValueLength truncation、境界値 |

**不変条件:** 既存 OCR テスト全 pass。AX E2E green。全 Discovery Flows が検証済み。exit code マッピングが完全。
**前提:** PR 2 + PR 3 の merge。
**見積:** ~500-700 行。

## Changelog

- 2026-03-24: GPT-5.4 Pro × 3 並列レビュー + 5 モデルクロスバリデーション (Round 4) の findings を反映
  - [P1] AXError → AXTreeError 改名 (ApplicationServices 同名型との衝突回避、4/5 合意)
  - [P2] secure text 判定を subrole ベースに修正 + AXNode.subrole 追加 (5/5 全会一致、セキュリティ直結)
  - [P3] value: String? → AXValuePayload enum (string|number|bool) (3/5 合意、後から変えると schema break)
  - [P4] label → name に改名 + 正規化ルール定義 (AXTitle ?? AXDescription ?? text(AXTitleUIElement))
  - [P5] AXSnapshot → NDJSON シリアライズ方式を明文化 (custom encode flatten)
  - [D2↑] 状態属性 Bool → Bool? に変更 (unsupported ≠ false、3/5 が MUST FIX に昇格)
  - [P7↑] schemaVersion: 1 を全チャネル NDJSON 出力に追加
  - [D4↑] window 状態 (main/minimized/modal) を AXNodeState に追加
  - [D1↑] geometry (frame: AXRect?) 追加 — max 2000 ノードで +127KB、GateKeeper が最適化
  - AXNode 情報設計セクション新設 (型定義 + 全設計判断の根拠)
  - AXUIElementCopyMultipleAttributeValues batch fetch を実装ノートに追加
  - AXUIElementSetMessagingTimeout は CLI 層限定 (library product で process-global 副作用回避)
  - Skip: AXState struct (flat fields で十分)、schemaVersion absence=v1 パターン (合意で昇格済み)
- 2026-03-24: 4 モデル並列レビュー (Codex o3 + GPT 5.4 + Gemini 3 Pro + Claude Opus) の findings を反映
  - [C1] CRITICAL: --pid/--app + OCR フォールバック時のターゲット解決パスなし → ProcessResolver に pid↔bundleID 双方向解決追加、ターゲット解決を channel 選択前に完了
  - [C2] CRITICAL: DFS + maxElements で sibling starvation → BFS (幅優先) に変更。AI agent にとって浅い操作可能要素が深い DOM より重要
  - [W1] AX attribute-level failure policy 追加 (root=fatal, 属性欠損=正規化, subtree=skip+errors)
  - [W2] 「Phase 1 完全互換」→「additive schema 互換」に修正
  - [W3] AXNode 状態属性追加: isEnabled, isSelected, isExpanded (agent のアクション可否判断に必須)
  - [W6] TCC テスト戦略: FCAP_AX_TCC_TESTS env var + AccessibilityPermission protocol 化 DI
  - [W7] exit code 完全マッピング追加 (0/1/2/3)
  - [W8] --ocr-only + Screen Recording 権限なしの異常系フロー追加
  - [W9] AXUIElement の Sendable 扱い修正: snapshot() 内ローカル限定、AXNode/AXSnapshot のみ Sendable
  - [W10] AXTreeConfig.maxValueLength (10KB) 追加、巨大テキスト値 truncate
  - Skip: Canvas/WebGL 損失 (意識的設計判断)、PID reuse race (実害なし)、PII v1.0 露出 (README 明記で対応)
- 2026-03-12: 3 モデル並列レビュー (Round 2) の findings を反映
  - [R2-F1] CRITICAL: AXNode/[AXNode]/AXSnapshot 不整合 → AXSnapshot 導入で全箇所統一
  - [R2-F4] AXTreeError.applicationNotFound → invalidApplication に改名 (ProcessResolver との区別)
  - [R2-F5] 複数インスタンス時の PID 選択戦略を明確化 (.first)
  - [R2-F6] DFS 走査・truncation 挙動を Trade-off #6 に追記
  - Skip: kAXSecureTextField は role (FP)、TruncationReason enum は v1.0 不要、FastCapCore 監査は実装時
- 2026-03-12: 3 モデル並列レビュー (Round 1) の findings を反映
  - [F1] CRITICAL: PR1 の AXTreeKit product 追加を PR3 に移動 (target 不在でビルド不能)
  - [F2] Task.detached 適用条件を AsyncThrowingStream producer に限定
  - [F3] ターゲット解決失敗フロー追加 (未起動・無効PID・フォアグラウンドなし)
  - [F3] bare `fcap` (フラグなし) の正常系フロー追加
  - [F4] フォールバック方針を明文化: 権限ベースのみ (v1.0)
  - [F5] AX 出力 JSON スキーマ例を追加
  - [F7] Security 制約追加: kAXSecureTextField の value マスク
  - [F8] Trade-off #8: CaptureKit は bundleID 維持、AXTreeKit が pid_t
  - [F14] snapshot() 戻り値を単一 AXNode (application root) に明確化
  - [F9] v2.0 combined フローに「参考 (v2.0)」ラベル追加
  - [F15] --combined を Out-of-scope に追加
  - [F16] PR3 を PR1 と並行可能に更新 (依存グラフ改訂)
- 2026-03-12: モジュール構造を全面改訂
  - FastCapCore 廃止、各 Kit が型を自己所有する module-first 構造に移行
  - GateKeeper 別リポ確定 → library product 不要、Frame は fcapLib に配置
  - 各 Kit を独立 library product として公開 (必要なだけ import)
  - エラー型を Kit ごとに分割、fcapLib で統合マッピング
  - Trade-offs #1〜#3 改訂、#12〜#15 追加
  - Prerequisites 全完了により §0 削除
  - Flows: エラー型名を Kit 固有に更新、v2.0 combined を別プロセスに修正
  - §10 Implementation Plan 追加: 4 PR 分割 (refactor×2 + feat×2)
