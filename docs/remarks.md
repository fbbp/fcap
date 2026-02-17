# Remarks

## 設計判断

### デフォルト continuous の採用

fcap のデフォルト動作は連続ストリーム。`-n <count>` で枚数制限、`-n 1` がスナップショット相当。

棄却案:
- デフォルト snapshot + `--monitor` で連続: 最も頻繁なユースケース（パイプライン）にフラグが必要になる
- `--once` / `--monitor` 排他フラグ: 同時指定時のエラーハンドリングが必要
- サブコマンド (`fcap capture --once`): Phase 1 には過剰

採用理由:
- コアバリューが「NDJSON stream」— ストリームがプロダクトそのもの
- `fcap | agent-process` がフラグなしで成立
- `-n` は `--once`/`--monitor` より表現力が高い（`-n 10` でテスト用途）
- Unix 先例: tcpdump, top, vmstat 等のモニタリングツールは continuous がデフォルト

### stdout 行バッファリングと SIGPIPE

パイプラインツールとして必須の2つのランタイム設定を `run()` 冒頭で行う。

#### setlinebuf(stdout)

根拠:
- Swift の `print()` は stdout がパイプ接続時にフルバッファ（~4KB）になる。C 言語の stdio と同じ挙動
- fcap の主要ユースケースは `fcap | agent-process`。フルバッファでは数フレーム分が溜まるまで下流にデータが届かない
- `setlinebuf(stdout)` で行バッファに切り替えれば、`print()` の改行ごとに flush される
- `fflush(stdout)` を毎行呼ぶ方法もあるが、`setlinebuf` は一度の設定で済み、書き忘れリスクがない

棄却案:
- `fflush(stdout)` を毎 `print()` 後に呼ぶ: 呼び忘れバグのリスク。Discovery 出力やエラー出力にも漏れなく入れる必要がある
- `FileHandle.standardOutput.write()` + flush: print() より煩雑。ArgumentParser との相性も不明

#### signal(SIGPIPE, SIG_IGN)

根拠:
- `fcap | head -n 5` のように下流が先に終了すると、次の `print()` で SIGPIPE が発生
- Swift (および C) のデフォルト SIGPIPE ハンドラはプロセスを即座に終了する（exit code 141）
- パイプライン途中の即死は partial JSON line を残す可能性がある
- `SIG_IGN` で無視すると、`print()` が write エラーを返す（または黙って失敗する）。`for await` ループの次のイテレーションで自然に終了
- Unix 先例: curl, jq 等のパイプラインツールは SIGPIPE を無視するのが一般的

棄却案:
- SIGPIPE をトラップしてカスタムハンドラで graceful exit: 過剰。`SIG_IGN` + write 失敗の自然終了で十分

### フラグ優先順位

Discovery (`-l`) > Capture (`-n` / default continuous)。矛盾するフラグの同時指定はエラーにせず、高優先のものだけ適用。AI エージェントがプログラム的に呼ぶ前提では、エラーで止まるよりサイレントに動く方が実用的。

### `--every` の採用（`--fps` の棄却）

フレーム間隔の指定に `--every <seconds>` (Int) を採用。`--fps` を棄却。

棄却理由:
- FPS は高頻度域 (30, 60) では直感的だが、fcap の実用域 (1回/秒〜1回/数秒) では破綻
- `--fps 0.5` (2秒に1回) は Float 必須で直感的でない
- Float のバリデーション（NaN, Infinity, 負数, 精度）が煩雑

採用理由:
- `fcap --every 2` は英語としてそのまま読める（"capture every 2 seconds"）
- 整数だけで全実用域をカバー（1秒〜60秒+）
- ScreenCaptureKit への変換が素直: `CMTime(value: Int64(every), timescale: 1)`
- Unix 先例: `watch -n 2`, `ping -i 2`

Core と CLI の分離:
- FastCapCore: `frameInterval: TimeInterval` (Double) — プログラム的に sub-second 対応可能
- CLI: `--every: Int` — ユーザー向けに整数制約。最低 1 秒

### FrameMetadata 全フィールド出力

requirements.md の JSON スキーマに `scale`, `windowID`, `windowTitle`, `bundleID`, `cursor` を追加。

判断根拠:
- 全フィールドの取得コストがゼロ（ScreenCaptureKit が既に提供）
- 1 FPS では帯域が問題にならない（数十バイト/フレーム増）
- AI エージェントはコンテキストが多いほど良い
- `cursorPosition` は特に重要: fcap は画像を出力しないため、カーソル位置を伝える唯一の手段
- optional フィールドは key ごと省略（null ではなく key absent）が NDJSON 慣習

### captureOnce() の削除

`ScreenCapturer.captureOnce() async throws -> Frame` を Public API から削除。

根拠:
- `frames().prefix(1)` で意味的に同一の操作が可能
- captureOnce() は内部的に frames() を 1 回消費するだけの convenience method であり、独自のロジックを持たない
- API 表面積を減らすことで、actor の public interface がシンプルになる
- CLI 側では `-n 1` が single-frame 取得であり、captureOnce() は CLI から直接呼ばれない

棄却案:
- convenience method として残す: GateKeeper adapter が `captureOnce()` を使う可能性があるが、`frames().prefix(1)` で代替可能であり、API 重複のコストに見合わない

### NDJSONWriter の責務分離

Frame → NDJSON 変換は FastCapCore ではなく CLI 層の NDJSONWriter に集約。

根拠:
- FastCapCore の設計原則 "No I/O" の精神: Core は出力形式に関与しない
- GateKeeper adapter は Frame → ChangeEvent 変換であり NDJSON 不要
- JSON フィールド略称 ("t", "w", "h") はプレゼンテーション判断でありドメインロジックではない
- NDJSONWriter に集約することで出力スキーマの全判断が一箇所に収まる

棄却案:
- Frame.toNDJSON() を Core に定義: No I/O 原則違反
- CLI 層で Frame の extension: 定義の所在が不透明、コードリーディング困難

### streamFailed の Error → String 変換

`CaptureError.streamFailed` の associated value を `underlying: Error` から `description: String` に変更。

根拠:
- `Error` プロトコルは Swift 6 で `Sendable` に準拠しているが、具体的な Error 型が `Sendable` でない場合がある（NSError のサブクラス等）
- actor 境界を越えてエラーを伝播する際、`Sendable` でない `Error` は Swift 6 strict concurrency で警告/エラーになる
- `localizedDescription` を String で保持すれば、Sendable 安全性が保証される
- NDJSONWriter が必要とするのは `description` 文字列のみであり、Error 型の情報（型判定、再 throw）は不要

棄却案:
- `any Error & Sendable` で型制約: ScreenCaptureKit のエラー型が Sendable 準拠しているか未検証。制約が厳しすぎる可能性
- `@unchecked Sendable`: 安全性の保証を放棄。Swift 6 の設計思想に反する

### ScreenPermission の Bool 簡素化

`ScreenPermission.check() -> PermissionStatus` (3値: authorized/denied/notDetermined) を `isAuthorized() -> Bool` に簡素化。

根拠:
- `CGPreflightScreenCaptureAccess()` は Bool を返す。denied と notDetermined を区別する API が macOS に存在しない
- CLI の対応は両ケースとも同一（JSON エラー出力 + `fix` フィールドで System Settings への誘導）
- 3値 enum は API として嘘になる（実装側で区別できない値を型に含めるべきでない）

### fcapLib 中間ターゲットの導入

NDJSONWriter のテストのため、executable target (`fcap`) と library target (`fcapLib`) を分離する。

問題:
- Swift Package Manager では executable target の `@testable import` が不安定（Swift 5.9+ で制約あり）
- NDJSONWriter は fcap の出力スキーマ全判断を担うため、高いテストカバレッジが必要

採用構造:
- `fcapLib`: FcapCommand, NDJSONWriter を含む library target。`@testable import fcapLib` でテスト可能
- `fcap`: Main.swift のみのエントリポイント。fcapLib に依存
- `fcapLibTests`: NDJSONWriter の全出力パターン、エラー JSON 出力のテスト

棄却案:
- NDJSONWriter を FastCapCore に移動: "No I/O" 原則に違反。Core は出力形式を知るべきでない
- `@testable import fcap` で直接テスト: SPM の制約上、CI で不安定になるリスク

## 調査・計測

### Vision Framework OCR ベンチマーク

- `.accurate` モード（日本語含む）: ~300ms/frame
- `.fast` モード（英語等限定言語）: ~70ms/frame
- 日本語は `.fast` モード未対応のため `.accurate` 必須

含意:
- デフォルト 1 秒間隔で 700ms の余裕（.accurate 前提）
- 2 FPS (500ms間隔) は可能だがバッファ圧高め
- 5 FPS (200ms間隔) は .accurate モードでは物理的に持続不可能
- 英語 .fast モード (70ms) なら理論上 ~14 FPS 可能だが Phase 1 スコープ外

### テスト戦略の判断

Phase 1 は protocol 抽象化なし、境界テストで CI カバレッジを確保する。

根拠:
- ScreenCaptureKit は GitHub Actions macOS runners で動かない（`kTCCServiceScreenCapture` が system-level TCC.db に必要、SIP 保護下）
- OSS 先例: alt-tab-macos は CI で build のみ、nonstrict-hq/ScreenCaptureKit-Recording-example は CI workflow なし
- Vision Framework (`VNRecognizeTextRequest`) は headless で動作する（ocrit, seeV, textract 等の CLI ツールが実証）
- `ScreenCapturer` 内部は直線パイプライン（SCK コールバック → OCR → Frame 構築）で分岐がほぼなく、mock で得られるテスト価値が低い

棄却案:
- Protocol 抽象化（`ScreenCaptureProviding`）: Phase 1 の ScreenCapturer は薄いため protocol witness のボイラープレートだけ増える。Phase 2 で入力ソース差し替え時に導入しても遅くない

### AsyncStream のバッファリングポリシー

`ScreenCapturer.frames()` が返す `AsyncStream<Frame>` に `.bufferingNewest(1)` を採用。

根拠:
- ScreenCaptureKit は `minimumFrameInterval` に従いフレームを生成するが、OCR 処理（~300ms）がフレーム間隔を超える場合がある（将来の sub-second 対応時に顕著）
- デフォルト `.unbounded` ではフレームがキューに蓄積し、メモリが膨張する
- `.bufferingNewest(1)` は最新フレームのみ保持。OCR が遅延しても常に最新の画面状態を処理する
- Phase 1 の 1秒間隔では OCR (300ms) < interval (1000ms) なのでバッファに溜まることはないが、防御的に設定

棄却案:
- `.unbounded`: メモリ膨張リスク。バックプレッシャー管理が別途必要
- `.bufferingOldest(N)`: 古いフレームを優先する意味がない。リアルタイムモニタリングでは最新が重要

### ストリーム中 OCR 失敗のリカバリ

continuous/count モードでフレーム単位の OCR 失敗が発生した場合、そのフレームをスキップして続行する。

根拠:
- Vision Framework の OCR 失敗は一時的な場合が多い（画面遷移中のブランクフレーム等）
- AI エージェントにとって 1 フレーム欠落は許容可能（次フレームで復帰）
- seq 番号のギャップで消費者がスキップを検知可能
- 3 連続失敗で fatal にすることで、恒久的な問題（Vision Framework クラッシュ等）は検出

棄却案:
- 即座に fatal: 一時的な失敗でストリーム全体が停止。パイプライン用途では過剰
- 無制限にスキップ: 恒久的な問題を隠蔽。消費者が気づかないまま空のストリームになる

### 座標系の判断

NDJSON 出力の `rect` / `cursor` は左上原点 (top-left origin, y=0 が画面上端)。

根拠:
- Vision Framework は左下原点 (y=0 が画面下端) を返す
- 画面座標の慣習 (Web/UI/ScreenCaptureKit) は左上原点
- macOS 15+ では `observation.boundingBox.toImageCoordinates(imageSize, origin: .upperLeft)` で自動変換可能（WWDC24 session 10163）
- 変換は Core 層で行う（NDJSONWriter に任せると GateKeeper adapter でも同じ変換が必要になり DRY 違反）

### カーソル画像の OCR 汚染

ScreenCaptureKit の `capturesCursor = true` によりカーソルがピクセルデータに含まれるため、Vision OCR がカーソル形状をテキストとして誤認識する可能性がある。

判断: Phase 1 では許容。

根拠:
- カーソル位置は `meta.cursor` で出力されるため、消費者が `content[].rect` との位置照合でフィルタ可能
- `capturesCursor = false` にすると、カーソル位置情報の取得手段が ScreenCaptureKit の delegate callback のみとなり、フレームとの同期が複雑化
- 実際の OCR 汚染頻度は低い（カーソルは小さく、テキスト領域と重なるケースは限定的）

将来対応:
- 汚染が問題になった場合、`capturesCursor` を CaptureConfig のオプションとして公開し、消費者が選択可能にする

### --app 複数ウィンドウの判断

`--app <bundleID>` は display-level フィルタ (`SCContentFilter(display:includingApplications:exceptingWindows:)`) を使用。該当アプリの全ウィンドウが画面上の位置でコンポジットされた 1 枚の画像としてキャプチャされる。

根拠:
- WWDC22 session 10155: 「adding the Safari and Keynote apps to the filter ensures that the audio and video output from all the windows and soundtracks from these two apps are included in the output」
- 子ウィンドウ・ポップアップも自動包含。フィルタ更新不要
- 対して `init(desktopIndependentWindow:)` は 1 ウィンドウのみ（子ウィンドウなし）
- OCR 用途では「画面に見えている全テキスト」が重要であり、最前面 1 枚に限定する理由がない

注意: audio キャプチャは app 全体で動作する（1 ウィンドウ除外すると当該 app の audio 全体が除外される）。Phase 1 では audio 不使用だが、将来の audio 対応時に留意。

## 検証項目

- [ ] 3 画面環境（ProMotion 含む）での `minimumFrameInterval` 動作確認
- [ ] .accurate モードでの OCR レイテンシ計測（複数ハードウェア）
- [ ] テキスト密度が高い画面での OCR レイテンシ変動

## 将来構想

### フレームタイミングの前提

fcap の想定間隔 (1-5秒) は全ディスプレイのリフレッシュレートより十分低い。DisplayLink による明示的な vsync 管理は不要で、ScreenCaptureKit の `minimumFrameInterval` に委譲する。

前提: ScreenCaptureKit の実装が ProMotion 可変レートおよび複数ディスプレイ環境で信頼できること。

### パイプライン処理

現在の設計は逐次処理（capture → OCR → output → capture ...）。パイプライン化（capture と OCR の並行実行）で `frameInterval < OCR時間` が成立する可能性あり。

実現には:
- TaskGroup で OCR ワーカーを並列化
- フレーム順序保証（リオーダーバッファ）
- バックプレッシャー管理（frameInterval < OCR時間でフレームキュー溢れ対策）

Phase 1 では不要。Core の `TimeInterval` (Double) が sub-second 間隔を許容するため、API 変更なしで将来対応可能。

### Protocol 抽象化 (Phase 2 候補)

Phase 2 で入力ソース差し替え（stdin, ファイル等）が必要になった際、ScreenCaptureKit を protocol で抽象化する。

参考実装: [steipete/Peekaboo](https://github.com/steipete/Peekaboo) — macOS CLI で ScreenCaptureKit を protocol wrapper パターンで抽象化し、headless daemon モードを実現している。

### Audio キャプチャ (将来)

ScreenCaptureKit は `SCStreamConfiguration.capturesAudio = true` で app-level audio キャプチャに対応。`--app` フィルタ使用時、audio は当該 app の全ウィンドウから取得される（1 ウィンドウ単位の audio 分離は不可）。Phase 1 では audio 不使用。将来 audio 対応する際は `SCContentFilter` の `exceptingWindows` が audio 全体に影響する点に注意。

### GateKeeper 統合

FastCapCore の Frame → GateKeeper の ChangeEvent 変換は adapter 層の責任。詳細は docs/future-solution.md を参照。

## ドキュメント方針

### CLAUDE.md の設計基準

CLAUDE.md に入れるもの: **Claude が推論不可能かつ毎セッション必要な情報のみ**。

- 負の制約（やるな）: コードから「意図的に無い」と推論できない。Frame に toJSON() が無い事実は「まだ実装してない」と区別不能
- ビルドコマンド、言語、フレームワーク: Package.swift / import 文から推論可能 → 不要
- アーキテクチャ構造: コードから推論可能 → 不要
- ドキュメント参照: `.claude/skills/` でオンデマンド → CLAUDE.md に置かない

### ドキュメント配置

| ファイル | 読み込みタイミング | 内容 |
|---------|-------------------|------|
| CLAUDE.md | 毎セッション自動 | 負の制約のみ（~30トークン） |
| .claude/skills/ | `/spec`, `/remarks`, `/vision` で手動 | docs/ への参照 |
| docs/requirements.md | /spec 経由 | fcap 仕様 |
| docs/remarks.md | /remarks 経由 | 設計判断・調査メモ（本ファイル） |
| docs/future-solution.md | /vision 経由 | macOS Agent Control Stack 設計 |
| docs/architecture-supplement.md | /spec 経由 | アーキテクチャ骨格（実装後に解体） |
