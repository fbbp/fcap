enum OutputFormat: Equatable {
    case text
    case textVerbose
    case textOnly
    case json
    case jsonVerbose

    static func resolve(json: Bool, verbose: Bool, textOnly: Bool) -> OutputFormat {
        if textOnly { return .textOnly }
        if json && verbose { return .jsonVerbose }
        if json { return .json }
        if verbose { return .textVerbose }
        return .text
    }
}
