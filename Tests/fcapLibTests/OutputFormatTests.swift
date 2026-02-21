import Testing

@testable import fcapLib

@Suite("OutputFormat enum")
struct OutputFormatTests {
    @Test("has 5 cases and is Equatable")
    func fiveCasesEquatable() {
        let cases: [OutputFormat] = [.text, .textVerbose, .textOnly, .json, .jsonVerbose]
        #expect(cases.count == 5)
        #expect(OutputFormat.text == OutputFormat.text)
        #expect(OutputFormat.text != OutputFormat.json)
    }

    @Test("resolve defaults to .text")
    func resolveDefault() {
        let fmt = OutputFormat.resolve(json: false, verbose: false, textOnly: false)
        #expect(fmt == .text)
    }

    @Test("resolve json:true → .json")
    func resolveJson() {
        let fmt = OutputFormat.resolve(json: true, verbose: false, textOnly: false)
        #expect(fmt == .json)
    }

    @Test("resolve verbose:true → .textVerbose")
    func resolveVerbose() {
        let fmt = OutputFormat.resolve(json: false, verbose: true, textOnly: false)
        #expect(fmt == .textVerbose)
    }

    @Test("resolve json:true verbose:true → .jsonVerbose")
    func resolveJsonVerbose() {
        let fmt = OutputFormat.resolve(json: true, verbose: true, textOnly: false)
        #expect(fmt == .jsonVerbose)
    }

    @Test("resolve textOnly:true → .textOnly")
    func resolveTextOnly() {
        let fmt = OutputFormat.resolve(json: false, verbose: false, textOnly: true)
        #expect(fmt == .textOnly)
    }
}
