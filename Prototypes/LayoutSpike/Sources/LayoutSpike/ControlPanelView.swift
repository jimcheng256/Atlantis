import LayoutModel
import SwiftUI

struct ControlPanelView: View {
    enum Section: String, CaseIterable, Identifiable {
        case views, traffic, preferences, inspector, eventLog

        var id: Self { self }

        var title: String {
            switch self {
            case .views: String(localized: "Views")
            case .traffic: String(localized: "Traffic")
            case .preferences: String(localized: "Preferences")
            case .inspector: String(localized: "Inspector")
            case .eventLog: String(localized: "Event Log")
            }
        }

        var systemImage: String {
            switch self {
            case .views: "rectangle.stack"
            case .traffic: "waveform"
            case .preferences: "gearshape"
            case .inspector: "sidebar.squares.leading"
            case .eventLog: "list.bullet.rectangle"
            }
        }
    }

    @ObservedObject var model: ControlPanelModel
    @State private var section: Section? = .views

    var body: some View {
        NavigationSplitView {
            List(Section.allCases, selection: $section) { section in
                Label(section.title, systemImage: section.systemImage)
            }
            .navigationSplitViewColumnWidth(min: 160, ideal: 180)
        } detail: {
            switch section ?? .views {
            case .views: ViewsSection(model: model)
            case .traffic: TrafficSection(model: model)
            case .preferences: PreferencesSection(model: model)
            case .inspector: InspectorSection(model: model)
            case .eventLog: EventLogSection(model: model)
            }
        }
        .alert(
            model.pendingConfirmation?.text.message ?? "",
            isPresented: Binding(
                get: { model.pendingConfirmation != nil },
                set: { if !$0 { model.pendingConfirmation = nil } }
            ),
            presenting: model.pendingConfirmation
        ) { pending in
            Button(pending.text.confirmTitle, role: .destructive) { model.confirm(pending) }
            Button("Cancel", role: .cancel) {}
        } message: { pending in
            if let informativeText = pending.text.informativeText {
                Text(informativeText)
            }
        }
    }
}

// MARK: Views

private struct ViewsSection: View {
    @ObservedObject var model: ControlPanelModel
    @State private var world = ""
    @State private var character = ""
    @State private var path = ""
    @State private var isImporting = false

    var body: some View {
        Form {
            Section("Add a World") {
                TextField("World", text: $world)
                TextField("Character", text: $character, prompt: Text("Optional"))
                Button("Add World") {
                    if model.addWorld(world, character: character) {
                        world = ""
                        character = ""
                    }
                }
                .disabled(world.trimmingCharacters(in: .whitespaces).isEmpty)
            }

            Section {
                Button("Open Sample Views") { model.session.openSampleViews() }
            } footer: {
                Text("Opens Avalon and Gandalf@Brigadoon with some spawns, under the current grouping.")
            }

            Section {
                Button("Simulate Relaunch") { model.simulateRelaunch() }
                Button("Import Lemuria Layout…") { isImporting = true }
                    .fileImporter(isPresented: $isImporting, allowedContentTypes: [.propertyList]) { result in
                        if case .success(let url) = result {
                            model.importLemuriaLayout(from: url)
                        }
                    }
                if let status = model.relaunchStatus {
                    Text(status)
                        .foregroundStyle(.secondary)
                }
            } header: {
                Text("Relaunch")
            } footer: {
                Text("Relaunching closes every window and reopens the same views from the saved layout. Importing reads a plist from defaults export net.riverdark.Atlantis, replaces the saved layout with Lemuria's, and relaunches.")
            }

            Section("Add a View") {
                TextField("Path", text: $path, prompt: Text("Avalon:chat"))
                    .onSubmit(addPath)
                Button("Add View", action: addPath)
                    .disabled(path.trimmingCharacters(in: .whitespaces).isEmpty)
            }

            if let message = model.message {
                Section {
                    Label(message, systemImage: "exclamationmark.triangle")
                        .foregroundStyle(.secondary)
                }
            }

            Section("Open Views") {
                if model.views.isEmpty {
                    Text("No views are open.")
                        .foregroundStyle(.secondary)
                } else {
                    ForEach(model.views) { node in
                        ViewRow(model: model, node: node)
                    }
                }
            }
        }
        .formStyle(.grouped)
    }

    private func addPath() {
        if model.addView(path) {
            path = ""
        }
    }
}

private struct ViewRow: View {
    @ObservedObject var model: ControlPanelModel
    let node: Node

    private var activity: Int {
        model.session.store.activityCount(for: node.id, includingDescendants: false)
    }

    private var isFocused: Bool {
        model.session.store.focusedViewID == node.id
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            HStack {
                Label(node.path.rawValue, systemImage: node.path.isTopLevel ? "globe" : "terminal")
                    .font(.headline)
                if isFocused {
                    Image(systemName: "scope")
                        .foregroundStyle(.tint)
                        .accessibilityLabel("Focused")
                        .help("Focused")
                }
                Spacer()
                if activity > 0 {
                    Text(activity, format: .number)
                        .monospacedDigit()
                        .padding(.horizontal, 6)
                        .background(.red.opacity(0.2), in: Capsule())
                        .accessibilityLabel("\(activity) unseen lines")
                }
            }
            HStack {
                Stepper("Weight: \(node.weight)") {
                    model.setWeight(node.weight + 1, for: node.id)
                } onDecrement: {
                    model.setWeight(node.weight - 1, for: node.id)
                }
                Toggle("Live", isOn: Binding(get: { node.isLiveSelf }, set: { model.setLive($0, for: node.id) }))
                    .toggleStyle(.checkbox)
                Spacer()
                Button("Send Output") { model.sendOutput(to: node.id) }
                Button("Select") { model.select(node.id) }
                Button("Close…", role: .destructive) { model.requestClose(node.id) }
            }
            .controlSize(.small)
        }
        .padding(.vertical, 2)
    }
}

// MARK: Traffic

private struct TrafficSection: View {
    @ObservedObject var model: ControlPanelModel

    var body: some View {
        Form {
            Section {
                Toggle("Send random output", isOn: $model.isTrafficRunning)
                Stepper("\(model.trafficRate) lines per second", value: $model.trafficRate, in: 1...20)
                LabeledContent("Lines sent", value: model.trafficLinesSent, format: .number)
            } footer: {
                Text("Each line goes to a random open view and counts as activity unless that view is focused.")
            }
        }
        .formStyle(.grouped)
    }
}

// MARK: Preferences

private struct PreferencesSection: View {
    @ObservedObject var model: ControlPanelModel
    @State private var isConfirmingReset = false

    var body: some View {
        Form {
            Section {
                Picker("Window grouping", selection: $model.grouping) {
                    ForEach(GroupingPolicy.allCases, id: \.self) { Text($0.label) }
                }
                Picker("Display style", selection: $model.displayStyle) {
                    ForEach(DisplayStyle.allCases, id: \.self) { Text($0.label) }
                }
                Toggle("Allow dragging views between windows", isOn: $model.isDraggingEnabled)
                Toggle("Use small icons", isOn: $model.usesSmallIcons)
                Toggle("Show view icons in the outline style", isOn: $model.showsTrafficIcon)
                Toggle("Close live views without asking", isOn: $model.skipsViewCloseConfirmation)
            } footer: {
                Text("Grouping applies to views opened next. Changing the display style rebuilds every window's display.")
            }

            Section {
                Button("Reset Defaults…", role: .destructive) {
                    isConfirmingReset = true
                }
                .confirmationDialog("Reset all saved prototype settings?", isPresented: $isConfirmingReset) {
                    Button("Reset", role: .destructive) { model.resetDefaults() }
                } message: {
                    Text("This clears window frames, toolbar configurations, preferences, and remembered windows saved in the \(SpikeDefaults.domainName) defaults domain.")
                }
            }
        }
        .formStyle(.grouped)
    }
}

// MARK: Inspector

private struct InspectorSection: View {
    @ObservedObject var model: ControlPanelModel

    var body: some View {
        Form {
            Section("Focus") {
                LabeledContent("App", value: model.isAppActive ? String(localized: "Active") : String(localized: "Inactive"))
                LabeledContent("Key container window", value: model.keyWindowID?.rawValue ?? String(localized: "None"))
                LabeledContent("Focused view", value: model.focusedPath?.rawValue ?? String(localized: "None"))
                LabeledContent("Dock badge", value: model.dockBadge, format: .number)
                LabeledContent(
                    "Activity order",
                    value: model.activityOrder.isEmpty
                        ? String(localized: "None")
                        : model.activityOrder.map(\.rawValue).formatted(.list(type: .and))
                )
            }

            if model.windows.isEmpty {
                Section("Windows") {
                    Text("No windows are open.")
                        .foregroundStyle(.secondary)
                }
            }
            ForEach(model.windows) { window in
                WindowInspector(model: model, window: window)
            }

            Section("Remembered Windows") {
                if model.rememberedMappings.isEmpty {
                    Text("No views have remembered windows.")
                        .foregroundStyle(.secondary)
                } else {
                    ForEach(model.rememberedMappings, id: \.path) { mapping in
                        LabeledContent(mapping.path, value: mapping.window)
                    }
                }
            }
        }
        .formStyle(.grouped)
    }
}

private struct WindowInspector: View {
    @ObservedObject var model: ControlPanelModel
    let window: ControlPanelModel.WindowSummary
    @State private var customName = ""

    var body: some View {
        Section(window.title) {
            LabeledContent("ID", value: window.id.rawValue)
            LabeledContent("Selected", value: window.selectedPath?.rawValue ?? String(localized: "None"))
            LabeledContent("View list", value: window.isViewListCollapsed ? String(localized: "Collapsed") : String(localized: "Shown"))
            OutlineGroup(window.nodes, children: \.children) { node in
                NodeLabel(node: node)
            }
            HStack {
                TextField("Custom name", text: $customName)
                    .onSubmit { model.renameWindow(window.id, to: customName) }
                Button("Rename") { model.renameWindow(window.id, to: customName) }
                Spacer()
                Button("Close Window…", role: .destructive) { model.requestCloseWindow(window.id) }
            }
            .controlSize(.small)
        }
    }
}

private struct NodeLabel: View {
    let node: ControlPanelModel.NodeSummary

    var body: some View {
        HStack {
            Label(node.path.name, systemImage: node.isPlaceholder ? "folder" : "rectangle")
                .foregroundStyle(node.isPlaceholder ? .secondary : .primary)
            if node.isSelected {
                Text("Selected").foregroundStyle(.secondary)
            }
            if node.isFocused {
                Text("Focused").foregroundStyle(.tint)
            }
            if node.isLive {
                Text("Live").foregroundStyle(.green)
            }
            Spacer()
            if node.totalActivity > 0 {
                Text("\(node.ownActivity) own, \(node.totalActivity) total")
                    .monospacedDigit()
                    .foregroundStyle(.secondary)
            }
        }
        .font(.callout)
    }
}

// MARK: Event log

private struct EventLogSection: View {
    @ObservedObject var model: ControlPanelModel

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            HStack {
                Text("Showing the latest \(ControlPanelModel.logLimit) events")
                    .foregroundStyle(.secondary)
                Spacer()
                Button("Clear") { model.clearLog() }
                    .disabled(model.log.isEmpty)
            }
            .padding(8)
            Table(model.log.reversed()) {
                TableColumn("Time") { entry in
                    Text(entry.date, format: .dateTime.hour().minute().second())
                        .monospacedDigit()
                }
                .width(min: 70, ideal: 80, max: 100)
                TableColumn("Event", value: \.text)
            }
        }
    }
}

// MARK: Labels

extension GroupingPolicy {
    /// Atlantis's labels for these choices.
    var label: String {
        switch self {
        case .automatic: String(localized: "Automatically group and place spawns")
        case .contained: String(localized: "Open all spawns in one window")
        case .scattered: String(localized: "Open each spawn in its own window")
        }
    }
}

extension DisplayStyle {
    /// Atlantis's labels for these choices.
    var label: String {
        switch self {
        case .source: String(localized: "Source list")
        case .tabbed: String(localized: "Tabs")
        case .outline: String(localized: "Classic outline")
        }
    }
}
