import AppKit

@main
enum LayoutSpikeApp {
    @MainActor
    static func main() {
        let application = NSApplication.shared
        let delegate = AppDelegate()
        application.delegate = delegate
        application.setActivationPolicy(.regular)
        // The delegate property is weak, so keep the delegate alive for the
        // life of the run loop.
        withExtendedLifetime(delegate) {
            application.run()
        }
    }
}
