import ArgumentParser

public struct FcapCommand: AsyncParsableCommand {
    public static let configuration = CommandConfiguration(
        commandName: "fcap",
        abstract: "Screen OCR to NDJSON stream"
    )

    public init() {}

    public func run() async throws {
        // Stub — replaced in PR-5 with full CLI implementation
    }
}
