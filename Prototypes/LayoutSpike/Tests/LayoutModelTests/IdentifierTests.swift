import Testing
import LayoutModel

struct IdentifierTests {
    @Test("A2/A4: the main window uses Lemuria's window ID")
    func mainWindowID() {
        #expect(WindowID.main.rawValue == "lemuria_main")
    }

    @Test("H8: identifiers compare by raw value")
    func equality() {
        #expect(WindowID("lemuria_window:1") == WindowID(rawValue: "lemuria_window:1"))
        #expect(ViewID("Atlantis.spawn:Avalon") != ViewID("Atlantis.spawn:avalon"))
    }
}
