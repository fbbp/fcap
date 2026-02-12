# _base - Reference Snippets

このディレクトリは各スタックテンプレート作成時の参照用。
直接使用せず、各スタックにコピーして使う。

## ファイル

- `lefthook-snippet.yml` - lefthook設定の共通パーツ

## 使い方

新しいスタックテンプレートを作成する場合:

1. 既存スタック（typescript-node等）をコピー
2. このディレクトリのスニペットを参考に調整
3. README.md を更新

## 共通ツール（全スタック必須）

```bash
brew install lefthook
brew install gitleaks
```
