# fcap

Screen OCR → NDJSON stream for AI agents. Swift 6 / ScreenCaptureKit / Vision.

## Quick Start

```
FCAP_TCC_TESTS=1 swift test   # TCC 付き（Screen Recording 権限 + 実ディスプレイ必要）
```

## Package Structure

| Target | Role |
|--------|------|
| `FastCapCore` | ドメイン層 — キャプチャ・OCR・ディスカバリ。I/O なし |
| `fcapLib` | CLI 層 — ArgumentParser, NDJSONWriter, TextFormatter |
| `fcap` | エントリポイント (`Main.swift` のみ) |

## Reference

- `docs/requirements.md` — 仕様: NDJSON スキーマ、モード、エラーコード、シグナル処理、stdout 配信保証
- `docs/review-brief.md` — レビュー観点チェックリスト

### Archived (Obsidian `notes/fcap-*.md`)

Core 実装完了に伴い Obsidian に移動。git history にも残存。

- `fcap-architecture-supplement` — 設計: Package 構成、Public API、CLI 層責務、テスト構成
- `fcap-master-plan` — 実装計画: PR 依存グラフ、各 PR スコープ
- `fcap-remarks` — 判断根拠: 設計判断と棄却案、調査・計測結果
- `fcap-future-solution` — 将来構想: macOS Agent Control Stack / GateKeeper 統合パス
