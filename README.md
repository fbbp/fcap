# fcap

Screen OCR → NDJSON stream for AI agents.

A native macOS CLI that captures screen content via ScreenCaptureKit, performs OCR with Vision Framework, and streams structured text with pixel coordinates — designed as a real-time perception layer for LLM-based agents.

## Features

- **Stream-first** — Continuous NDJSON output, ready to pipe into any agent process
- **Multiple output formats** — Text (LLM-optimized), JSON (programmatic), verbose, text-only
- **Multi-source capture** — Primary display, specific display/window, or application
- **Terminal auto-exclusion** — Automatically excludes the hosting terminal from capture
- **Discovery** — List available displays and windows with IDs for targeting
- **Agent-friendly errors** — Structured error output with machine-readable codes and human-readable fix suggestions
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
```

The binary is placed at `.build/release/fcap`. Copy it to a directory in your `$PATH`:

```bash
cp .build/release/fcap /usr/local/bin/
```

### Homebrew (planned)

Homebrew tap distribution with universal binary (arm64 + x86_64), code signed and notarized, is planned for a future release.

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

## CLI Reference

```
USAGE: fcap [--display <id>] [--window <id>] [--app <bundle-id>]
            [-l <displays|windows>] [-n <count>] [-e <seconds>]
            [--json] [--verbose] [--text-only] [--all]
```

### Capture Target

| Option | Description |
|---|---|
| *(default)* | Primary display |
| `--display <id>` | Specific display by ID |
| `--window <id>` | Specific window by ID |
| `--app <bundle-id>` | Application by bundle identifier |

When multiple target options are specified, priority is `--app` > `--window` > `--display` (silent, no error).

### Discovery

| Option | Description |
|---|---|
| `-l displays` / `--list displays` | List available displays and exit |
| `-l windows` / `--list windows` | List visible titled windows and exit |
| `--all` | With `-l windows`: include off-screen and untitled windows |

Discovery takes precedence over all capture options.

### Capture Control

| Option | Description |
|---|---|
| `-n <N>` / `--count <N>` | Capture N frames then exit |
| `-e <sec>` / `--every <sec>` | Interval between frames in seconds (default: 1, minimum: 1) |

Without `-n`, capture runs continuously until interrupted.

### Output Format

| Flag | Description |
|---|---|
| *(default)* | Text format — `[x,y]` position + text, confidence only when < 1.0 |
| `--verbose` | Text format — `[x,y,w,h]` bounding box, confidence always shown, scale in header |
| `--text-only` | Text format — no coordinates, no confidence, no cursor |
| `--json` | NDJSON — `[x,y,w,h]` integer pixel coordinates, confidence only when < 1.0 |
| `--json --verbose` | NDJSON — confidence always shown, scale in meta |

Invalid combinations (`--text-only --verbose`, `--text-only --json`) produce a validation error (exit 2).

## Output Formats

All coordinates are **integer logical pixels** with top-left origin.

### Text (default)

```
@frame seq=1 t=1715000000.123 1920x1080 cursor=73,575
[73,70] TIER 1: DAILY USE
[69,139] /plan
[73,240] /verify	0.87

```

- `@frame` header: sequence number, unix timestamp (ms precision), resolution, cursor position
- `[x,y]` prefix: top-left origin integer logical pixels
- Confidence appended with tab only when < 1.0
- Frames separated by blank line

### Text Verbose (`--verbose`)

```
@frame seq=1 t=1715000000.123 1920x1080 scale=2.0 cursor=73,575
[73,70,365,44] TIER 1: DAILY USE	1.00
[69,139,98,42] /plan	1.00
[73,240,121,42] /verify	0.87
```

- `[x,y,w,h]` bounding box with width and height
- Confidence always shown
- Display scale added to header

### Text-Only (`--text-only`)

```
@frame seq=1 t=1715000000.123 1920x1080
TIER 1: DAILY USE
/plan
/verify
```

No coordinates, no confidence, no cursor. Resolution retained as context.

### JSON / NDJSON (`--json`)

```json
{"t":1715000000.123,"seq":1,"type":"frame","meta":{"w":1920,"h":1080,"cursor":[73,575]},"content":[{"text":"TIER 1: DAILY USE","rect":[73,70,365,44]},{"text":"/verify","rect":[73,240,121,42],"confidence":0.87}]}
```

- One JSON object per line (NDJSON)
- `rect`: `[x, y, w, h]` in integer logical pixels
- `cursor`: `[x, y]` in integer logical pixels
- `confidence` omitted when 1.0 (absent = perfect); always shown with `--verbose`
- Optional fields (`windowID`, `windowTitle`, `bundleID`, `cursor`) omitted when nil
- Empty frame: `"content": []`

### Discovery Output

**Displays** (`-l displays`):

```
@displays
2 1920x1080 scale=1.0 main
5 1920x1080 scale=1.0
```

JSON: `[{"id":2,"w":1920,"h":1080,"scale":1.0,"main":true},{"id":5,"w":1920,"h":1080,"scale":1.0}]`

**Windows** (`-l windows`):

```
@windows
27117 "claude-code-insight" md.obsidian display=6
27017 "Storage" com.apple.systempreferences display=5
```

JSON: `[{"id":27117,"title":"claude-code-insight","bundleID":"md.obsidian","displayID":6,"onScreen":true}]`

Default filter: on-screen + non-empty title. Use `--all` for unfiltered.

## Error Handling

Errors are written to stdout in the active output format, then the process exits with code 1.

**Text:**
```
@error code=permission_denied msg="Screen capture permission denied" fix="Open System Settings → Privacy & Security → Screen Recording and grant access"
```

**JSON:**
```json
{"type":"error","code":"permission_denied","message":"Screen capture permission denied","fix":"Open System Settings → Privacy & Security → Screen Recording and grant access"}
```

### Error Codes

| Code | Description | Fix |
|---|---|---|
| `permission_denied` | Screen Recording not authorized | Grant access in System Settings |
| `display_not_found` | Display ID doesn't exist | Run `fcap -l displays` |
| `window_not_found` | Window ID doesn't exist | Run `fcap -l windows` |
| `application_not_found` | Bundle ID not found or has no windows | Verify bundle ID and ensure app is running |
| `ocr_failed` | Vision Framework failed on 3 consecutive frames | — |
| `stream_failed` | ScreenCaptureKit stream error | — |
| `internal_error` | Unexpected error | — |

### Exit Codes

| Code | Meaning |
|---|---|
| 0 | Normal exit (`-n` complete, `-l` complete, SIGINT/SIGTERM) |
| 1 | Runtime error (all error codes above) |
| 2 | Usage error (invalid arguments, handled by ArgumentParser) |

### Signal Handling

- **SIGINT / SIGTERM** — Graceful shutdown: completes current iteration, exits 0
- **SIGPIPE** — Ignored: when downstream pipe closes (e.g. `fcap | head -n 5`), clean exit 0

## Usage Examples

| Command | Behavior |
|---|---|
| `fcap` | Continuous text stream, 1 frame/sec |
| `fcap --every 5` | Continuous text stream, 5 sec interval |
| `fcap -n 1` | Single frame snapshot, exit |
| `fcap -n 10 -e 2` | 10 frames, 2 sec interval, exit |
| `fcap -n 1 --json` | Single NDJSON frame, exit |
| `fcap -n 1 --verbose` | Single frame with full bounding boxes + confidence |
| `fcap --text-only` | Continuous text-only stream (no coordinates) |
| `fcap --json --verbose` | Continuous NDJSON with confidence always shown |
| `fcap -l displays` | List displays, exit |
| `fcap -l windows` | List visible titled windows, exit |
| `fcap -l windows --all` | List all windows (unfiltered), exit |
| `fcap --app com.apple.Safari` | Capture all Safari windows |
| `fcap --window 27117` | Capture specific window by ID |
| `fcap --display 2` | Capture specific display by ID |
| `fcap --json \| jq .` | Pretty-print single frames with jq |
| `fcap --json \| your-agent` | Pipe structured screen data to an agent |

## Architecture

```
┌───────────────────────────────────────────┐
│  fcap (executable entry point)            │
├───────────────────────────────────────────┤
│  fcapLib (CLI layer)                      │
│  ├── FcapCommand    — ArgumentParser      │
│  ├── NDJSONWriter   — JSON serialization  │
│  ├── TextFormatter  — Text output         │
│  └── ErrorMapping   — Error codes + fixes │
├───────────────────────────────────────────┤
│  FastCapCore (library, no I/O)            │
│  ├── ScreenCapturer — Actor, async stream │
│  ├── OCREngine      — Vision Framework    │
│  ├── ScreenDiscovery— Display/window enum │
│  └── Frame types    — Sendable values     │
└───────────────────────────────────────────┘
```

- **FastCapCore** — Pure capture + OCR logic. No stdout, no serialization. All types `Sendable`. Designed for reuse as a library (`import FastCapCore`).
- **fcapLib** — CLI concerns: argument parsing, output formatting (NDJSON / text), signal handling, coordinate conversion. Depends on FastCapCore + Swift Argument Parser.
- **fcap** — Thin `@main` entry point.

### Key Design Decisions

- **No I/O in Core** — Output format is the CLI layer's responsibility. FastCapCore returns `Frame` values; fcapLib serializes them.
- **Actor-based capture** — `ScreenCapturer` is an actor. `OCREngine` is a static enum running on the cooperative thread pool (not the actor's serial executor) for parallelism.
- **Hand-written JSON** — `NDJSONWriter` uses manual string construction (not `JSONEncoder`) for strict field ordering and nil-omission control.
- **Terminal auto-exclusion** — Two-layer detection: (1) `$TERM_PROGRAM` env var for O(1) lookup, (2) `sysctl` process tree walk fallback. Silently skipped when not launched from a recognized terminal.
- **Line-buffered stdout** — `setlinebuf(stdout)` at startup ensures immediate frame delivery when piped, overriding Swift's default full-buffering behavior.

## Development

### Build

```bash
swift build
```

### Test

```bash
swift test
```

> **Note:** Tests requiring Screen Recording permission (`ScreenCapturer` integration, E2E) are skipped in headless CI environments. Run locally with TCC permission pre-granted for full coverage.

### Project Structure

```
Sources/
├── FastCapCore/           Core library (capture + OCR)
│   ├── Frame.swift            Frame, FrameMetadata, TextElement
│   ├── CaptureConfig.swift    CaptureConfig, CaptureSource
│   ├── Errors.swift           CaptureError enum
│   ├── ScreenPermission.swift TCC permission check
│   ├── OCREngine.swift        Vision Framework OCR
│   ├── ScreenDiscovery.swift  Display/window enumeration
│   ├── ScreenCapturer.swift   Main capture actor
│   ├── TerminalExclusion.swift Terminal auto-exclusion
│   └── Discovery.swift        DisplayInfo, WindowInfo
├── fcapLib/               CLI support (formatting + commands)
│   ├── FcapCommand.swift      ArgumentParser command + signal handling
│   ├── NDJSONWriter.swift     JSON serialization
│   ├── TextFormatter.swift    Text format output
│   ├── OutputFormat.swift     Format resolution
│   ├── CoordinateConversion.swift  Normalized → pixel conversion
│   ├── ErrorMapping.swift     Error code + fix mapping
│   ├── WindowFilter.swift     Default window filtering
│   └── FormatHelpers.swift    JSON escaping, timestamp formatting
└── fcap/                  Executable entry point
    └── FcapCLI.swift          @main

Tests/
├── FastCapCoreTests/      Unit tests for core types & OCR
├── fcapLibTests/          Unit tests for CLI layer
└── E2ETests/              End-to-end tests
```

## Documentation

Detailed design documents are available in [`docs/`](./docs/):

| Document | Contents |
|---|---|
| [`requirements.md`](./docs/requirements.md) | Functional specification: NDJSON schema, modes, error codes, signal handling |
| [`architecture-supplement.md`](./docs/architecture-supplement.md) | Package design, public API, CLI layer responsibilities, test strategy |
| [`master-plan.md`](./docs/master-plan.md) | Implementation plan: PR dependency graph, per-PR scope |
| [`remarks.md`](./docs/remarks.md) | Design decisions and rationale, investigation results |
| [`future-solution.md`](./docs/future-solution.md) | Future vision: macOS Agent Control Stack, AX API integration |

## License

MIT License — see [LICENSE](./LICENSE) for details.

Copyright (c) 2025 fbbp
