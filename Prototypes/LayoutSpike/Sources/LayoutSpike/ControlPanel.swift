import AppKit
import SwiftUI

/// Drives the control panel. It stands in for Atlantis, which adds views and
/// sends them output in the real app.
///
/// `@Observable` needs macOS 14, so this uses `ObservableObject`.
@MainActor
final class ControlPanelModel: ObservableObject {
    @Published var containerWindowIDs: [String] = []

    private let onResetDefaults: @MainActor () -> Void

    init(onResetDefaults: @escaping @MainActor () -> Void) {
        self.onResetDefaults = onResetDefaults
    }

    func resetDefaults() {
        onResetDefaults()
    }
}

struct ControlPanelView: View {
    @ObservedObject var model: ControlPanelModel
    @State private var isConfirmingReset = false

    var body: some View {
        Form {
            Section("Container Windows") {
                if model.containerWindowIDs.isEmpty {
                    Text("No container windows are open.")
                        .foregroundStyle(.secondary)
                } else {
                    ForEach(model.containerWindowIDs, id: \.self) { windowID in
                        Label(windowID, systemImage: "macwindow")
                    }
                }
            }

            Section("Views") { PlannedStageText(stage: 3) }
            Section("Traffic") { PlannedStageText(stage: 3) }
            Section("Preferences") { PlannedStageText(stage: 3) }
            Section("Inspector") { PlannedStageText(stage: 3) }
            Section("Event Log") { PlannedStageText(stage: 3) }

            Section {
                Button("Reset Defaults…", role: .destructive) {
                    isConfirmingReset = true
                }
                .confirmationDialog(
                    "Reset all saved prototype settings?",
                    isPresented: $isConfirmingReset
                ) {
                    Button("Reset", role: .destructive) { model.resetDefaults() }
                } message: {
                    Text("This clears window frames, toolbar configurations, and preferences saved in the \(SpikeDefaults.domainName) defaults domain.")
                }
            }
        }
        .formStyle(.grouped)
        .frame(minWidth: 320, idealWidth: 360, minHeight: 420)
    }
}

/// Marks a control panel section that a later stage fills in.
private struct PlannedStageText: View {
    let stage: Int

    var body: some View {
        Text("Added in stage \(stage).")
            .foregroundStyle(.secondary)
    }
}

/// Hosts the control panel. It is an ordinary window, not a container window,
/// so making it key leaves no view focused (V4).
@MainActor
final class ControlPanelWindowController: NSWindowController {
    init(model: ControlPanelModel) {
        let window = NSWindow(contentViewController: NSHostingController(rootView: ControlPanelView(model: model)))
        window.title = String(localized: "Control Panel")
        window.isReleasedWhenClosed = false
        super.init(window: window)
        windowFrameAutosaveName = "ControlPanel"
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) {
        fatalError("ControlPanelWindowController is created in code.")
    }
}
