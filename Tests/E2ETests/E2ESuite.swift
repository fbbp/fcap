import Testing

/// Parent suite for all E2E tests. Serialized to prevent concurrent fcap
/// processes from competing for ScreenCaptureKit resources.
@Suite("E2E Tests", .serialized)
enum E2ETests {}
