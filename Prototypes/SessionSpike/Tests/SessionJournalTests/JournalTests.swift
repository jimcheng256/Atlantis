import Foundation
import SessionJournal
import SessionTypes
import Testing

private let start = Date(timeIntervalSinceReferenceDate: 0)

@Suite struct JournalTests {
    @Test("J2, J3: IDs increase by one, and an entry holds what was decided")
    func entries() {
        var journal = Journal()
        #expect(journal.nextID == LineID(rawValue: 1))
        let first = journal.append(
            .received, arrival: start, text: "a", presented: "b", deliveries: [Delivery(spawn: "x")], ending: .prompt)
        let second = journal.append(.status, arrival: start, text: "c", causedBy: first.id)
        #expect([first.id.rawValue, second.id.rawValue] == [1, 2])
        #expect(journal.entry(first.id) == first)
        #expect(first.text == "a" && first.presented == "b" && first.ending == .prompt)
        #expect(second.causedBy == first.id && second.presented == nil)
        #expect(journal.entry(LineID(rawValue: 3)) == nil && journal.entry(LineID(rawValue: 0)) == nil)
    }

    @Test("J3: presented text is kept only if it differs")
    func presentedText() {
        var journal = Journal()
        #expect(journal.append(.received, arrival: start, text: "a", presented: "a").presented == nil)
    }
}
