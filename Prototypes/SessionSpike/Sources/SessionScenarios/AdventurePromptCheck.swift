import LineIntake

/// The prompts of a made-up game: a status prompt whose fields change in
/// combat, a pager, and a menu whose `> ` also appears in ordinary text.
public struct AdventurePromptCheck: PromptChecking {
    public init() {}

    public func check(_ candidate: PromptCandidate) -> Pending {
        let text = candidate.text.string
        let isStatus = text.hasPrefix("<") && text.hasSuffix("> ") && text.contains("hp")
        let isPager = text.hasPrefix("[More ") && text.hasSuffix("%]")
        let isMenu = text == "> " && candidate.recent.suffix(5).contains { $0.text.string == "== Menu ==" }
        return isStatus || isPager || isMenu ? .closeAsPrompt : .wait
    }
}
