import Testing
@testable import LayoutModel

struct ViewPathTests {
    @Test("H1: valid paths parse into components", arguments: [
        ("Avalon", ["Avalon"]),
        ("Avalon:chat", ["Avalon", "chat"]),
        ("Avalon:chat:ooc", ["Avalon", "chat", "ooc"]),
        ("Ava lon:Notepad", ["Ava lon", "Notepad"]),
    ])
    func parses(string: String, components: [String]) throws {
        let path = try #require(ViewPath(string))
        #expect(path.components == components)
        #expect(path.rawValue == string)
    }

    @Test("H1: empty paths and empty components are rejected", arguments: ["", ":", "Avalon:", ":chat", "Avalon::chat"])
    func rejectsEmptyComponents(string: String) {
        #expect(ViewPath(string) == nil)
    }

    @Test("H1: components cannot contain the separator")
    func rejectsSeparatorInComponent() {
        #expect(ViewPath(components: ["Avalon:chat"]) == nil)
        #expect(ViewPath(components: []) == nil)
    }

    @Test("H2: the name is the last component")
    func name() {
        #expect(path("Avalon").name == "Avalon")
        #expect(path("Avalon:chat:ooc").name == "ooc")
    }

    @Test("Parent, ancestors nearest first, and lineage from the top")
    func ancestry() {
        let ooc = path("Avalon:chat:ooc")
        #expect(ooc.parent == path("Avalon:chat"))
        #expect(path("Avalon").parent == nil)
        #expect(ooc.ancestors == [path("Avalon:chat"), path("Avalon")])
        #expect(path("Avalon").ancestors.isEmpty)
        #expect(ooc.lineage == [path("Avalon"), path("Avalon:chat"), ooc])
        #expect(path("Avalon").isTopLevel)
        #expect(!ooc.isTopLevel)
    }

    @Test("Ancestry checks are strict and component-wise")
    func isAncestor() {
        #expect(path("Avalon").isAncestor(of: path("Avalon:chat")))
        #expect(!path("Avalon").isAncestor(of: path("Avalon")))
        #expect(!path("Ava").isAncestor(of: path("Avalon:chat")))
        #expect(!path("Avalon:chat").isAncestor(of: path("Avalon")))
    }

    @Test("H7: equality is case-sensitive and the lookup key is not")
    func caseHandling() {
        #expect(path("Avalon:Chat") != path("avalon:chat"))
        #expect(path("Avalon:Chat").lookupKey == path("avalon:chat").lookupKey)
    }
}
