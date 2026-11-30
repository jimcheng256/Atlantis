import AppKit
import Testing
@testable import LayoutSpike

@MainActor
struct MockContentTests {
    @Test("V5: the content view is created once and keeps its identity when reparented")
    func viewIsCreatedOnce() {
        let controller = MockContentViewController()
        let view = controller.view
        let outputTextView = controller.outputTextView

        let first = NSView()
        let second = NSView()
        first.addSubview(view)
        second.addSubview(view)

        #expect(controller.view === view)
        #expect(view.superview === second)
        #expect(controller.outputTextView === outputTextView)
        #expect(controller.viewLoadCount == 1)
    }

    @Test("Text views are reachable before the view loads")
    func textViewsBeforeLoading() {
        let controller = MockContentViewController()
        let output = controller.outputTextView
        _ = controller.view
        #expect(controller.outputTextView === output)
        #expect(output.enclosingScrollView != nil)
    }

    @Test("Output is read-only and input is editable")
    func editability() {
        let controller = MockContentViewController()
        _ = controller.view
        #expect(!controller.outputTextView.isEditable)
        #expect(controller.inputTextView.isEditable)
    }

    @Test("Return in the input echoes the text to the output and clears the input")
    func returnEchoesInput() {
        let controller = MockContentViewController()
        _ = controller.view
        controller.inputTextView.string = "look"

        let handled = controller.textView(
            controller.inputTextView,
            doCommandBy: #selector(NSResponder.insertNewline(_:))
        )

        #expect(handled)
        #expect(controller.inputTextView.string.isEmpty)
        #expect(controller.outputTextView.string == "> look\n")
    }

    @Test("Other commands in the input are left to the text view")
    func otherCommandsPassThrough() {
        let controller = MockContentViewController()
        _ = controller.view
        let handled = controller.textView(
            controller.inputTextView,
            doCommandBy: #selector(NSResponder.insertTab(_:))
        )
        #expect(!handled)
    }

    @Test("Appending output adds one line per call")
    func appendOutput() {
        let controller = MockContentViewController()
        _ = controller.view
        controller.appendOutput("one")
        controller.appendOutput("two")
        #expect(controller.outputTextView.string == "one\ntwo\n")
    }
}
