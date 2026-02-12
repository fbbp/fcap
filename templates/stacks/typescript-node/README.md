# TypeScript + Node.js Stack

Node.js + TypeScript プロジェクト用のテンプレート。

## 含まれるもの

- **lefthook** - Git hooks管理
- **Biome** - Linter + Formatter
- **TypeScript** - 型チェック
- **Vitest** - テストランナー
- **gitleaks** - シークレット検出

## セットアップ

### 1. 前提ツールのインストール

```bash
brew install lefthook
brew install gitleaks
```

### 2. テンプレートをコピー

```bash
cp -r templates/stacks/typescript-node/* ./
```

### 3. 依存関係のインストール

```bash
npm install
```

これにより `lefthook install` も自動実行される（prepare スクリプト）。

### 4. 動作確認

```bash
# Lint
npm run lint

# Format
npm run format

# Type check
npm run typecheck

# Test
npm test
```

## Git Hooks

### pre-commit
- gitleaks（シークレット検出）
- biome check（lint + format、自動修正）

### pre-push
- tsc --noEmit（型チェック）
- npm test（テスト）

## カスタマイズ

### Biome ルールの調整

`biome.json` を編集:

```json
{
  "linter": {
    "rules": {
      "suspicious": {
        "noExplicitAny": "warn"  // error → warn に緩和
      }
    }
  }
}
```

### テストフレームワークの変更

Vitest → Jest に変更する場合:

1. `package.json` の devDependencies を変更
2. `npm run test` スクリプトを変更
3. `lefthook.yml` の test コマンドを変更

## ディレクトリ構成（推奨）

```
.
├── src/           # ソースコード
├── tests/         # テストファイル
├── dist/          # ビルド出力（gitignore）
├── biome.json
├── lefthook.yml
├── package.json
└── tsconfig.json
```
