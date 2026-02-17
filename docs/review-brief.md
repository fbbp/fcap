# fcap Review Brief

## 概要

fcap は macOS CLI ツール（Swift 6 / ScreenCaptureKit / Vision Framework）。画面を OCR して NDJSON ストリームを stdout に出力する。AI エージェントのパイプライン入力ソース。

レビュー対象は以下 3 ファイル（本ファイルの後に全文添付）:

1. **requirements.md** — 仕様の正（what）
2. **architecture-supplement.md** — 実装設計図（how）。requirements.md 前提
3. **remarks.md** — 設計判断の根拠と棄却案（why）

## レビュー観点

### 1. requirements ↔ architecture の整合性

requirements.md で定義した仕様が architecture-supplement.md の設計に漏れなく反映されているか。

チェックポイント:
- Section 4 の JSON スキーマの全フィールドが `Frame` / `FrameMetadata` / `TextElement` 型に対応しているか
- Section 5 の全モード（continuous, count-limited, discovery）が `FcapCommand` で実装されているか
- Section 6.1 の全エラーコード 7 種が `CaptureError` enum + CLI catch-all でカバーされているか
- Section 3.1 の `--app` 挙動（`SCContentFilter(display:includingApplications:...)` で全ウィンドウ）が `CaptureSource.application` の注記と一致しているか
- Section 7.1 のテスト戦略が architecture のテスト構成セクションと一致しているか
- 座標系（top-left origin）の仕様が API コメントと NDJSONWriter 責務に正しく反映されているか

### 2. Public API 設計の妥当性

FastCapCore の Public API が Swift 6 Strict Concurrency で正しく動作するか。

チェックポイント:
- `Frame`, `FrameMetadata`, `TextElement`, `CaptureConfig` は全て `Sendable` 準拠。`let` フィールドのみで構成されているか
- `CaptureError` は `Error & Sendable`。`.streamFailed(underlying: Error)` の `Error` は `Sendable` でない — `any Error` を associated value に持つ場合の Swift 6 concurrency 警告は出ないか
- `ScreenCapturer` が `actor` である前提で、`frames() -> AsyncStream<Frame>` の返り値を actor 外から安全に消費できるか
- `init(config:) throws` vs `init(config:) async throws` — `SCShareableContent` の取得は async。init で取得するなら `async throws` が必要ではないか
- `stop()` のシグネチャ — actor メソッドなので暗黙的に async。`SCStream.stopCapture()` は `throws` だが、stop で throw すべきか
- `captureOnce() async throws -> Frame` と `frames().prefix(1)` の意味的重複。両方必要か

### 3. テスト構成の実現可能性

architecture-supplement.md のテスト構成が Swift Package Manager の制約下で実現できるか。

チェックポイント:
- `@testable import fcap` — Swift PM で executable target を test target から `@testable import` できるか。Swift 5.9+ では `executableTarget` の `@testable import` は制限がある場合がある
- 代替案: NDJSONWriter を別の internal library target に分離する方が確実ではないか（例: `target(name: "fcapLib", dependencies: ["FastCapCore"])` + `executableTarget(name: "fcap", dependencies: ["fcapLib", ...])` + `testTarget(name: "fcapLibTests", dependencies: ["fcapLib"])`）
- `recognizeText(in:)` が `ScreenCapturer` actor の `internal` メソッドとして定義されている。`@testable import FastCapCore` で actor の internal メソッドにアクセスできるか。actor isolation の観点で呼び出し側に `await` が必要になるが、テストで問題ないか
- OCR テスト用の合成画像フィクスチャ — Vision Framework は CI (headless macOS) で本当に動くか。remarks.md に根拠あり（ocrit, seeV, textract の実績）だが、GitHub Actions の特定 macOS バージョンでの動作は未検証

### 4. エラーハンドリングフローの漏れ

エラーが発生してから JSON 出力 + exit(1) に至るまでの全パスに漏れがないか。

チェックポイント:
- `ScreenCapturer.init(config:) throws` が `CaptureError` を throw した場合、`FcapCommand.run()` の現在の catch ブロックはキャプチャループ内のみ。init の throw はどこで catch されるか（ArgumentParser のデフォルトエラーハンドリングに落ちる可能性）
- Discovery モード (`-l displays` / `-l windows`) で `ScreenDiscovery.displays()` が throw した場合の catch が存在しない
- `NDJSONWriter.serializeError()` / `serializeInternalError()` が架空のメソッド名。実際のシグネチャを定義すべきか
- `stream_failed` の `underlying.localizedDescription` に改行が含まれる場合の NDJSON 破壊。NDJSONWriter の責務に「改行除去」と書いてあるが、具体的な処理（`replacingOccurrences(of: "\n", with: " ")`）は十分か。JSON エンコーダが自動的にエスケープする場合は不要ではないか
- mid-stream エラー: フレーム N 行出力後にエラーが発生した場合、stdout バッファに未 flush のフレームデータが残る可能性。`print()` は行単位で flush されるか、それとも明示的な `fflush(stdout)` が必要か

### 5. NDJSONWriter の設計

出力スキーマの全判断が NDJSONWriter に集約されているか。

チェックポイント:
- `Frame.timestamp: Date` → `"t": Double` の変換で `Date.timeIntervalSince1970` を使うと仮定。精度は十分か（Double の有効桁数 15-16 桁、Unix timestamp はミリ秒精度で 13 桁なので問題ないはず）
- JSON エンコーディング方式: `JSONEncoder` vs 手書き文字列連結。`JSONEncoder` は key ordering が不定（Swift の Dictionary）。NDJSON の安定したフィールド順序が必要なら `JSONEncoder` では不十分。手書きの方が制御可能だが保守性が下がる
- `content` 配列が空の場合（OCR でテキストが検出されなかったフレーム）の出力: `"content": []` か、key ごと省略か。requirements.md に明記がない
- Discovery 結果 (`DisplayInfo`, `WindowInfo`) の JSON スキーマが requirements.md に定義されていない。`-l displays` / `-l windows` の出力フォーマットは未定義

### 6. 設計判断の妥当性（remarks.md）

remarks.md に記載された棄却案と採用理由が論理的に整合しているか。

チェックポイント:
- テスト戦略で「protocol 抽象化なし」を採択した根拠は十分か。Phase 2 で導入する際の手戻りコストの見積もりは適切か
- 座標変換を Core 層で行う判断。NDJSONWriter の責務に「座標変換済みをそのまま出力」と書いてあるが、将来 GateKeeper adapter が別の座標系を必要とした場合、Core が top-left に固定していると adapter 側で再変換が必要になる。Core は Vision のまま（bottom-left）で保持し、消費者が変換する方が柔軟ではないか
- `--app` で全ウィンドウキャプチャの判断。requirements.md の `meta.windowID` / `meta.windowTitle` は単一値。複数ウィンドウがコンポジットされた場合、どのウィンドウの情報を出力するのか未定義

### 7. 仕様の欠落・曖昧性

requirements.md に明記されていない事項。

チェックポイント:
- SIGINT/SIGTERM のハンドリング詳細。graceful stop とは何か（現フレームの OCR を完了してから停止？ 即座に停止？）
- Discovery モード (`-l displays` / `-l windows`) の出力 JSON スキーマが未定義
- `--display`, `--window`, `--app` の同時指定時の挙動。排他なのか優先順位があるのか
- `--every` の最大値制限。最低 1 秒とあるが上限は？
- `autoExcludeTerminal` の挙動詳細。`fcap` を実行しているターミナルの window ID をどう特定するか
- `confidence` の値域。Vision Framework は 0.0-1.0 を返すが、NDJSON 出力で小数点以下何桁まで出すか

## レビュー結果のフォーマット

以下の形式で回答してください:

```
## Critical（実装をブロックする問題）
- [C1] ...

## High（実装前に解決すべき問題）
- [H1] ...

## Medium（実装中に対応可能）
- [M1] ...

## Low（将来対応で十分）
- [L1] ...

## 質問（判断に必要な追加情報）
- [Q1] ...
```
