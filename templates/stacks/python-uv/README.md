# Python + uv Stack

Python + uv プロジェクト用のテンプレート。

## 含まれるもの

- **lefthook** - Git hooks管理
- **Ruff** - Linter + Formatter（Rust製、超高速）
- **MyPy** - 型チェック
- **pytest** - テストランナー
- **gitleaks** - シークレット検出

## セットアップ

### 1. 前提ツールのインストール

```bash
brew install lefthook
brew install gitleaks
brew install uv
```

### 2. テンプレートをコピー

```bash
cp -r templates/stacks/python-uv/* ./
```

### 3. プロジェクト初期化

```bash
# 仮想環境作成 + 依存インストール
uv sync --dev

# lefthook インストール
lefthook install
```

### 4. 動作確認

```bash
# Lint
uv run ruff check .

# Format
uv run ruff format .

# Type check
uv run mypy .

# Test
uv run pytest
```

## Git Hooks

### pre-commit
- gitleaks（シークレット検出）
- ruff check --fix（lint、自動修正）
- ruff format（フォーマット）

**実行順序**: gitleaks → ruff check → ruff format（piped: true）

### pre-push
- pytest（テスト）
- mypy（型チェック）

## Ruff ルール（Strict設定）

有効化されているルールセット:

- **E/W** - pycodestyle
- **F** - Pyflakes
- **I** - isort（import sorting）
- **B** - flake8-bugbear
- **C4** - flake8-comprehensions
- **UP** - pyupgrade
- **ARG** - unused arguments
- **SIM** - simplify
- **TCH** - type-checking imports
- **PTH** - pathlib
- **ERA** - commented code
- **PL** - pylint
- **RUF** - ruff-specific

## カスタマイズ

### ルールの緩和

`pyproject.toml` の `[tool.ruff.lint]` を編集:

```toml
[tool.ruff.lint]
ignore = [
    "E501",    # 既存
    "ARG001",  # unused first argument (追加)
]
```

### Python バージョン変更

```toml
[project]
requires-python = ">=3.11"

[tool.ruff]
target-version = "py311"

[tool.mypy]
python_version = "3.11"
```

## ディレクトリ構成（推奨）

```
.
├── src/
│   └── my_project/    # ソースコード
│       └── __init__.py
├── tests/             # テストファイル
│   └── test_*.py
├── .venv/             # 仮想環境（gitignore）
├── lefthook.yml
├── pyproject.toml
└── uv.lock            # ロックファイル
```

## uv コマンドチートシート

```bash
# 依存追加
uv add requests

# 開発依存追加
uv add --dev pytest-cov

# 依存削除
uv remove requests

# 仮想環境でコマンド実行
uv run python script.py

# 同期（lock → install）
uv sync
```
