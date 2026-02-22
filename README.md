# fcap

Screen OCR → NDJSON stream for AI agents.

A native macOS CLI that captures screen content via ScreenCaptureKit, performs OCR with Vision Framework, and streams structured text with pixel coordinates — designed as a real-time perception layer for LLM-based agents.

## Features

- **Stream-first** — Continuous NDJSON output, ready to pipe into any agent process
- **Multiple output formats** — Text (LLM-optimized), JSON (programmatic), verbose, text-only
- **Multi-source capture** — Primary display, specific display/window, or application
- **Terminal auto-exclusion** — Automatically excludes the hosting terminal from capture
- **Discovery** — List available displays and windows with IDs for targeting
- **Agent-friendly errors** — Structured error output with machine-readable codes and fix suggestions
- **Swift 6 Strict Concurrency** — All public types are `Sendable`; actor-based capture with `AsyncThrowingStream` delivery

## Requirements

- macOS 15 (Sequoia) or later
- Screen Recording permission (System Settings → Privacy & Security → Screen Recording)

## Installation

### Build from Source

```bash
git clone https://github.com/fbbp/fcap.git
cd fcap
swift build -c release
cp .build/release/fcap /usr/local/bin/
```

### Homebrew (planned)

Homebrew tap distribution is planned for a future release.

## Quick Start

```bash
# Single frame snapshot
fcap -n 1

# Continuous stream (default: 1 frame/sec)
fcap

# Stream every 5 seconds as NDJSON
fcap --every 5 --json

# List available displays
fcap -l displays

# List visible windows
fcap -l windows

# Pipe to an agent
fcap --json | your-agent-process
```

Run `fcap --help` for all options, format details, and examples.

## Output

Default format is LLM-optimized text with `[x,y]` positions. Use `--json` for programmatic consumers, `--verbose` for full bounding boxes, `--text-only` for plain text.

**Text (default):**

```
@frame seq=1 t=1715000000.123 1920x1080 cursor=73,575
[73,70] TIER 1: DAILY USE
[69,139] /plan
[73,240] /verify	0.87

```

**JSON (`--json`):**

```json
{"t":1715000000.123,"seq":1,"type":"frame","meta":{"w":1920,"h":1080,"cursor":[73,575]},"content":[{"text":"TIER 1: DAILY USE","rect":[73,70,365,44]},{"text":"/verify","rect":[73,240,121,42],"confidence":0.87}]}
```

All coordinates are integer logical pixels, top-left origin. Confidence is omitted when perfect (1.0).

## Error Handling

Errors are written to stdout in the active format, then the process exits.

| Exit Code | Meaning |
|---|---|
| 0 | Normal exit (`-n` complete, `-l` complete, SIGINT/SIGTERM) |
| 1 | Runtime error (permission denied, target not found, etc.) |
| 2 | Usage error (invalid arguments) |

## License

MIT License — see [LICENSE](./LICENSE) for details.

Copyright (c) 2025 fbbp
