# Rules

## Architecture

- `FastCapCore` = domain layer (no I/O). `fcapLib` = CLI layer (ArgumentParser, NDJSON output).
- Keep this boundary strict. Core exposes async sequences; CLI consumes and formats.

## Testing

- Run with `FCAP_TCC_TESTS=1 swift test` (requires Screen Recording permission).
- TDD: Kent-Beck-style vertical slicing. One test → one implementation → repeat.

## Error Handling

- Use typed errors (`CaptureError` enum). Never use generic `Error` throws.
- CLI layer catches and formats errors to stdout (not stderr) for AI agent pipe consumption.
