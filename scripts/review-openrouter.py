#!/usr/bin/env python3
"""Send fcap design docs to OpenRouter (minimax/minimax-m2.5) for review."""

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

REVIEW_BRIEF = "review-brief.md"


def load_doc(filename: str) -> str:
    path = DOCS_DIR / filename
    if not path.exists():
        print(f"Error: {path} not found", file=sys.stderr)
        sys.exit(1)
    return path.read_text(encoding="utf-8")


def build_prompt() -> str:
    brief = load_doc(REVIEW_BRIEF)

    parts = [brief, "\n---\n"]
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
                    "あなたは macOS / Swift / ScreenCaptureKit / Vision Framework に精通した"
                    "シニアソフトウェアアーキテクトです。"
                    "レビューブリーフの指示に厳密に従い、指定フォーマットで回答してください。"
                ),
            },
            {
                "role": "user",
                "content": prompt,
            },
        ],
        "temperature": 0.3,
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
