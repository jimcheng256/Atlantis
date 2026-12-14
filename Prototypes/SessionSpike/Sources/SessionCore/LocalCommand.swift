import SessionTypes

/// Stand-ins for Atlantis's slash commands. None of them sends anything.
enum LocalCommand {
    /// The status messages a command prints.
    static func run(_ text: String) -> [StyledText] {
        switch text.split(separator: " ").first {
        case "/logs": ["No logs are open.", "Use /log to open one."]
        case "/quiet": []
        default: [StyledText("The command \(text) failed.")]
        }
    }

    static func isCommand(_ text: String) -> Bool { text.hasPrefix("/") }
}
