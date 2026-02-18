# fcap

Screen OCR → NDJSON stream for AI agents. Swift 6 / ScreenCaptureKit / Vision.

## Do NOT

- FastCapCore に I/O・シリアライズを追加（出力形式は CLI 層 NDJSONWriter の責務）

## Reference

### Must read（実装タスク着手前に必ず読む）

- `docs/requirements.md` — 仕様: NDJSON スキーマ、モード、エラーコード、シグナル処理、stdout 配信保証
- `docs/architecture-supplement.md` — 設計: Package 構成、Public API、CLI 層責務、テスト構成（実装後に解体）
- `docs/master-plan.md` — 実装計画: PR 依存グラフ、各 PR スコープ、設計レビュー変更

### On demand（判断に迷ったとき・レビュー時に参照）

- `docs/remarks.md` — 判断根拠: 設計判断と棄却案、調査・計測結果（随時追記）
- `docs/review-brief.md` — レビュー観点チェックリスト（レビュー用入力、仕様ではない）
- `docs/future-solution.md` — 将来構想: macOS Agent Control Stack / GateKeeper 統合パス
