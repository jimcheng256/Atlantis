import AppKit

/// The content of a container window that has no views yet.
@MainActor
final class EmptyContainerViewController: NSViewController {
    override func loadView() {
        let label = NSTextField(labelWithString: String(localized: "No Views"))
        label.font = .preferredFont(forTextStyle: .title2)
        label.textColor = .secondaryLabelColor
        label.translatesAutoresizingMaskIntoConstraints = false

        let view = NSView(frame: NSRect(origin: .zero, size: ContainerWindowController.defaultContentRect.size))
        view.addSubview(label)
        NSLayoutConstraint.activate([
            label.centerXAnchor.constraint(equalTo: view.centerXAnchor),
            label.centerYAnchor.constraint(equalTo: view.centerYAnchor),
        ])
        self.view = view
    }
}
