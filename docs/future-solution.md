macOS単体に絞って、AX API + fcapパイプライン + 共有機能を統合したエージェント制御ソリューションを詳細に設計します。

---

## 問題の本質

現在のLLMエージェントによるmacOS操作（Anthropic computer use等）は**「目の見えない人が画面を撮影して誰かに説明してもらい、言われた座標をクリックする」**に等しい。毎回スクリーンショット→VLM推論→座標クリックのループで、遅く、不正確で、トークンを浪費する。

対して人間の開発者がmacOSを操作する際は、**UIの構造を理解した上で意図ベースで操作している**。「Safariの検索バーにURLを入力」であって「座標(340, 52)をクリックしてテキストを打つ」ではない。

この差を埋めるのがAX API。macOSには既に**UIの完全なセマンティック表現が存在している**——アクセシビリティツリーとして。VoiceOverやSwitch Controlが利用しているものと同一の基盤。

---

## ソリューションアーキテクチャ全体像

```
┌─────────────────────────────────────────────────────────────────┐
│                    macOS Agent Control Stack                     │
│                                                                 │
│  ┌───────────────────────────────────────────────────────────┐  │
│  │                  Perception Layer                          │  │
│  │                                                           │  │
│  │  ┌─────────────────┐       ┌─────────────────────────┐   │  │
│  │  │  AX Channel     │       │  Visual Channel (fcap)  │   │  │
│  │  │                 │       │                         │   │  │
│  │  │  AXUIElement    │       │  ScreenCaptureKit       │   │  │
│  │  │  CreateSystemWide│      │  + Vision Framework OCR │   │  │
│  │  │  + AXObserver   │       │  + perceptual hash diff │   │  │
│  │  │                 │       │                         │   │  │
│  │  │  出力:          │       │  出力:                  │   │  │
│  │  │  UIツリー構造    │       │  画面テキスト/レイアウト  │   │  │
│  │  │  要素ロール/ラベル│      │  アイコン/色/視覚情報    │   │  │
│  │  │  利用可能アクション│     │  描画状態               │   │  │
│  │  │  要素の状態/値   │       │                         │   │  │
│  │  └────────┬────────┘       └────────────┬────────────┘   │  │
│  │           │                              │               │  │
│  │           └──────────┬───────────────────┘               │  │
│  │                      ▼                                   │  │
│  │  ┌───────────────────────────────────────────────────┐   │  │
│  │  │            GateKeeper (条件付き永続化層)            │   │  │
│  │  │                                                   │   │  │
│  │  │  AX通知 + ピクセル変化 → FLUSH                     │   │  │
│  │  │  AX通知のみ           → DEFER (UI更新待ち)         │   │  │
│  │  │  ピクセル変化のみ      → DEFER (アニメ安定待ち)      │   │  │
│  │  │  どちらもなし          → SKIP                       │   │  │
│  │  │                                                   │   │  │
│  │  │  パイプ内滞留状態:                                  │   │  │
│  │  │    axTree: AXTreeSnapshot                         │   │  │
│  │  │    ocrText: ScreenTextDocument                    │   │  │
│  │  │    merged: UnifiedScreenState                     │   │  │
│  │  └──────────────────────┬────────────────────────────┘   │  │
│  └─────────────────────────┼────────────────────────────────┘  │
│                            │ FLUSH時のみ                       │
│                            ▼                                   │
│  ┌───────────────────────────────────────────────────────────┐  │
│  │                  Cognition Layer                           │  │
│  │                                                           │  │
│  │  UnifiedScreenState → LLM向けコンパクト表現に変換          │  │
│  │                                                           │  │
│  │  ┌─────────────────────────────────────────────────────┐  │  │
│  │  │  Context Compressor                                 │  │  │
│  │  │                                                     │  │  │
│  │  │  - AXツリーのプルーニング(不可視/無関係要素除去)       │  │  │
│  │  │  - ロール+ラベルのみの簡潔表現                        │  │  │
│  │  │  - 変化差分のみ送信(前回FLUSHとのdiff)                │  │  │
│  │  │  - フォーカス周辺の詳細 + 他領域の要約               │  │  │
│  │  └─────────────────────────────────────────────────────┘  │  │
│  │                          │                                │  │
│  │                          ▼                                │  │
│  │  ┌─────────────────────────────────────────────────────┐  │  │
│  │  │  LLM (Claude Code / Claude API)                     │  │  │
│  │  │                                                     │  │  │
│  │  │  入力: コンパクトUI状態 + ユーザー指示               │  │  │
│  │  │  出力: アクション指示(構造化JSON)                    │  │  │
│  │  └─────────────────────────────────────────────────────┘  │  │
│  └──────────────────────────┬────────────────────────────────┘  │
│                             │                                   │
│                             ▼                                   │
│  ┌───────────────────────────────────────────────────────────┐  │
│  │                  Action Layer                              │  │
│  │                                                           │  │
│  │  ┌────────────────┐  ┌──────────────┐  ┌──────────────┐  │  │
│  │  │ AX Actions     │  │ CGEvent      │  │ AppleScript  │  │  │
│  │  │                │  │              │  │              │  │  │
│  │  │ AXPress        │  │ マウス移動    │  │ tell app     │  │  │
│  │  │ AXSetValue     │  │ キー入力     │  │ menu click   │  │  │
│  │  │ AXShowMenu     │  │ スクロール    │  │ keystroke    │  │  │
│  │  │ AXConfirm      │  │ ドラッグ     │  │              │  │  │
│  │  └────────────────┘  └──────────────┘  └──────────────┘  │  │
│  │                                                           │  │
│  │  優先順位: AX Actions > AppleScript > CGEvent             │  │
│  │  (セマンティック操作を優先、座標操作はフォールバック)        │  │
│  └───────────────────────────────────────────────────────────┘  │
│                                                                 │
│  ┌───────────────────────────────────────────────────────────┐  │
│  │                  Remote Layer (オプション)                  │  │
│  │                                                           │  │
│  │  SSH (リモートログイン)                                    │  │
│  │    → リモートMac上でPerception+Action Layerを実行          │  │
│  │    → 結果をJSON/NDJSONでストリーム返送                     │  │
│  │                                                           │  │
│  │  Remote Apple Events (リモートアプリケーションスクリプティング)│  │
│  │    → tell app "X" of machine "eppc://..." で直接操作       │  │
│  │                                                           │  │
│  │  Remote Management (ARD)                                  │  │
│  │    → シェルコマンド一斉実行（複数Mac制御）                  │  │
│  └───────────────────────────────────────────────────────────┘  │
└─────────────────────────────────────────────────────────────────┘
```

---

## Perception Layer 詳細設計

### AX Channel: UIのセマンティック理解

macOS AX APIが提供する情報は、VoiceOverが盲目のユーザーに伝えるものと同一。つまり**UI操作に必要十分な情報が既に構造化されている**。

**取得できる情報：**

```
AXApplication (pid: 1234, title: "Safari")
  └─ AXWindow (title: "Apple - Claude", focused: true)
       ├─ AXToolbar
       │    ├─ AXButton (title: "戻る", enabled: false)
       │    ├─ AXButton (title: "進む", enabled: false)
       │    ├─ AXTextField (role: "AXSearchField", value: "claude.ai")
       │    └─ AXButton (title: "共有")
       ├─ AXTabGroup
       │    ├─ AXRadioButton (title: "Claude", selected: true)
       │    └─ AXRadioButton (title: "GitHub", selected: false)
       └─ AXWebArea
            ├─ AXGroup (role: "AXSection")
            │    ├─ AXStaticText (value: "How can I help you today?")
            │    └─ AXTextArea (role: "AXTextArea", focused: true)
            └─ AXButton (title: "Send", enabled: true)
```

**1要素あたりの主要属性：**

| 属性 | 内容 | エージェントにとっての意味 |
|---|---|---|
| `AXRole` | 要素の種類(Button, TextField, Menu等) | 操作方法の決定 |
| `AXRoleDescription` | ロールの自然言語記述 | LLMの理解を補助 |
| `AXTitle` | 表示ラベル | 要素の識別 |
| `AXDescription` | 補足説明 | コンテキスト理解 |
| `AXValue` | 現在の値 | 状態の把握 |
| `AXEnabled` | 操作可能か | 無効な操作の事前排除 |
| `AXFocused` | フォーカスの有無 | 現在のインタラクション対象 |
| `AXPosition` / `AXSize` | 画面上の位置とサイズ | CGEventフォールバック用 |
| `AXChildren` | 子要素 | ツリー走査 |
| `AXParent` | 親要素 | コンテキスト遡行 |

**1要素に対する利用可能アクション（`AXUIElementCopyActionNames`で列挙）：**

| アクション | 対応するUI操作 |
|---|---|
| `AXPress` | クリック/タップ |
| `AXIncrement` / `AXDecrement` | スライダー/ステッパー操作 |
| `AXConfirm` | ダイアログ確認 |
| `AXCancel` | ダイアログキャンセル |
| `AXRaise` | ウィンドウを前面に |
| `AXShowMenu` | コンテキストメニュー表示 |
| `AXPick` | アイテム選択 |

**AXObserverによるイベント駆動通知：**

```swift
// 監視可能なイベント（一部）
kAXFocusedUIElementChangedNotification   // フォーカス移動
kAXValueChangedNotification              // 値の変更
kAXUIElementDestroyedNotification        // 要素の消滅
kAXWindowCreatedNotification             // 新規ウィンドウ
kAXWindowMovedNotification               // ウィンドウ移動
kAXMenuOpenedNotification                // メニュー展開
kAXSelectedTextChangedNotification       // テキスト選択変更
```

これにより**ポーリング不要でUI変化をリアルタイム検知**できる。fcapのdirty detectionがフレーム比較ベースのポーリングなのに対し、AXObserverはOSカーネルからの直接通知。

### Visual Channel (fcap): 視覚情報の補完

AXツリーだけでは足りないケースが確実に存在する：

| AXの盲点 | fcap/OCRが補完する内容 |
|---|---|
| AX未実装アプリ（Electron, ゲーム等） | 画面上の全テキストをOCRで取得 |
| 画像内テキスト（バナー、チャート） | Vision Frameworkで認識 |
| レイアウト・配色等の視覚コンテキスト | ピクセル情報から推論 |
| AXラベルが空の要素 | 視覚的外見から推測 |
| カスタム描画されたUI | OCR + 画像認識 |

**重要な比率見積もり：** 標準的なmacOSアプリ（Safari, Finder, System Settings, Terminal等）ではAXツリーだけで操作情報の90%以上が取れる。Electron系（Slack, VS Code, Discord等）でも60-70%は取れるが品質にムラがある。fcapはその残り部分のセーフティネット。

### 二重チャネルのマージ戦略

```swift
struct UnifiedScreenState {
    let timestamp: ContinuousClock.Instant
    let frontmostApp: AppIdentifier
    let focusedElement: ElementDescriptor?
    
    // AX由来
    let axTree: CompactAXTree           // プルーニング済みツリー
    let axActions: [ElementPath: [AXAction]]  // 実行可能アクション
    
    // OCR由来
    let ocrRegions: [OCRRegion]         // AXで取れなかったテキスト領域
    
    // マージ済み
    let elements: [UnifiedElement]      // AX + OCRを統合した要素リスト
}

struct UnifiedElement {
    let path: ElementPath               // AXツリー上のパス (一意識別子)
    let role: String                    // AXRole
    let label: String?                  // AXTitle ?? AXDescription ?? OCRテキスト
    let value: String?                  // AXValue
    let actions: [String]               // 利用可能アクション
    let enabled: Bool
    let focused: Bool
    let frame: CGRect                   // 画面上の位置 (CGEventフォールバック用)
    let confidence: SourceConfidence    // .axOnly, .ocrOnly, .axAndOcrMatch, .axAndOcrConflict
}
```

`confidence`フィールドが鍵。AXとOCRの両方で同じラベルが取れたら信頼度最高、片方のみなら中、矛盾があれば要注意としてLLMに伝える。

---

## GateKeeper Layer: 条件付き永続化パターンの適用

前回の思考実験で定義した3判定が、二重チャネルで精緻化される：

```swift
enum GateDecision {
    case skip       // 変化なし、何もしない
    case defer_     // 変化検知したがまだ不安定、パイプ内蓄積
    case flush      // 安定した意味的変化、LLMに送信
}

actor GateKeeper {
    private var currentState: UnifiedScreenState
    private var pendingAXEvents: [AXNotification] = []
    private var pendingVisualDiffs: [DirtyRect] = []
    private var lastFlushTime: ContinuousClock.Instant
    private var stabilityTimer: Task<Void, Never>?
    
    func onAXEvent(_ notification: AXNotification) -> GateDecision {
        pendingAXEvents.append(notification)
        
        switch notification.kind {
        case .focusedUIElementChanged:
            // フォーカス移動は即座に意味がある変化
            return evaluateFlush()
        case .valueChanged:
            // テキスト入力中の可能性 → 安定待ち
            resetStabilityTimer(delay: .milliseconds(300))
            return .defer_
        case .windowCreated, .menuOpened:
            // 新しいUI出現は即FLUSH
            return .flush
        default:
            return evaluateFlush()
        }
    }
    
    func onVisualDiff(_ dirtyRects: [DirtyRect]) -> GateDecision {
        pendingVisualDiffs.append(contentsOf: dirtyRects)
        
        if pendingAXEvents.isEmpty {
            // ピクセルだけ変わってAX通知なし = アニメーション/スクロール中
            resetStabilityTimer(delay: .milliseconds(500))
            return .defer_
        }
        
        return evaluateFlush()
    }
    
    private func evaluateFlush() -> GateDecision {
        // AX通知 + ピクセル変化の両方が揃った → 意味的変化が視覚的にも確定
        if !pendingAXEvents.isEmpty && !pendingVisualDiffs.isEmpty {
            return .flush
        }
        return .defer_
    }
}
```

**パイプ内に滞留するもの：**

| データ | 滞留条件 | flush条件 | 死亡条件 |
|---|---|---|---|
| `currentState` (統合UI状態) | 常にパイプ内に存在 | LLMからのクエリ時 | パイプ終了 |
| `pendingAXEvents` | DEFERされたAX通知 | 安定検出時にcurrentStateにマージ | flush後クリア |
| `pendingVisualDiffs` | DEFERされた画面差分 | 安定検出時にOCR実行→マージ | flush後クリア |

パイプが死んでもリカバリは容易 — 次回起動時にフルAXツリー取得 + フルスクリーンOCRで currentStateを再構築するだけ。Event Sourcingパターンで**flushされたイベントのログから中間状態も復元可能**。

---

## Cognition Layer: LLMへの効率的な状態表現

AXツリーは巨大になりうる（1ウィンドウで数百〜数千ノード）。これをそのまま全部LLMに渡すとトークンが爆発する。**LSPが全ASTではなくホバー位置の型情報だけ返すのと同じ圧縮が必要。**

### 圧縮戦略

**Level 1: 構造プルーニング**
```
除去対象:
- isAccessibilityElement == false の要素
- AXRole == "AXGroup" で子要素1つだけの中間ノード (畳み込み)
- enabled == false かつ focused == false の操作不可要素
- 画面外の要素 (AXPosition が可視領域外)
- AXRole == "AXScrollBar", "AXSplitter" 等の装飾的要素
```

**Level 2: コンテキスト適応的詳細度**
```
フォーカス要素とその兄弟: 全属性出力
フォーカス要素の親ウィンドウ内: ロール+ラベル+状態
他のウィンドウ: アプリ名+ウィンドウタイトルのみ
```

**Level 3: 差分エンコーディング**
```
前回FLUSHからの変化分のみ送信:
  + added: [新規要素]
  - removed: [消えた要素]  
  ~ changed: [変化した属性のみ]
  = unchanged: (省略)
```

### LLM向け出力フォーマット例

```
[Screen State @ 2026-02-12T18:03:00Z]
Frontmost: Safari (pid:1234)
Focused: SearchField in Toolbar of "Claude" window

Window "Claude" {
  Toolbar {
    [Button "←" disabled]
    [Button "→" disabled]  
    [SearchField "claude.ai" FOCUSED] ← actions: press, setValue
    [Button "共有"]
  }
  TabGroup {
    [Tab "Claude" selected]
    [Tab "GitHub"]
  }
  WebArea {
    [Text "How can I help you today?"]
    [TextArea "" FOCUSED] ← actions: press, setValue
    [Button "Send" enabled] ← actions: press
  }
}

Background: Terminal (2 windows), Finder (1 window)
```

これで1ウィンドウの状態が**約200-400トークン**に収まる。生のAXツリーダンプだと5,000-10,000トークンになるものが1/20以下。

---

## Action Layer: 3段階フォールバック

LLMの出力（アクション指示）を実際のUI操作に変換する層。信頼度の高い方法から順に試行する。

### Tier 1: AX Action（セマンティック操作）

```swift
// LLMの指示: {"action": "press", "target": "Button:Send"}
let element = findElement(byPath: "Button:Send")
AXUIElementPerformAction(element, kAXPressAction as CFString)
```

**利点：** 座標に依存しない。ウィンドウ位置やスケーリングに影響されない。操作対象が確実。
**制約：** AXActionが定義されていない操作（3本指スワイプ等）は不可。

### Tier 2: AppleScript / System Events

```swift
// LLMの指示: {"action": "menuClick", "app": "Safari", "menu": ["ファイル", "新規ウィンドウ"]}
let script = """
tell application "System Events"
    tell process "Safari"
        click menu item "新規ウィンドウ" of menu "ファイル" of menu bar 1
    end tell
end tell
"""
NSAppleScript(source: script)?.executeAndReturnError(nil)
```

**利点：** メニュー操作、キーボードショートカット、アプリ間連携に強い。
**制約：** System Eventsの許可が必要。実行速度がやや遅い。

### Tier 3: CGEvent（座標操作、フォールバック）

```swift
// LLMの指示: {"action": "click", "position": {"x": 340, "y": 52}}
// (AXElementのframeから座標を取得して使用)
let point = element.frame.center  // AXから座標取得
let event = CGEvent(mouseEventSource: nil, mouseType: .leftMouseDown, 
                    mouseCursorPosition: point, mouseButton: .left)
event?.post(tap: .cghidEventTap)
```

**利点：** あらゆる操作が可能。AXもAppleScriptも効かないカスタムUIに対応。
**制約：** 座標依存。ウィンドウ移動/リサイズで壊れる。ただしAXから座標を取得しているので「純粋なpixelベース推測」よりは遥かに正確。

### フォールバックチェーン

```
LLMアクション指示
    ↓
Tier 1: AX Actionで実行試行
    ↓ 失敗 (AXError or アクション未定義)
Tier 2: AppleScriptで実行試行
    ↓ 失敗 (タイムアウト or エラー)
Tier 3: AX座標 + CGEventで実行
    ↓ 失敗
エラーをLLMにフィードバック → 代替アクション再提案
```

---

## Remote Layer: 複数Mac制御

スクリーンショットにあった共有設定が活きる場面。

### SSH経由アーキテクチャ（リモートログイン）

```
[Mac A: エージェント実行]                [Mac B: 操作対象]
                                        (washinoMacBook-Air.local)
Claude Code                              
    │                                    
    ▼                                    
Agent Control Stack (ローカル)            
    │                                    
    │  SSH tunnel                        
    ├─────────────────────────────────→  Agent Control Stack (リモート)
    │  stdin: アクション指示(JSON)         │
    │  stdout: UI状態(NDJSON stream)      │
    │                                    AX API → macOS UI
    │                                    fcap → 画面キャプチャ
```

Tailscaleで既に繋がっている環境なら、SSHトンネルは即座に確立可能。リモートMac上でPerception+Action Layerをデーモンとして動かし、NDJSONストリームで状態を返す構成。

### Remote Apple Events経由（リモートアプリケーションスクリプティング）

```applescript
-- Mac AからMac BのSafariを直接操作
tell application "Safari" of machine "eppc://washinoMacBook-Air.local"
    make new document with properties {URL: "https://claude.ai"}
end tell

-- Mac BのSystem Eventsを直接操作
tell application "System Events" of machine "eppc://washinoMacBook-Air.local"
    tell process "Finder"
        click menu item "新規Finderウィンドウ" of menu "ファイル" of menu bar 1
    end tell
end tell
```

**SSH vs Remote Apple Eventsの使い分け：**

| 観点 | SSH | Remote Apple Events |
|---|---|---|
| AXツリー取得 | ✅ (リモートでスクリプト実行) | ❌ (AppleScript経由では不可) |
| アプリ操作 | ✅ (任意コマンド) | ✅ (tell文で直接) |
| レイテンシ | 中 (プロセス起動コスト) | 低 (直接RPC) |
| ストリーミング | ✅ (stdout pipe) | ❌ (リクエスト/レスポンス) |
| セキュリティ | 鍵認証 | Apple IDベース |

結論としては**Perception層はSSH経由、軽量なAction実行はRemote Apple Events経由**のハイブリッドが最適。

---

## fcapとの統合ポイント

### 現在のfcap

```
ScreenCaptureKit → フレーム → dirty detection → Vision OCR → NDJSON stdout
```

### 統合後のfcap（仮称: fcap v2 or macagent）

```
                ┌─ AXChannel ─→ AXTreeSnapshot ──┐
macOS UI ───────┤                                  ├→ GateKeeper → UnifiedState → NDJSON stdout
                └─ fcap core ─→ ScreenTextDoc ────┘
```

fcapの既存コードベースの価値：
- **ScreenCaptureKitの統合**（SCStreamOutput, CMSampleBuffer処理）
- **Vision Framework OCR**（VNRecognizeTextRequest パイプライン）
- **dirty detection**（perceptual hash, ピクセルdiff）
- **NDJSON stdout出力**（Claude Codeパイプ接続）
- **差分検出ロジック**（temporal coalescing）

これらは**そのまま Visual Channelとして再利用**できる。AX Channelを追加する形で拡張するのが最も効率的。

### Claude Codeとの接続

```bash
# 現在のfcapの使い方
fcap --monitor --diff | claude -p "画面を監視して"

# 統合後
macagent --monitor | claude -p "macOS操作を補助して"
# stdout: {"type":"state","ax":{...},"ocr":{...},"actions":[...]}
# stdin: {"action":"press","target":"Button:Send"}
```

双方向パイプにすれば、Claude Codeが状態を受信→アクション指示を返す→実行→次の状態を受信、のループが回る。

---

## 実装優先順位

| 順序 | タスク | 依存 | 見積もり |
|---|---|---|---|
| 1 | AXツリーダンプCLI (Swift) | なし | 1-2日 |
| 2 | AXObserverイベント監視 | #1 | 1日 |
| 3 | AX Action実行 (press, setValue) | #1 | 1日 |
| 4 | fcapのVisual ChannelとAX Channelのマージ | #1-3 + 既存fcap | 2-3日 |
| 5 | GateKeeper (SKIP/DEFER/FLUSH) | #4 | 2日 |
| 6 | Context Compressor (トークン圧縮) | #4 | 1-2日 |
| 7 | Claude Code双方向パイプ接続 | #5, #6 | 1-2日 |
| 8 | Remote Layer (SSH + RAE) | #7 | 2-3日 |

**Phase 1（#1-3）だけで最小限の検証が可能。** AXツリーが取れるか、アクションが効くか、どの程度の情報が得られるかが分かれば、残りは設計の肉付け。

---

## 既存のcomputer useとの比較まとめ

| 観点 | Anthropic computer use | Route B (AX + fcap) |
|---|---|---|
| UI理解 | スクリーンショット → VLM推論 | AXツリー (構造化データ) |
| 操作精度 | 座標推定 (ずれる) | 要素名指定 (確定的) |
| 1サイクルのトークン消費 | 数千 (画像エンコード) | 200-400 (テキストのみ) |
| 1サイクルのレイテンシ | 数秒 (VLM推論) | ミリ秒 (AXクエリ) |
| 変化検出 | 毎回スクショ比較 | AXObserver (イベント駆動) |
| 操作不可要素の検知 | 不可 (見た目で判断) | `enabled == false` で即判定 |
| 非可視状態の把握 | 不可 | AXValue, AXSelected等 |
| Electron/ゲーム対応 | 可 (ピクセルベース) | 弱い → fcap OCRで補完 |
| ネットワーク越し | 不可 | SSH/Remote Apple Events |

**一言で：** computer useが「目だけで操作するVLMエージェント」なら、Route Bは「目（fcap）と構造理解（AX）の両方を持つマルチモーダルエージェント」。IDEでいえばgrep正規表現 vs LSP + grep。