# Development Template

新規プロジェクト開発のテンプレートリポジトリ。
CLAUDE.md に定義されたワークフローと GitHub Issues + Projects V2 によるタスク管理システムを提供。

## 特徴

- **Git + GitHub ワークフロー**: 仕様書はGit、タスクはGitHub Issues
- **GitHub Flow**: シンプルなブランチ戦略
- **TDD サイクル統合**: RED/GREEN/REFACTOR フェーズ定義
- **CLAUDE.md ワークフロー統合**: AIエージェント連携開発

## クイックスタート

### 1. 新規プロジェクトの作成

```bash
# テンプレートから新規プロジェクト作成
./tools/create-repo-from-template.sh my-service

# または手動で作成
cp -r ~/workspace/dev-template ~/workspace/my-new-project
cd ~/workspace/my-new-project
rm -rf .git
git init
git add .
git commit -m "Initial commit from dev-template"
```

### 2. 依存ツールのインストール

```bash
# macOS
brew install gh jq

# バージョン確認
gh --version     # GitHub CLI
jq --version     # JSON processor
```

### 3. GitHub CLI 認証

```bash
gh auth login
```

## 使い方

### 開発フロー

```
1. 調査: cerebras-summarist で現状把握
2. 計画: /plan コマンドで要件・設計・タスク計画
3. 承認: ユーザー確認後に実装開始
4. 実装: /orchestrate feature または /tdd
5. レビュー: code-reviewer + security-reviewer
6. マージ: Squash merge でクリーンな履歴
```

### GitHub Issues でのタスク管理

```bash
# Issue 作成
gh issue create --title "feat: ユーザー認証機能" --body "説明" --label "P1-high"

# Issue 一覧
gh issue list

# ブランチ作成
git switch -c feat/42-user-auth main

# PR 作成（Issue 自動リンク）
gh pr create --title "feat(auth): add JWT validation" --body "Closes #42"
```

### エージェント連携

| エージェント | 用途 |
|-------------|------|
| cerebras-summarist | コードベース調査（必須） |
| planner | 実装計画策定 |
| architect | システム設計 |
| tdd-guide | TDDサイクル実行 |
| code-reviewer | コードレビュー |
| security-reviewer | セキュリティ分析 |

詳細は [CLAUDE.md](./CLAUDE.md) を参照。

## ディレクトリ構造

```
my-new-project/
├── CLAUDE.md                          # 開発原則・ワークフロー定義
├── README.md                          # このファイル
├── LICENSE                            # MIT License
├── .gitignore                         # Git 除外パターン
│
├── tools/                             # 自動化スクリプト
│   └── create-repo-from-template.sh   # 新規リポジトリ作成
│
├── .github/                           # GitHub 設定
│   ├── pull_request_template.md       # PR テンプレート
│   └── workflows/                     # GitHub Actions
│
├── .moon/                             # Moon 設定（オプション）
│   ├── workspace.yml
│   ├── toolchain.yml
│   └── tasks.yml
│
├── templates/                         # 各種テンプレート
│   └── stacks/                        # 言語別スタック
│
└── .kiro/specs/                       # 仕様書
    └── <NNNN>-<domain>-<slug>/
        ├── requirements.md            # 要件定義
        └── design.md                  # 詳細設計
```

## 成果物管理方針

| 対象 | 管理場所 | 理由 |
|------|----------|------|
| 要件定義 | Git (`.kiro/specs/`) | バージョン管理 |
| 詳細設計 | Git (`.kiro/specs/`) | コードと同居 |
| タスク定義 | GitHub Issue | 状態管理と一体化 |
| タスク状態 | GitHub Projects V2 | PRマージで自動クローズ |

## カスタマイズ

### Moon プロジェクト追加（オプション）

`.moon/workspace.yml` でプロジェクトを登録:

```yaml
projects:
  - 'apps/*'
  - 'packages/*'
```

### ツールチェーン設定

`.moon/toolchain.yml` で言語/ランタイムを設定:

```yaml
node:
  version: '20.0.0'
  packageManager: 'npm'
```

## トラブルシューティング

### GitHub CLI が動作しない

```bash
# 認証状態確認
gh auth status

# 再認証
gh auth login
```

### Issue/PR の自動リンクが効かない

PR 本文に以下のキーワードを含める:
- `Closes #XXX`
- `Fixes #XXX`
- `Resolves #XXX`

## ライセンス

MIT License - [LICENSE](./LICENSE) を参照

## 参考資料

- [CLAUDE.md](./CLAUDE.md) - 開発原則とワークフロー
- [GitHub CLI Documentation](https://cli.github.com/manual/)
- [GitHub Flow](https://docs.github.com/en/get-started/quickstart/github-flow)
