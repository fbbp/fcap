# Implementation Workflow

## Status

- **Core (PR-0〜7)**: 完了。CLI + E2E テスト + 出力フォーマット最適化まで merge 済み
- **Distribution (#6)**: 未着手。署名・公証・universal binary・Homebrew・リリース自動化。外部セットアップ (Developer ID 証明書, Homebrew tap リポジトリ) が前提

## Planning

**EnterPlanMode は使わない。** ツール制限 (Edit, Write, Bash, Task が使用不可) がチーム協調設計と噛み合わない。Discovery ベースの会話内計画を採用する。

判断根拠: PR #43 (`e5884cb`)

1. Discovery Protocol で要件・制約を確定
2. 会話内で段階的にユーザー承認を得る
3. Plan ファイルを `plans/` に保存
4. 承認後に実装着手

## PR-Driven Development

全実装は PR 単位。各 PR は独立した Plan → Review → Implement → Merge サイクルを持つ。

### サイクル

```
PR-N Plan 作成 (チーム協調 or leader 直接)
  │  - スコープ: 対象ファイル・型・テスト一覧
  │  - TDD サイクル定義 (RED/GREEN/REFACTOR)
  │  - Acceptance Criteria
  │  - レビュー (Claude + OpenCode 並行)
  │
  ▼
ユーザー承認 (会話内) → plans/ にファイル保存
  │
  ▼
実装 (Team で並行可能な場合は並行)
  │  - TDD: テスト先行
  │  - swift build + swift test green
  │
  ▼
PR 作成 → (CI あれば green 確認) → merge
```

### ルール

1. **Plan 先行**: コードを書く前に必ず PR 単位の Plan を立て、ユーザー承認を得る
2. **ドキュメント参照**: 各 PR Plan は `docs/` の設計ドキュメントを参照する
3. **スコープ厳守**: Plan に定義されたファイル・型以外を変更しない。スコープ外の問題はメモして次 PR に回す
4. **TDD 必須**: CI テスト可能なコードは RED → GREEN → REFACTOR で進行
5. **レビュー必須**: 実装完了後にレビュー。Critical は PR 作成前に修正
6. **並行 PR**: 依存関係がない PR は並行で Plan → 実装可能

### Plan の必須セクション

- **Branch**: ブランチ名
- **Issues**: 対応する GitHub Issue 番号
- **Depends on**: 依存 PR (merge 済みであること)
- **Files**: 作成・変更するファイル一覧
- **Types/APIs**: 実装する型・関数の一覧
- **TDD Cycles**: RED/GREEN ペアの具体的なテストケース
- **Acceptance Criteria**: swift build, swift test, coverage 目標
- **Out of Scope**: この PR では扱わないこと
