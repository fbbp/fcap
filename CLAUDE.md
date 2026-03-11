# fcap

Screen understanding for AI agents. macOS CLI — Swift 6.2 / ScreenCaptureKit / Vision / Accessibility API.

## Build & Test

```
swift build
swift test                     # 通常テスト (TCC 不要)
FCAP_TCC_TESTS=1 swift test   # TCC 付き (Screen Recording 権限 + 実ディスプレイ必要)
```

## Package Structure

| Target | Role |
|--------|------|
| `FastCapCore` | ドメイン層 — キャプチャ・OCR・ディスカバリ。I/O なし |
| `fcapLib` | CLI 層 — ArgumentParser, NDJSONWriter, TextFormatter |
| `fcap` | エントリポイント (`FcapCLI.swift` のみ) |

## Reference

- `docs/requirements.md` — 仕様 (NDJSON スキーマ、モード、エラーコード、シグナル処理)
- `docs/discovery-*.md` — Discovery Records (M-scale タスクの設計決定)

### Decision History (Obsidian `$OBSIDIAN_VAULT/notes/fcap-*.md`)

- `fcap-remarks` — 設計判断と棄却案、調査・計測結果
- `fcap-architecture-supplement` — Package 構成、Public API、CLI 層責務、テスト構成
- `fcap-master-plan` — 実装計画、PR 依存グラフ
- `fcap-future-solution` — macOS Agent Control Stack / GateKeeper 統合パス
