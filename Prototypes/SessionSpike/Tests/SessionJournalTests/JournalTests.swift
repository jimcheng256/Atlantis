import Foundation
import SessionJournal
import SessionTypes
import Testing

private func at(_ seconds: TimeInterval) -> Date { Date(timeIntervalSinceReferenceDate: seconds) }
private func id(_ value: UInt64) -> LineID { LineID(rawValue: value) }

@Suite struct JournalTests {
    @Test("J2, J3: IDs increase by one, and an entry holds what was decided")
    func entries() {
        var journal = Journal()
        #expect(journal.nextID == id(1))
        let first = journal.append(
            .received, arrival: at(0), text: "a", presented: "b", deliveries: [Delivery(spawn: "x")], ending: .prompt)
        let second = journal.append(.status, arrival: at(0), text: "c", causedBy: first.id)
        #expect([first.id, second.id] == [id(1), id(2)])
        #expect(journal.entry(first.id) == first)
        #expect(first.text == "a" && first.presented == "b" && first.ending == .prompt)
        #expect(second.causedBy == first.id && second.presented == nil)
        #expect(journal.entry(id(3)) == nil && journal.entry(id(0)) == nil)
    }

    @Test("J3: presented text is kept only if it differs")
    func presentedText() {
        var journal = Journal()
        #expect(journal.append(.received, arrival: at(0), text: "a", presented: "a").presented == nil)
    }
}

@Suite struct ReaderTests {
    /// Ten entries: odd IDs go to A, even ones to B, and every third is a
    /// status message.
    private var journal: Journal {
        var journal = Journal()
        for n in 1...10 { append(n, to: &journal) }
        return journal
    }

    private func append(_ n: Int, to journal: inout Journal) {
        journal.append(
            n.isMultiple(of: 3) ? .status : .received, arrival: at(0), text: StyledText("\(n)"),
            deliveries: [Delivery(spawn: n.isMultiple(of: 2) ? "B" : "A", options: .init(show: n != 5, log: n != 7))])
    }

    @Test("Filters combine, and an empty one matches everything")
    func filters() {
        func read(_ filter: JournalFilter) -> [String] {
            journal.read(filter, after: nil).entries.map(\.text.string)
        }
        #expect(read(JournalFilter()).count == 10)
        #expect(read(JournalFilter(kinds: [.status])) == ["3", "6", "9"])
        #expect(read(JournalFilter(spawn: "A")) == ["1", "3", "5", "7", "9"])
        #expect(read(JournalFilter(spawn: "A", requires: .show)) == ["1", "3", "7", "9"])
        #expect(read(JournalFilter(spawn: "A", requires: .log)) == ["1", "3", "5", "9"])
        #expect(read(JournalFilter(kinds: [.status], spawn: "B")) == ["6"])
    }

    @Test("J5: a reader gets everything after its position once, then new entries", arguments: [1, 2, 100])
    func reading(limit: Int) {
        var journal = journal
        var reader = JournalReader(filter: JournalFilter(spawn: "A"), after: id(2))
        var seen: [String] = []
        for _ in 1...6 { seen += reader.next(from: journal, limit: limit).map(\.text.string) }
        #expect(seen == ["3", "5", "7", "9"])
        for n in 11...13 { append(n, to: &journal) }
        seen = []
        for _ in 1...3 { seen += reader.next(from: journal, limit: limit).map(\.text.string) }
        #expect(seen == ["11", "13"])
    }

    @Test("J6: a reader knows how far it has read, even if nothing matched")
    func through() {
        let nothing = journal.read(JournalFilter(spawn: "Z"), after: id(3))
        #expect(nothing.entries.isEmpty && nothing.through == id(10))
        let limited = journal.read(JournalFilter(spawn: "A"), after: nil, limit: 2)
        #expect(limited.entries.map(\.id) == [id(1), id(3)] && limited.through == id(3))
        #expect(journal.read(JournalFilter(), after: id(10)).through == id(10))
        #expect(Journal().read(JournalFilter(), after: nil).through == nil)
        // A position past the end doesn't move back.
        #expect(journal.read(JournalFilter(), after: id(99)).through == id(99))
    }
}
