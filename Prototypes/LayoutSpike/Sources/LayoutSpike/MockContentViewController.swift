import AppKit
import LayoutUI

/// Stand-in content for one view, in place of an Atlantis spawn: plain output
/// above plain input, with no styling or MUD plumbing.
///
/// The window layer must reparent this controller's view rather than recreate
/// it (V5), so the view hierarchy is built once and never replaced.
@MainActor
final class MockContentViewController: NSSplitViewController, NSTextViewDelegate, FocusableContent {
    private let output = PlainTextViewController(editable: false)
    private let input = PlainTextViewController(editable: true)

    /// How many times the view hierarchy has been built. Tests use it to
    /// confirm the view is created once.
    private(set) var viewLoadCount = 0

    var outputTextView: NSTextView { output.textView }
    var inputTextView: NSTextView { input.textView }

    override func viewDidLoad() {
        super.viewDidLoad()
        viewLoadCount += 1
        splitView.isVertical = false
        splitView.dividerStyle = .thin

        let outputItem = NSSplitViewItem(viewController: output)
        outputItem.holdingPriority = .defaultLow
        addSplitViewItem(outputItem)

        let inputItem = NSSplitViewItem(viewController: input)
        inputItem.holdingPriority = .defaultHigh
        inputItem.minimumThickness = 44
        inputItem.canCollapse = false
        addSplitViewItem(inputItem)

        input.textView.delegate = self
    }

    /// Appends a line to the output and scrolls to the end.
    func appendOutput(_ line: String) {
        let textView = output.textView
        textView.textStorage?.append(NSAttributedString(string: line + "\n", attributes: textView.typingAttributes))
        textView.scrollToEndOfDocument(nil)
    }

    /// Gives keyboard focus to the input, as a focused view does.
    func focus() {
        view.window?.makeFirstResponder(input.textView)
    }

    /// Echoes the input to the output when the user presses Return.
    func textView(_ textView: NSTextView, doCommandBy commandSelector: Selector) -> Bool {
        guard textView === input.textView, commandSelector == #selector(NSResponder.insertNewline(_:)) else {
            return false
        }
        submitInput()
        return true
    }

    func submitInput() {
        let text = input.textView.string
        input.textView.string = ""
        appendOutput("> \(text)")
    }
}

/// A plain text view in a scroll view. The text view exists from
/// initialization, so callers can reach it before the view loads.
@MainActor
final class PlainTextViewController: NSViewController {
    let textView: NSTextView
    private let scrollView: NSScrollView

    init(editable: Bool) {
        scrollView = NSTextView.scrollableTextView()
        guard let textView = scrollView.documentView as? NSTextView else {
            preconditionFailure("NSTextView.scrollableTextView() returns a text view as its document view.")
        }
        textView.isEditable = editable
        textView.isSelectable = true
        textView.isRichText = false
        textView.allowsUndo = editable
        self.textView = textView
        super.init(nibName: nil, bundle: nil)
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) {
        fatalError("PlainTextViewController is created in code.")
    }

    override func loadView() {
        view = scrollView
    }
}
