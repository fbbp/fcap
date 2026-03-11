# Discovery: modularize-fastcapcore

> **Status:** Exit Criteria 達成

## 1. Context

| Item | Content |
|------|---------|
| **What** | FastCapCore (9 ファイル) を CaptureKit / OCRKit に分割し、FastCapCore を共有ドメイン型モジュールに縮小する。CLI の外部挙動は変更しない |
| **Why** | (1) 別 macOS アプリでの流用性 — OCR, Screen Capture, AX Tree を独立 import できる前提構造を作る (library product 追加は将来 2 行)。(2) AI 駆動開発との相性 — モジュール = specialist への委譲単位、SPM が依存方向をコンパイル時に強制。(3) ax-tree-channel の前提整備 — AXTreeKit を追加する構造を先に確立する |
| **Who** | Human owner (アーキテクチャ判断), AI agents (実装), fcapLib (消費者), 将来の別アプリ (消費者) |

## 2. Scope

| Category | Items |
|----------|-------|
| **In** | Package.swift ターゲット分割、ファイル移動、`CapturedImage` package 化、ScreenCapturer の Stage 2 (OCR→Frame 変換) を fcapLib に移動、テストターゲット分割、CLAUDE.md 更新 |
| **Out** | AXTreeKit 追加 (ax-tree-channel PR)、Frame enum 化 (ax-tree-channel PR)、CLI フラグ変更、出力スキーマ変更、OCREngine のアルゴリズム変更、別パッケージ抽出・library products 追加 (将来、別アプリから import する段階で 2 行追加) |
| **Ambiguous** | N/A |

## 3. Flows

### ターゲット依存グラフ (After)

```mermaid
graph TD
    FastCapCore["FastCapCore<br/>(shared domain types)"]
    CaptureKit["CaptureKit<br/>(ScreenCaptureKit wrapper)"]
    OCRKit["OCRKit<br/>(Vision OCR wrapper)"]
    fcapLib["fcapLib<br/>(CLI integration + pipeline)"]
    fcap["fcap<br/>(entry point)"]

    CaptureKit --> FastCapCore
    OCRKit --> FastCapCore
    fcapLib --> FastCapCore
    fcapLib --> CaptureKit
    fcapLib --> OCRKit
    fcap --> fcapLib
```

### ファイル配置 (After)

```
Sources/
  FastCapCore/          ← 共有ドメイン型 (5 files)
    Frame.swift           Frame, FrameMetadata, TextElement
    Errors.swift          CaptureError
    CaptureConfig.swift   CaptureConfig, CaptureSource
    Discovery.swift       DisplayInfo, WindowInfo
    ScreenPermission.swift

  CaptureKit/           ← ScreenCaptureKit wrapper (3 files)
    ScreenCapturer.swift  returns AsyncThrowingStream<CapturedImage>
    ScreenDiscovery.swift
    TerminalExclusion.swift

  OCRKit/               ← Vision OCR wrapper (1 file)
    OCREngine.swift

  fcapLib/              ← CLI integration (既存 + pipeline 追加)
    CapturePipeline.swift ← NEW: CapturedImage → OCR → Frame 変換
    FcapCommand.swift     既存 (import 先変更)
    ...                   他は変更なし

  fcap/
    FcapCLI.swift         変更なし
```

### 正常系: キャプチャ → OCR → 出力 (After)

```mermaid
sequenceDiagram
    actor Agent as AI Agent
    participant CLI as FcapCommand (fcapLib)
    participant Pipe as CapturePipeline (fcapLib)
    participant Cap as ScreenCapturer (CaptureKit)
    participant OCR as OCREngine (OCRKit)

    Agent->>CLI: fcap -n 1
    CLI->>Cap: capturedImages()
    Cap-->>Pipe: AsyncThrowingStream<CapturedImage>
    Pipe->>OCR: recognizeText(in: image)
    OCR-->>Pipe: [TextElement]
    Note over Pipe: Frame 構築 (metadata + textContent)
    Pipe-->>CLI: Frame
    CLI-->>Agent: NDJSON stdout
```

### 正常系: Discovery (After, 変更なし)

```mermaid
sequenceDiagram
    actor Agent as AI Agent
    participant CLI as FcapCommand (fcapLib)
    participant Disc as ScreenDiscovery (CaptureKit)

    Agent->>CLI: fcap -l displays
    CLI->>Disc: displays()
    Disc-->>CLI: [DisplayInfo]
    CLI-->>Agent: NDJSON stdout
```

### 異常系: OCR 連続失敗 (After, 挙動不変)

```mermaid
sequenceDiagram
    participant Pipe as CapturePipeline (fcapLib)
    participant Cap as ScreenCapturer (CaptureKit)
    participant OCR as OCREngine (OCRKit)

    Cap-->>Pipe: CapturedImage
    Pipe->>OCR: recognizeText(in: image)
    OCR--xPipe: throws
    Note over Pipe: consecutiveOCRFailures += 1
    Cap-->>Pipe: CapturedImage
    Pipe->>OCR: recognizeText(in: image)
    OCR--xPipe: throws (3回連続)
    Note over Pipe: CaptureError.ocrFailed → stream 終了
```

### 異常系: 権限なし (After, 挙動不変)

```mermaid
sequenceDiagram
    actor Agent as AI Agent
    participant CLI as FcapCommand (fcapLib)
    participant Perm as ScreenPermission (FastCapCore)

    Agent->>CLI: fcap
    CLI->>Perm: isAuthorized()
    Perm-->>CLI: false
    CLI-->>Agent: stderr error + exit 2
```

**網羅チェック:**
- [x] 全 actor のフローが描かれている (Agent, CLI, Pipeline, CaptureKit, OCRKit)
- [x] 各フローに正常系がある (キャプチャ→OCR, Discovery)
- [x] 各フローに異常系がある (OCR 連続失敗, 権限なし)
- [x] エラーハンドリング戦略が明記されている (OCR: 3連続で abort, 権限: abort)
- [x] actor 間の境界が明確 (モジュール名で区分)

## 4. Constraints

| Category | Constraint |
|----------|-----------|
| **Performance** | 変更なし。パイプライン構造は同一 (CapturedImage → OCR → Frame)。モジュール境界のオーバーヘッドは実用上無視できる見込み (支配的コストは ScreenCaptureKit/Vision の I/O)。必要なら release build で計測 |
| **Platform** | macOS 15+, Swift 6.2, ScreenCaptureKit, Vision |
| **Compatibility** | CLI 外部挙動 (出力フォーマット、exit code、フラグ) は一切変更しない。E2E テストが全パスすることで検証。**Package API は破壊的変更**: FastCapCore library product から ScreenCapturer/OCREngine 系が消えるため、`import FastCapCore` で使用していた下流は壊れる (現時点で外部消費者なし)。**挙動契約**: ScreenCapturer の Stage 2 で実装されている OCR 3 連続失敗 → `CaptureError.ocrFailed` abort ポリシーは CapturePipeline に移植し、fcapLibTests で検証する |
| **Time** | ax-tree-channel 着手前に完了。1 PR で原子的にマージ |

## 5. Dependencies

| Direction | Item | Status |
|-----------|------|--------|
| **Requires** | PR #74 (stale config cleanup) マージ | ready (マージ済み) |
| **Blocks** | ax-tree-channel (AXTreeKit を新ターゲットとして追加する前提構造) |
| **Blocks** | 将来の別アプリからの `import CaptureKit` / `import OCRKit` |
| **External** | ScreenCaptureKit, Vision, ApplicationServices | macOS 15 標準 |

## 6. Trade-offs

| # | Decision | Option A | Option B | Chosen | Rationale |
|---|----------|----------|----------|--------|-----------|
| 1 | **FastCapCore の役割** | A: 共有ドメイン型モジュールとして維持 (Frame, Errors, Config 等) | B: 新しい `FCTypes` ターゲットを作り FastCapCore 名を廃止 | A | FastCapCore は既に library product として公開済み。名前変更は下流の `import FastCapCore` を全て壊す。中身が型だけになっても名前を変える理由がない |
| 2 | **ScreenCapturer の分割方式** | A: `capturedImages()` で `AsyncThrowingStream<CapturedImage>` を返す。Stage 2 (OCR→Frame) は fcapLib に移動 | B: 現行のまま `frames()` で Frame を返す。CaptureKit が OCRKit に依存 | A | 現コードの Stage 1/Stage 2 境界がそのままモジュール境界になる。CaptureKit → OCRKit 依存を排除でき、各モジュールが独立して再利用可能。ax-tree-channel でも fcapLib が AX/OCR パイプラインを選択する設計と一致 |
| 3 | **OCRKit の独立性** | A: FastCapCore の TextElement を返す (import FastCapCore) | B: OCRKit 独自の型を定義し fcapLib で変換 | A | TextElement は `{ text, rect, confidence }` の 3 フィールド。独自型を定義しても同一構造になり変換コードが冗長。別パッケージ抽出時に独自型に切り替えれば十分 |
| 4 | **ScreenDiscovery の配置** | A: CaptureKit | B: FastCapCore に残す | A | ScreenDiscovery は SCShareableContent に依存しており ScreenCaptureKit import が必要。FastCapCore を純粋な型モジュールに保つため CaptureKit に配置 |
| 5 | **テスト分割** | A: CaptureKitTests + OCRKitTests + FastCapCoreTests (3 分割) + fcapLibTests に CapturePipeline テスト追加 | B: FastCapCoreTests をそのまま維持し import 先だけ変更 | A | モジュール境界とテスト境界を一致させる。OCREngineTests は OCRKit、LocalCaptureTests は CaptureKit、型テストは FastCapCore。CapturePipeline (OCR 3 連続失敗 abort 等の挙動契約) は fcapLibTests で検証 |
| 6 | **CapturedImage の公開範囲** | A: CaptureKit の package 型 (同一パッケージ内から可視) | B: CaptureKit の internal 型 + `capturedImages()` の返り値のみ | A | CaptureKit/OCRKit は target であり library product ではない。`package` なら同一パッケージ内の fcapLib/OCRKit から可視かつ外部 API 面を凍結しない。将来 library product 化する際に `package` → `public` に昇格すれば十分 (非破壊的変更) |
| 7 | **CapturePipeline の配置** | A: fcapLib 内の新ファイル | B: 新しい PipelineKit ターゲット | A | パイプライン組み立ては CLI 固有のオーケストレーション。再利用対象ではない。別アプリは独自のパイプラインを組む |

## 7. Open Questions

(なし — 全て解消済み)

## 8. Design Insights

### ScreenCapturer の 2 ステージ構造が鍵

現在の ScreenCapturer.frames() は内部的に 2 ステージパイプライン:
- **Stage 1** (rawStream): SCStream delegate → `AsyncThrowingStream<CapturedImage>`
- **Stage 2** (innerTask): CapturedImage → OCREngine → Frame → `AsyncThrowingStream<Frame>`

この境界が CaptureKit / OCRKit のモジュール境界とそのまま一致する。Stage 1 は CaptureKit の責務 (画面キャプチャ)、Stage 2 は fcapLib の責務 (パイプライン組み立て)。

### ax-tree-channel との整合

ax-tree-channel Discovery では「fcapLib が統合層として両方を import」と決定済み。モジュール分割後の構造:

```
fcapLib
  ├── import CaptureKit  → capturedImages()
  ├── import OCRKit      → recognizeText()
  ├── import AXTreeKit   → snapshot() (将来)
  └── CapturePipeline    → 組み立て: どのチャネルを使うか選択
```

これは ax-tree-channel の「AX 優先、OCR フォールバック」ロジックの自然な置き場所になる。

### Frame 型の将来 — FrameContent / AXNode 型所有権制約

ax-tree-channel で Frame.content が enum 化される:
```swift
enum FrameContent { case ocr([TextElement]), ax([AXNode]), combined(...) }
```

AXNode は AXTreeKit で定義される。本 PR では Frame を現状のまま維持する。ax-tree-channel Discovery で以下のいずれかを選択する:

- **(a) FrameContent を fcapLib に配置**: Frame (FastCapCore) は textContent を保持したまま、FrameContent enum は fcapLib で定義。fcapLib が CaptureKit / OCRKit / AXTreeKit を全て import して組み立てる。FastCapCore → AXTreeKit 依存を回避
- **(b) AXNode 型定義を FastCapCore に配置**: AXNode を共有ドメイン型として FastCapCore に置く。FrameContent も FastCapCore 内で完結。AXTreeKit は AXTreeEngine (実装) のみ保持

いずれの選択でも本 PR のモジュール分割は無効にならない。FastCapCore が依存グラフの底辺にある構造は両オプションで維持される。

### FastCapCore のスコープ規律

分割後の FastCapCore は**値型・エラー型・権限チェックのみ**を置く。実装ロジック (キャプチャ、OCR、走査) は配置しない。ScreenCaptureKit / Vision への依存が FastCapCore から消え、`CoreGraphics` + `Foundation` のみの軽量モジュールになる。

### CaptureKit 内部の結合制約

`ScreenCapturer` は `ScreenDiscovery.resolveDisplayID()` と `ScreenDiscovery.mapError()` (いずれも internal) を呼び出す。この 2 ファイルは CaptureKit 内で co-locate される必要がある。将来 ScreenDiscovery を別モジュールに切り出す場合はこれらを public 化する必要がある。

### 分割による複雑性の削減

現在の `ScreenCapturer.frames()` は Stage 1 (rawStream) と Stage 2 (innerTask) を単一メソッド内で管理しており、`onTermination` ハンドラの二重登録パターン (base handler → full handler への差し替え、間のレース条件への対処) が最も複雑なコードとなっている。

分割後、CaptureKit の `capturedImages()` は rawStream + SCStream ライフサイクルのみ管理する。Stage 2 (innerTask、OCR エラーカウント、frameContinuation) は CapturePipeline に移り、各モジュールの責務が単純化される。

### ScreenPermission の配置根拠

ScreenPermission を FastCapCore (CaptureKit ではなく) に置くのは、ax-tree-channel で `AXIsProcessTrusted()` による Accessibility 権限チェックが追加されることを見越している。権限ユーティリティを共有モジュールに集約することで、CaptureKit と AXTreeKit の両方から一貫したパターンでアクセスできる。
