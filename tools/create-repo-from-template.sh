#!/usr/bin/env bash
# Purpose: dev-template ベースで新規リポジトリを作成
# Usage: create-repo-from-template.sh <repo-name> [--workspace <dir>] [--owner <owner>] [--public]
set -Eeuo pipefail

### ===== ログ =====
GRN='\033[0;32m'; YLW='\033[0;33m'; RED='\033[0;31m'; NC='\033[0m'
info(){ echo -e "${GRN}▶ $*${NC}"; }
warn(){ echo -e "${YLW}⚠ $*${NC}"; }
die(){ echo -e "${RED}✖ $*${NC}" >&2; exit 1; }

### ===== 前提条件チェック =====
command -v gh >/dev/null || die "gh (GitHub CLI) が必要です"
command -v git >/dev/null || die "git が必要です"
command -v tar >/dev/null || die "tar が必要です"
gh auth status >/dev/null 2>&1 || die "gh auth login を実行してください"

### ===== デフォルト値 =====
WORKSPACE="${HOME}/workspace"
OWNER="fbbp"
TEMPLATE_REPO="fbbp/dev-template"
VISIBILITY="private"

### ===== 引数解析 =====
REPO_NAME=""
POSITIONAL_ARGS=()

while [[ $# -gt 0 ]]; do
  case $1 in
    --workspace)
      WORKSPACE="$2"
      shift 2
      ;;
    --owner)
      OWNER="$2"
      shift 2
      ;;
    --public)
      VISIBILITY="public"
      shift
      ;;
    -h|--help)
      echo "Usage: $0 <repo-name> [options]"
      echo ""
      echo "Arguments:"
      echo "  repo-name    作成するリポジトリ名"
      echo ""
      echo "Options:"
      echo "  --workspace <dir>  作成先ディレクトリ (default: ~/workspace)"
      echo "  --owner <owner>    GitHub owner (default: fbbp)"
      echo "  --public           Public リポジトリとして作成 (default: private)"
      echo ""
      echo "Examples:"
      echo "  $0 my-service              # Private リポジトリ作成"
      echo "  $0 my-service --public     # Public リポジトリ作成"
      exit 0
      ;;
    -*)
      die "不明なオプション: $1"
      ;;
    *)
      POSITIONAL_ARGS+=("$1")
      shift
      ;;
  esac
done

# 位置引数を処理
if [[ ${#POSITIONAL_ARGS[@]} -ge 1 ]]; then
  REPO_NAME="${POSITIONAL_ARGS[0]}"
fi
if [[ ${#POSITIONAL_ARGS[@]} -ge 2 ]]; then
  die "引数が多すぎます: ${POSITIONAL_ARGS[1]}"
fi

[[ -z "$REPO_NAME" ]] && die "Usage: $0 <repo-name> [options]"

### ===== 変数設定 =====
TARGET_DIR="${WORKSPACE}/${REPO_NAME}"
REMOTE_REPO="${OWNER}/${REPO_NAME}"

### ===== 安全チェック =====
info "安全チェック..."

# ローカルディレクトリの存在確認
if [[ -d "$TARGET_DIR" ]]; then
  die "ディレクトリが既に存在します: ${TARGET_DIR}"
fi

# リモートリポジトリの存在確認
if gh repo view "$REMOTE_REPO" >/dev/null 2>&1; then
  die "リモートリポジトリが既に存在します: ${REMOTE_REPO}"
fi

### ===== テンプレート取得 =====
info "テンプレート取得: ${TEMPLATE_REPO}"

TEMP_TARBALL=$(mktemp)
trap 'rm -f "$TEMP_TARBALL"' EXIT

gh api "repos/${TEMPLATE_REPO}/tarball/main" > "$TEMP_TARBALL" || die "テンプレートの取得に失敗"

### ===== ディレクトリ作成・展開 =====
info "ディレクトリ作成: ${TARGET_DIR}"
mkdir -p "$TARGET_DIR"

info "テンプレート展開..."
tar -xzf "$TEMP_TARBALL" -C "$TARGET_DIR" --strip-components=1 || die "展開に失敗"

### ===== Git初期化 =====
info "Git初期化..."
cd "$TARGET_DIR"
rm -rf .git  # テンプレートの.gitがあれば削除
git init -b main
git add -A
git commit -m "chore: initial commit from dev-template"

### ===== GitHubリポジトリ作成 =====
info "GitHubリポジトリ作成: ${REMOTE_REPO} (${VISIBILITY})"
gh repo create "$REMOTE_REPO" --"${VISIBILITY}" --source=. --push || die "リポジトリ作成に失敗"

### ===== 完了 =====
echo ""
info "=== 完了 ==="
echo "  ローカル: ${TARGET_DIR}"
echo "  リモート: https://github.com/${REMOTE_REPO}"
echo ""
echo "次のステップ:"
echo "  cd ${TARGET_DIR}"
echo "  gh issue create  # タスク作成"
