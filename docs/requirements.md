# fcap Requirements Specification

## 1. Project Overview

* Binary Name: `fcap`
* Repository Name: `fcap`
* Core Value: Extract structured text data (OCR + normalized coordinates) from the macOS screen and deliver it as a low-latency NDJSON stream for CLI-based AI agents.
* Architecture: Native macOS CLI tool using ScreenCaptureKit and Vision Framework.
* Positioning: Resource generator (input source) for the GateKeeper LLM pipeline optimization layer. Phase 1 operates as a standalone CLI tool; future phases integrate as a GateKeeper adapter via `GateKeeperSource` protocol.

## 2. Technical Environment

* Target OS: macOS 15+ (Sequoia)
   * Reason: Latest ScreenCaptureKit features and Vision Framework improvements.
* Language: Swift 6 (Strict Concurrency Enabled).
* Key Frameworks:
   * `ScreenCaptureKit` (Screen Capture)
   * `Vision` (OCR)
   * `Swift Argument Parser` (CLI Interface)
* Distribution: Homebrew Tap (Universal Binary: arm64/x86_64).
* Security: Must be Code Signed and Notarized (Apple Developer ID).

## 3. Core Functional Requirements

### 3.1 Input

* Phase 1 Source: ScreenCaptureKit.
   * Primary display (default).
   * Specified display (`--display <id>`).
   * Specified window (`--window <id>`).
   * Application's window (`--app <bundleID>`).
     * Uses `SCContentFilter(display:includingApplications:exceptingWindows:)`. Captures **all windows** of the specified application on the target display (not just the frontmost). New/child/pop-up windows are automatically included.
* Target Selection: `--display`, `--window`, and `--app` are **mutually exclusive**. If multiple are specified, the priority is: `--app` > `--window` > `--display`. No error is raised; the highest-priority option takes effect silently. (Rationale: AI agents may construct commands programmatically; silent priority resolution avoids unnecessary failures.)
* Discovery:
   * `-l displays` (`--list displays`) enumerates available displays with IDs.
   * `-l windows` (`--list windows`) enumerates available windows with IDs, titles, and bundle IDs.
* Multi-Display: Handled by targeting a specific display or window. Simultaneous multi-display capture is out of scope.
* Design: Input source is abstracted to allow future replacement (stdin, file, etc.). Phase 1 implements ScreenCaptureKit only.
* Frame Timing: ScreenCaptureKit handles vsync synchronization internally via `minimumFrameInterval`. No explicit DisplayLink management required.
* Capture Elements:
   * Screen content (Pixel data for OCR processing).
   * Cursor overlay (Must be included in pixel data).
   * Cursor position (Exported as normalized coordinates in `meta.cursor`).
   * Note: Cursor overlay in pixel data means Vision OCR may occasionally misrecognize cursor shapes as text characters. This is a known trade-off. Consumers can cross-reference `meta.cursor` position with `content[].rect` to filter suspicious results near the cursor if needed.
* Filters:
   * Self-Exclusion (`autoExcludeTerminal`, default: on): Exclude the terminal hosting `fcap` from capture to prevent recursive visual feedback.
     * Mechanism: (1) `$TERM_PROGRAM` environment variable for O(1) terminal identification (Terminal.app → `Apple_Terminal`, iTerm2 → `iTerm.app`, etc.). (2) Fallback: `sysctl(KERN_PROC)` + `proc_pidpath` process tree walk to find the nearest `.app` ancestor. (3) `CGWindowListCopyWindowInfo` to resolve ancestor PID → window IDs. Pass these to `SCContentFilter`'s `exceptingWindows:` parameter.
     * Limitation: Works only when `fcap` is launched from a recognized terminal (Terminal.app, iTerm2, etc.). If the parent process is not a windowed application (e.g., launched from `ssh`, `launchd`, or a script), self-exclusion is silently skipped.

### 3.2 Processing Pipeline

For every captured frame (`CMSampleBuffer`):

1. Semantic Extraction: Perform OCR using Apple Vision Framework (`VNRecognizeTextRequest`).
   * Goal: Extract text content and bounding box coordinates.
   * Configuration: `.recognitionLevel = .accurate`.
* OCR Failure Handling (continuous/count mode): If OCR fails on a single frame, that frame is **skipped** (not emitted) and capture continues. The sequence number (`seq`) still increments, so consumers can detect skipped frames via gaps. If OCR fails on 3 consecutive frames, emit `{"type":"error","code":"ocr_failed",...}` and exit. (Single-frame mode `-n 1`: OCR failure is immediately fatal.)

### 3.3 Output (NDJSON Stream)

* Format: Newline Delimited JSON (NDJSON) sent to `stdout`.
* Content: Each JSON line contains OCR-extracted text elements with normalized coordinates, derived from a single captured frame.
* No image data is included in the output.
* Delivery Guarantee: Each JSON line is flushed immediately after writing. Swift's `print()` uses full buffering when stdout is piped (the primary use case: `fcap | agent-process`), which would delay frame delivery until the ~4KB buffer fills. The CLI sets `setlinebuf(stdout)` at startup to ensure line-buffered output regardless of pipe vs terminal.

## 4. Data Schema

The output JSON strictly follows this structure:

```json
{
  "t": 1715000000.123,      // Unix Timestamp (Double)
  "seq": 42,                // Sequence Number (Int)
  "type": "frame",          // Message Type
  "meta": {
    "w": 3840,              // Capture Width (px, pixel dimensions)
    "h": 2160,              // Capture Height (px, pixel dimensions)
    "scale": 2.0,           // Display Scale Factor (logical = px / scale)
    "windowID": 12345,      // Captured Window ID (optional, absent in display mode)
    "windowTitle": "Terminal — zsh", // Window Title (optional)
    "bundleID": "com.apple.Terminal", // Application Bundle ID (optional)
    "cursor": [0.45, 0.32]  // Cursor Position, Normalized [x, y] (0.0 - 1.0)
  },
  "content": [
    {
      "text": "File",
      "rect": [0.01, 0.0, 0.05, 0.02], // Normalized Coordinates [x, y, w, h] (0.0 - 1.0)
      "confidence": 0.98
    },
    {
      "text": "func main()",
      "rect": [0.1, 0.2, 0.5, 0.05],
      "confidence": 1.0
    }
  ]
}
```

* `w`, `h` are pixel dimensions of the captured buffer (not logical points).
* `cursor` uses normalized coordinates consistent with `content[].rect`.
* `confidence` is a Float value (0.0–1.0) from Vision Framework, output as-is without rounding. Typical precision is 2–6 decimal places depending on the recognition result.
* When no text is detected in a frame (e.g., blank screen), `content` is an empty array: `"content": []`. The key is always present.
* Coordinate origin: **top-left** (x=0 left edge, y=0 top edge). Vision Framework returns bottom-left origin normalized coordinates (0.0-1.0); FastCapCore converts to top-left before exposing via `Frame` using manual y-flip: `CGRect(x: box.origin.x, y: 1.0 - box.origin.y - box.height, width: box.width, height: box.height)`.
* Optional fields (`windowID`, `windowTitle`, `bundleID`) are omitted (key absent) when not applicable.

### Discovery Output Schema

**Note**: Field names below represent the **JSON output format**. Swift API fields may use different naming conventions (e.g., `isMain` → `"main"`, `isOnScreen` → `"onScreen"`). See `architecture-supplement.md` § NDJSONWriter for mapping details.

#### `-l displays`

```json
[
  {
    "id": 1,
    "w": 3840,
    "h": 2160,
    "scale": 2.0,
    "main": true
  }
]
```

* Output is a JSON array (not NDJSON). One line, then exit.
* `id`: `CGDirectDisplayID`
* `w`, `h`: Pixel dimensions
* `scale`: Display scale factor
* `main`: `true` for the primary display, absent otherwise

#### `-l windows`

```json
[
  {
    "id": 12345,
    "title": "Terminal — zsh",
    "bundleID": "com.apple.Terminal",
    "displayID": 1,
    "onScreen": true
  }
]
```

* `id`: `CGWindowID`
* `title`: Window title (absent if nil)
* `bundleID`: Application bundle ID (absent if nil, e.g. system helper windows)
* `displayID`: Display containing the window
* `onScreen`: `true` for visible windows, absent otherwise

## 5. Operation Modes & Flag Priority

Default behavior is continuous NDJSON streaming. The tool is designed as a stream-first pipeline input source.

### Flag Priority

**Discovery (`-l`) > Capture (`-n` / default continuous)**

When higher-priority flags are present, lower-priority flags are silently ignored.

### Modes

* Continuous Mode (default):
   * Continuously streams NDJSON until interrupted (SIGINT/SIGTERM).
   * Interval: Configurable via `-e <seconds>` / `--every <seconds>` (Int, default: 1). Minimum 1 second.
* Count-Limited Mode (`-n <count>` / `--count <count>`):
   * Captures exactly `<count>` frames, outputs them, and exits.
   * `-n 1` is the single-frame snapshot.
* Discovery Mode (`-l <target>` / `--list <target>`):
   * `-l displays`: Output available displays as JSON and exit.
   * `-l windows`: Output available windows as JSON and exit.
   * Takes precedence over all capture options.

### Signal Handling

* **SIGINT/SIGTERM**: Graceful stop. The current `for await` iteration completes (do not wait for in-flight OCR on the *next* frame), then exit 0. No partial JSON lines are written.
* **SIGPIPE**: Ignored (`signal(SIGPIPE, SIG_IGN)`). When the downstream pipe consumer terminates (e.g., `fcap | head -n 5`), the next `print()` fails silently, triggering a clean exit 0. Without this, Swift's default SIGPIPE handler terminates the process immediately, potentially leaving a partial JSON line in the pipe buffer.

### Usage Examples

| Command | Behavior |
|---------|----------|
| `fcap` | Continuous stream (every 1s) |
| `fcap --every 5` | Continuous stream (every 5s) |
| `fcap -n 1` | Single frame, exit |
| `fcap -n 10 -e 2` | 10 frames, every 2s, exit |
| `fcap -l displays` | List displays, exit |
| `fcap -l windows` | List windows, exit |
| `fcap -l displays -n 5` | List displays, exit (`-l` priority) |

## 6. Security & Permissions

* TCC (Transparency, Consent, and Control):
   * Application checks `CGPreflightScreenCaptureAccess()` via `ScreenPermission.isAuthorized()` before any ScreenCaptureKit operation (Discovery included).
   * `true`: Proceed.
   * `false`: Output JSON error `{"type": "error", "code": "permission_denied"}` and exit(1). Note: `CGPreflightScreenCaptureAccess()` does not distinguish "denied" from "not yet determined". The `fix` field in the error JSON guides the user to System Settings.

### 6.1 Error Code Specification

#### Error Output Format (stdout NDJSON)

All errors are fatal: output a single JSON error line to `stdout`, then exit. If the error occurs mid-stream (after frames have already been emitted), the error line is appended as the final line of the stream.

```json
{"type":"error","code":"<error_code>","message":"<human-readable message>"}
```

The `fix` field is added only for user-actionable errors (optional).

#### Error Codes

| code | CaptureError case | exit code | message example | fix |
|------|-------------------|-----------|-----------------|-----|
| `permission_denied` | `.permissionDenied` | 1 | `Screen capture permission denied` | `Open System Settings → Privacy & Security → Screen Recording and grant access` |
| `display_not_found` | `.displayNotFound` | 1 | `Display <id> not found` | `Run 'fcap -l displays' to list available displays` |
| `window_not_found` | `.windowNotFound` | 1 | `Window <id> not found` | `Run 'fcap -l windows' to list available windows` |
| `application_not_found` | `.applicationNotFound` | 1 | `Application <bundleID> not found or has no windows` | `Verify the bundle ID and ensure the application is running` |
| `ocr_failed` | `.ocrFailed` | 1 | `OCR processing failed` | — |
| `stream_failed` | `.streamFailed(description:)` | 1 | `Screen capture stream failed: <description>` | — |
| `internal_error` | *(catch-all for non-CaptureError)* | 1 | `Unexpected error: <description>` | — |

#### Exit Code Policy

- `0`: Normal exit (`-n` complete, `-l` complete, graceful stop via SIGINT/SIGTERM)
- `1`: All runtime errors (all 7 codes above)
- `2`: Usage error (handled automatically by ArgumentParser)

Rationale: Since the primary consumer is AI agents, error details are conveyed via the JSON `code` field. Fine-grained exit code differentiation is unnecessary.

#### JSON Output Examples

```json
{"type":"error","code":"permission_denied","message":"Screen capture permission denied","fix":"Open System Settings → Privacy & Security → Screen Recording and grant access"}
```

```json
{"type":"error","code":"display_not_found","message":"Display 2 not found","fix":"Run 'fcap -l displays' to list available displays"}
```

```json
{"type":"error","code":"stream_failed","message":"Screen capture stream failed: Connection interrupted"}
```

## 7. CI/CD & Maintenance

* Pipeline: GitHub Actions.
* Validation:
   * `swift test` (Concurrency checks).
* Release Automation:
   * `codesign` (Dev ID Application).
   * `xcrun notarytool` (Notarization).
   * Update Homebrew Formula on release tag.

### 7.1 Test Strategy

ScreenCaptureKit requires `kTCCServiceScreenCapture` (system-level TCC, SIP-protected) and an active display session. **GitHub Actions macOS runners provide neither.** OSS projects (alt-tab-macos, nonstrict-hq examples) skip ScreenCaptureKit testing in CI entirely.

#### CI Test Scope (GitHub Actions)

| Layer | Testable | Approach |
|-------|----------|----------|
| Value types (`Frame`, `CaptureConfig`, `TextElement`) | Yes | Unit tests |
| `NDJSONWriter` (pure function) | Yes | Unit tests (all output patterns) |
| OCR pipeline (`CGImage → [TextElement]`) | Yes | Unit tests with synthetic/fixture images. Vision Framework runs headless (no display/TCC needed). Proven by CLI tools: ocrit, seeV, textract. |
| Error mapping (`CaptureError → JSON`) | Yes | Unit tests |
| `CaptureConfig` validation | Yes | Unit tests |
| `ScreenCapturer` (capture → OCR → Frame) | **No** | Requires real display + TCC permission |

#### Local/Manual Test Scope

* `ScreenCapturer` integration: Real display, TCC permission pre-granted.
* End-to-end: `fcap -n 1 | jq .` on real screen.

#### Architectural Implication

Phase 1 does **not** introduce protocol abstraction for ScreenCaptureKit. The OCR processing function is extracted into a standalone `OCREngine` enum:

```swift
// FastCapCore — testable with synthetic CGImage on headless CI (no TCC needed)
public enum OCREngine {
    public static func recognizeText(in image: CGImage) async throws -> [TextElement]
}
```

`ScreenCapturer` calls `OCREngine.recognizeText(in:)` internally. This separation ensures OCR logic runs on the cooperative thread pool (not the actor's serial executor) and is independently testable on CI.

This keeps the public API simple while achieving high CI coverage on the layers that matter most (NDJSONWriter, OCR pipeline, value types). Protocol abstraction (e.g., `ScreenCaptureProviding`) is deferred to Phase 2 when input source replacement is needed.
