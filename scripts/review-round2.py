#!/usr/bin/env python3
"""Round 2: Ask M2.5 to find NEW issues beyond all known findings."""

import json
import os
import sys
import urllib.request
from pathlib import Path

OPENROUTER_URL = "https://openrouter.ai/api/v1/chat/completions"
MODEL = "minimax/minimax-m2.5"

DOCS_DIR = Path(__file__).resolve().parent.parent / "docs"

DOC_FILES = [
    ("requirements.md", "仕様 (what)"),
    ("architecture-supplement.md", "設計 (how)"),
    ("remarks.md", "判断根拠 (why)"),
]

KNOWN_FINDINGS = """\
以下は Round 1 レビューおよびメタレビューで既に特定済みの全 findings です。
これらは全て既知であり、Round 2 のスコープ外です。絶対に繰り返さないでください。

## Round 1 findings（既知・スコープ外）

- [C1] @testable import fcap — executable target は SPM で @testable import 不可
- [C2] ScreenCapturer.init(config:) throws が同期だが SCShareableContent 取得は async
- [C3] Discovery モード (-l displays/-l windows) の ScreenDiscovery throw が uncaught
- [H1] captureOnce() と frames().prefix(1) の意味的重複
- [H2] NDJSONWriter.serializeError() / serializeInternalError() のシグネチャ未定義
- [H3] Discovery 出力 JSON スキーマ (-l displays/-l windows) が requirements.md に未定義
- [H4] confidence の小数精度未定義
- [M1] streamFailed(underlying: Error) の any Error が Sendable でない
- [M2] stop() が SCStream.stopCapture() の throws を握りつぶしている
- [M3] JSONEncoder の key ordering 不定問題
- [M4] content 空配列の出力仕様未定義
- [M5] underlying.localizedDescription の改行除去は JSONEncoder が自動エスケープするので不要
- [L1] 座標変換の責務位置（Core vs 消費者）
- [L2] --app 複数ウィンドウ時の windowID/windowTitle メタデータ
- [L3] --every 最大値制限
- [L4] SIGINT/SIGTERM graceful stop の詳細
- [Q1] Frame.timestamp 精度
- [Q2] NDJSONWriter の FastCapCore 配置案
- [Q3] CaptureConfig の validate メソッド

## メタレビュー追加 findings（既知・スコープ外）

- [X1] CaptureConfig が var フィールドで定義されている（Sendable struct は let のみであるべき）
- [X2] --display / --window / --app の同時指定時の排他性・優先順位が未定義
- [X3] autoExcludeTerminal の実現方法（fcap を実行しているターミナルの window ID 特定方法）が未定義
- [X4] CI (GitHub Actions headless macOS) での Vision Framework 動作の具体的検証が未実施
"""

ROUND2_BRIEF = """\
# fcap Round 2 Review — 未発見の問題探索

## 背景

fcap は macOS CLI（Swift 6 / ScreenCaptureKit / Vision）で画面 OCR → NDJSON ストリームを出力するツール。
Round 1 のガイド付きレビューとメタレビューで計 22 件の findings が特定済み（後述の「既知 findings」参照）。

## あなたのタスク

添付 3 ドキュメント（requirements.md, architecture-supplement.md, remarks.md）を精読し、
**既知 findings に含まれない新規の問題・矛盾・欠落**のみを報告してください。

### 探索のヒント（ただしこれに限定しないこと）

- Swift 6 Strict Concurrency の暗黙の制約（actor reentrancy, AsyncStream のバックプレッシャー等）
- ScreenCaptureKit API の実際の制約（ドキュメント記載 vs 実動作の乖離）
- NDJSON ストリームとしての robustness（パーサー側の edge case）
- Homebrew tap / codesign / notarize のパイプライン上の落とし穴
- Swift Package Manager の制約（Package.swift 定義 vs 意図の不整合）
- フレームワーク間の相互作用（ScreenCaptureKit × Vision × ArgumentParser）
- 性能特性（メモリ、CPU、レイテンシ）のボトルネック
- macOS 15 固有の制約や非推奨 API

### 禁止事項

- 既知 findings の繰り返し（後述リスト参照）
- review-brief.md のチェックポイントの再回答
- 曖昧な「〜かもしれない」だけの指摘（具体的な根拠を示すこと）

## 出力フォーマット

```
## Critical（実装をブロックする新規問題）
- [N-C1] ...

## High（実装前に解決すべき新規問題）
- [N-H1] ...

## Medium（実装中に対応可能な新規問題）
- [N-M1] ...

## Low（将来対応で十分な新規問題）
- [N-L1] ...
```

各項目に必ず:
1. 問題の具体的な説明
2. 該当するドキュメントの箇所（セクション番号 or コード片）
3. 影響範囲
4. 推奨する対応策

findings がゼロの場合は「新規 findings なし」と回答してください。
"""


def load_doc(filename: str) -> str:
    path = DOCS_DIR / filename
    if not path.exists():
        print(f"Error: {path} not found", file=sys.stderr)
        sys.exit(1)
    return path.read_text(encoding="utf-8")


def build_prompt() -> str:
    parts = [ROUND2_BRIEF, "\n---\n", KNOWN_FINDINGS, "\n---\n"]
    for filename, label in DOC_FILES:
        content = load_doc(filename)
        parts.append(f"\n# 添付: {filename} — {label}\n\n{content}\n\n---\n")
    return "".join(parts)


def main() -> None:
    api_key = os.environ.get("OPEN_ROUTER_API_KEY", "")
    if not api_key:
        print("Error: OPEN_ROUTER_API_KEY not set", file=sys.stderr)
        sys.exit(1)

    prompt = build_prompt()
    token_estimate = len(prompt) // 3
    print(f"Model: {MODEL}", file=sys.stderr)
    print(f"Prompt size: {len(prompt):,} chars (~{token_estimate:,} tokens est.)", file=sys.stderr)
    print("Sending request...", file=sys.stderr)

    payload = {
        "model": MODEL,
        "messages": [
            {
                "role": "system",
                "content": (
                    "あなたは macOS / Swift 6 / ScreenCaptureKit / Vision Framework に精通した"
                    "シニアソフトウェアアーキテクトです。"
                    "既知の findings を絶対に繰り返さず、新規の問題のみを報告してください。"
                    "各指摘には具体的な根拠（API ドキュメント、Swift 言語仕様、フレームワーク制約）を示してください。"
                ),
            },
            {
                "role": "user",
                "content": prompt,
            },
        ],
        "temperature": 0.4,
        "max_tokens": 16384,
    }

    body = json.dumps(payload, ensure_ascii=False).encode("utf-8")

    req = urllib.request.Request(
        OPENROUTER_URL,
        data=body,
        headers={
            "Content-Type": "application/json",
            "Authorization": f"Bearer {api_key}",
            "HTTP-Referer": "https://github.com/user/fcap",
        },
        method="POST",
    )

    try:
        with urllib.request.urlopen(req, timeout=300) as resp:
            result = json.loads(resp.read().decode("utf-8"))
    except urllib.error.HTTPError as e:
        error_body = e.read().decode("utf-8", errors="replace")
        print(f"HTTP {e.code}: {error_body}", file=sys.stderr)
        sys.exit(1)
    except urllib.error.URLError as e:
        print(f"Connection error: {e.reason}", file=sys.stderr)
        sys.exit(1)

    choice = result.get("choices", [{}])[0]
    message = choice.get("message", {})
    content = message.get("content", "")

    usage = result.get("usage", {})
    prompt_tokens = usage.get("prompt_tokens", "?")
    completion_tokens = usage.get("completion_tokens", "?")
    total_tokens = usage.get("total_tokens", "?")

    print(
        f"\nTokens: prompt={prompt_tokens}, completion={completion_tokens}, total={total_tokens}",
        file=sys.stderr,
    )
    print(f"Finish reason: {choice.get('finish_reason', '?')}", file=sys.stderr)
    print("---", file=sys.stderr)

    print(content)


if __name__ == "__main__":
    main()
