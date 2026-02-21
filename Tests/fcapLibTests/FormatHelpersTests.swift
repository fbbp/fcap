import Foundation
import Testing

@testable import fcapLib

@Suite("FormatHelpers")
struct FormatHelpersTests {
    @Test("formatDouble integer produces trailing .0")
    func formatDoubleInteger() {
        #expect(FormatHelpers.formatDouble(2.0) == "2.0")
    }

    @Test("formatDouble non-integer preserves precision")
    func formatDoubleNonInteger() {
        #expect(FormatHelpers.formatDouble(1715000000.123) == "1715000000.123")
    }

    @Test("formatDouble non-finite produces null")
    func formatDoubleNonFinite() {
        #expect(FormatHelpers.formatDouble(.infinity) == "null")
        #expect(FormatHelpers.formatDouble(.nan) == "null")
    }

    @Test("formatFloat integer produces trailing .0")
    func formatFloatInteger() {
        #expect(FormatHelpers.formatFloat(1.0) == "1.0")
    }

    @Test("formatFloat non-integer uses Float precision")
    func formatFloatNonInteger() {
        #expect(FormatHelpers.formatFloat(0.98) == "0.98")
    }

    @Test("formatFloat non-finite produces null")
    func formatFloatNonFinite() {
        #expect(FormatHelpers.formatFloat(Float.infinity) == "null")
    }

    @Test("escapeJSON escapes special characters")
    func escapeJSON() {
        #expect(FormatHelpers.escapeJSON("hello") == "hello")
        #expect(FormatHelpers.escapeJSON("he\"llo") == "he\\\"llo")
        #expect(FormatHelpers.escapeJSON("a\\b") == "a\\\\b")
        #expect(FormatHelpers.escapeJSON("a\nb") == "a\\nb")
        #expect(FormatHelpers.escapeJSON("a\tb") == "a\\tb")
    }

    @Test("formatTimestamp produces epoch seconds")
    func formatTimestamp() {
        let date = Date(timeIntervalSince1970: 1715000000.123)
        #expect(FormatHelpers.formatTimestamp(date) == "1715000000.123")
    }
}
