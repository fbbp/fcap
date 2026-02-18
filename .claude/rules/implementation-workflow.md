# Implementation Workflow

## Scope

- **Core (PR-0〜7)**: 動作する CLI + CI パイプライン。本プロジェクトの主スコープ
- **Distribution (PR-8〜12)**: 署名・公証・universal binary・Homebrew・リリース自動化。別フェーズとして Core 完了後に着手。外部セットアップ (Developer ID 証明書, Homebrew tap リポジトリ) が前提

## PR-Driven Development

全実装は PR 単位で進行する。各 PR は独立した Plan → Review → Implement → Merge サイクルを持つ。

### サイクル

```
Master Plan (改訂済み)
  │
  ▼
PR-N Plan 作成 (Plan Mode)
  │  - スコープ: 対象ファイル・型・テスト一覧
  │  - TDD サイクル定義 (RED/GREEN/REFACTOR)
  │  - Acceptance Criteria
  │  - 依存 PR の確認
  │
  ▼
ユーザー承認 (ExitPlanMode)
  │
  ▼
実装 (Team で並行可能な場合は並行)
  │  - TDD: テスト先行
  │  - swift build + swift test green
  │  - swift-reviewer レビュー
  │
  ▼
PR 作成 → (CI あれば green 確認) → merge
  │
  ▼
次の PR-N+1 Plan へ
```

### ルール

1. **Plan 先行**: コードを書く前に必ず PR 単位の Plan を立て、ユーザー承認を得る
2. **マスタープラン参照**: 各 PR Plan は `docs/master-plan.md` と `docs/` の設計ドキュメントを参照する
3. **スコープ厳守**: Plan に定義されたファイル・型以外を変更しない。スコープ外の問題を発見した場合はメモして次 PR に回す
4. **TDD 必須**: CI テスト可能なコードは RED → GREEN → REFACTOR で進行
5. **レビュー必須**: 実装完了後に swift-reviewer (コードがある場合) を実行。Critical が出たら PR 作成前に修正
6. **並行 PR**: 依存関係がない PR は並行で Plan → 実装可能（例: PR-2 と PR-3）

### PR 依存グラフ

```
PR-0 (design docs + master plan + rules)
  │
  ▼
PR-1 (scaffold + value types)
  │
  ├──────────┐
  ▼          ▼
PR-2 (OCR)  PR-3 (NDJSONWriter)  ← 並行可能
  │          │
  ├──────────┘
  ▼
PR-4a (ScreenDiscovery)
  │
  ▼
PR-4b (ScreenCapturer)
  │
  ▼
PR-5 (CLI integration)
  │
  ▼
PR-6 (Integration/E2E tests)
  │
  ▼
PR-7 (CI finalization)
```

### PR-0: Design Foundation

PR-0 はコードを含まない。設計レビュー結果の確定 + 実装ルール定義。

含むもの:
- 設計ドキュメント改訂 (`docs/architecture-supplement.md`, `docs/remarks.md`, `docs/requirements.md`)
- マスタープラン (`docs/master-plan.md`)
- 実装ワークフロー定義 (`.claude/rules/`)

PR-0 は Plan Mode 不要（コードなし）。直接 commit → PR → merge。

### Plan の必須セクション

各 PR Plan (PR-1 以降) には以下を含める:

- **Branch**: ブランチ名
- **Issues**: 対応する GitHub Issue 番号
- **Depends on**: 依存 PR (merge 済みであること)
- **Files**: 作成・変更するファイル一覧
- **Types/APIs**: 実装する型・関数の一覧
- **TDD Cycles**: RED/GREEN ペアの具体的なテストケース
- **Acceptance Criteria**: swift build, swift test, coverage 目標
- **Out of Scope**: この PR では扱わないこと
