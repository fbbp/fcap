# TypeScript + Bun Stack

Bun + TypeScript プロジェクト用のテンプレート。

## 含まれるもの

- **lefthook** - Git hooks管理
- **Biome** - Linter + Formatter
- **TypeScript** - 型チェック
- **Bun Test** - テストランナー（Bun built-in）
- **gitleaks** - シークレット検出

## セットアップ

### 1. 前提ツールのインストール

```bash
brew install lefthook
brew install gitleaks
```

※ Bun は別途インストール済みの前提

### 2. テンプレートをコピー

```bash
cp -r templates/stacks/typescript-bun/* ./
```

### 3. 依存関係のインストール

```bash
bun install
```

これにより `lefthook install` も自動実行される（prepare スクリプト）。

### 4. 動作確認

```bash
# Lint
bun run lint

# Format
bun run format

# Type check
bun run typecheck

# Test
bun test
```

## Git Hooks

### pre-commit
- gitleaks（シークレット検出）
- biome check（lint + format、自動修正）

### pre-push
- tsc --noEmit（型チェック）
- bun test（テスト）

## Node.js との違い

| 項目 | Node.js | Bun |
|------|---------|-----|
| パッケージマネージャー | npm | bun |
| テストランナー | vitest | bun test (built-in) |
| TypeScript実行 | tsx/ts-node | ネイティブ対応 |
| 設定ファイル | - | bunfig.toml |

## カスタマイズ

### Biome ルールの調整

`biome.json` を編集（typescript-node と同じ）

### Bun 設定

`bunfig.toml` を編集:

```toml
[test]
coverage = true  # カバレッジ有効化
```

## ディレクトリ構成（推奨）

```
.
├── src/           # ソースコード
├── tests/         # テストファイル
├── dist/          # ビルド出力（gitignore）
├── biome.json
├── bunfig.toml
├── lefthook.yml
├── package.json
└── tsconfig.json
```
