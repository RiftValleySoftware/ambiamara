/*
 © Copyright 2018-2026, The Great Rift Valley Software Company. All rights reserved.
 
 This code is proprietary code, and is not licensed for reuse.
 It is NOT to be reused or combined into any application,
 unless done so, specifically under written license from The Great Rift Valley Software Company.
 
 The Great Rift Valley Software Company: https://riftvalleysoftware.com
 */

import SwiftUI

/// The timer state rendered by the Watch countdown.
private typealias Snapshot = RiValT_ObservableModel.Snapshot
/// A host command available to the Watch controls.
private typealias Operation = RiValT_ObservableModel.Operation

/// Localized Watch text, including keys chosen at runtime.
private func watchText(_ key: String) -> String { NSLocalizedString(key, comment: "") }

/// The active countdown, connection status, and device controls for the Watch app.
struct RiValT_Watch_App_MainContentView: View {
    /// The panels that can be presented over the Watch countdown.
    private enum Sheet: Int, Identifiable {
        /// The available timer actions and a link to the device picker.
        case controls
        /// The device picker for choosing the timer host.
        case devices
        case groups
        var id: Int { self.rawValue }
    }

    /// The scene activity used to start and stop interactive requests.
    @Environment(\.scenePhase) private var scenePhase
    /// The model that supplies live timer state and dispatches actions to the selected host.
    @StateObject private var model = RiValT_ObservableModel()
    /// The Bluetooth device selection and pairing status observed by the view.
    @ObservedObject private var bluetooth = RiValT_BluetoothRemote.shared
    /// The currently presented Watch panel.
    @State private var sheet: Sheet?
    /// Whether to display the command rejection alert.
    @State private var showRejectedCommand = false

    var body: some View {
        Group {
            if self.scenePhase != .active {
                Label(watchText("SLUG-RAISE-WRIST"), systemImage: "applewatch")
            } else if let snapshot = self.model.snapshot, snapshot.phase != .unavailable,
                      snapshot.timerID != nil,
                      snapshot.phase != .ready || snapshot.remaining > 0 {
                self.timerView(snapshot)
                    .highPriorityGesture(self.seekGesture(for: snapshot),
                                         including: snapshot.supports(.fastForward) ? .all : .subviews)
            } else {
                self.connectionView
            }
        }
        .modifier(TimerScreenGestures(model: self.model))
        .onChange(of: self.scenePhase, initial: true) {
            self.model.setActive(self.scenePhase == .active)
        }
        .onChange(of: self.model.commandRejected) {
            self.showRejectedCommand = self.model.commandRejected
        }
        .alert(watchText("SLUG-COMMAND-REJECTED"), isPresented: self.$showRejectedCommand) {
            Button(watchText("SLUG-OK")) { }
                .accessibilityLabel("SLUG-ACC-WATCH-ALERT-OK-LABEL")
                .accessibilityHint("SLUG-ACC-WATCH-ALERT-OK-HINT")
        }
        .sheet(item: self.$sheet) { sheet in
            NavigationStack {
                switch sheet {
                case .devices:
                    DevicePicker { self.sheet = nil }
                case .groups:
                    GroupPicker(model: self.model) { self.sheet = nil }
                case .controls:
                    List {
                        if let snapshot = self.model.snapshot {
                            if snapshot.selectableGroups?.isEmpty == false {
                                NavigationLink {
                                    GroupPicker(model: self.model) { self.sheet = nil }
                                } label: {
                                    Label(watchText("SLUG-WATCH-SELECT-GROUP"), systemImage: "rectangle.grid.1x2")
                                }
                            }
                            ForEach([Operation.reset, .fastForward, .stop].filter(snapshot.commands.contains), id: \.self) { operation in
                                Button {
                                    self.model.send(operation, for: snapshot)
                                    self.sheet = nil
                                } label: {
                                    operation.label
                                }
                                .accessibilityLabel(operation.spokenLabel)
                                .accessibilityHint(operation.spokenHint)
                                .disabled(self.model.isSendingCommand)
                            }
                        }
                        NavigationLink {
                            DevicePicker { self.sheet = nil }
                        } label: {
                            Label(watchText("SLUG-TIMER-DEVICE"), systemImage: "applewatch.radiowaves.left.and.right")
                        }
                        .accessibilityLabel("SLUG-ACC-WATCH-DEVICE-LABEL")
                        .accessibilityHint("SLUG-ACC-WATCH-DEVICE-HINT")
                    }
                    .navigationTitle(watchText("SLUG-CONTROLS"))
                }
            }
            .modifier(TimerScreenGestures(model: self.model))
        }
    }

    /// A horizontal swipe on the countdown uses the host's single-timer transport controls.
    private func seekGesture(for snapshot: Snapshot) -> some Gesture {
        DragGesture(minimumDistance: 24).onEnded { swipe in
            let travel = swipe.translation
            guard abs(travel.width) >= 24, abs(travel.width) > 1.5 * abs(travel.height) else { return }
            let operation: Operation = travel.width > 0 ? .fastForward : .reset
            if snapshot.supports(operation) { self.model.send(operation, for: snapshot) }
        }
    }

    /// Refreshes a running readout on the host-aligned second boundaries.
    @ViewBuilder private func timerView(_ snapshot: Snapshot) -> some View {
        if let deadline = snapshot.deadline {
            // Match the host's second boundaries, including after a fractional-second pause.
            let anchor = deadline.addingTimeInterval(-ceil(max(0, deadline.timeIntervalSinceNow)))
            TimelineView(.periodic(from: anchor, by: 1)) { context in
                self.readout(snapshot, at: max(context.date, Date.now))
            }
        } else {
            self.readout(snapshot, at: .now)
        }
    }

    /// Ask the host to confirm color changes as well as timer handoffs.
    private func readout(_ snapshot: Snapshot, at date: Date) -> some View {
        let seconds = self.model.pendingPauseRemaining ?? snapshot.displayRemaining(at: date)
        let awaitingHost = snapshot.needsPhaseConfirmation(at: date)
        let phase = snapshot.phase
        let updating = awaitingHost || self.model.isSendingCommand
        // Warning and Final don't invalidate Pause. Only a handoff or pending command blocks it.
        let controlsDisabled = self.model.isSendingCommand || (snapshot.deadline.map { $0 <= date } ?? false)
        let primary = [Operation.pause, .resume, .start].first(where: snapshot.commands.contains)
        let position = String(format: watchText("SLUG-TIMER-POSITION"), locale: .current,
                              snapshot.groupNumber, snapshot.timerNumber, snapshot.groupSize)

        return VStack(spacing: 2) {
            Label {
                Text(verbatim: position)
            } icon: {
                Image(systemName: self.bluetooth.usesBluetooth ? self.bluetooth.selectedDeviceKind.symbol : "iphone")
            }
                .accessibilityLabel(Text(verbatim: "\(self.hostName), \(position)"))
                .font(.caption2)
                .foregroundStyle(.secondary)
                .lineLimit(1)
                .minimumScaleFactor(0.7)
                .allowsHitTesting(false)
            Spacer(minLength: 0)
            Group {
                if updating {
                    Label(watchText("SLUG-SYNCING"), systemImage: "arrow.triangle.2.circlepath")
                } else if let editor = snapshot.hostScreen?.editorLabel {
                    editor
                } else {
                    Label(phase.title, systemImage: phase.symbol)
                }
            }
            .foregroundStyle(updating ? Color.secondary : phase.color)
            .font(.headline)
            .lineLimit(1)
            .minimumScaleFactor(0.7)
            .allowsHitTesting(false)
            Text(verbatim: RiValT_ComplicationState.clockText(seconds))
                .foregroundStyle(phase == .ready && snapshot.hostScreen == .runningTimer ? Color("Paused-Color") : phase.color)
                .font(.system(size: 65, weight: .semibold, design: .rounded))
                .monospacedDigit()
                .lineLimit(1)
                .minimumScaleFactor(0.36)
                .accessibilityLabel(Duration.seconds(seconds).formatted(.units(width: .wide)))
                .allowsHitTesting(false)
            Spacer(minLength: 0)
            HStack(spacing: 4) {
                if let primary {
                    Button {
                        self.model.send(primary, for: snapshot)
                    } label: {
                        if self.model.isSendingCommand {
                            ProgressView()
                        } else {
                            primary.label
                                .lineLimit(1)
                                .minimumScaleFactor(0.65)
                        }
                    }
                    .accessibilityLabel(primary.spokenLabel)
                    .accessibilityValue(self.model.isSendingCommand ? watchText("SLUG-SYNCING") : "")
                    .accessibilityHint(primary.spokenHint)
                    .disabled(controlsDisabled)
                }
                Button {
                    self.sheet = .controls
                } label: {
                    if primary == nil {
                        Label(watchText("SLUG-CONTROLS"), systemImage: "ellipsis")
                    } else {
                        Image(systemName: "ellipsis")
                            .frame(minWidth: 30)
                    }
                }
                .accessibilityLabel("SLUG-ACC-WATCH-CONTROLS-LABEL")
                .accessibilityHint("SLUG-ACC-WATCH-CONTROLS-HINT")
                .frame(maxWidth: primary == nil ? .infinity : 44)
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .background {
            if let primary, !controlsDisabled {
                // The visible buttons handle their own taps ahead of this background.
                Color.clear
                    .contentShape(Rectangle())
                    .onTapGesture { self.model.send(primary, for: snapshot) }
                    .ignoresSafeArea()
                    .accessibilityHidden(true)
            }
        }
        .sensoryFeedback(.impact(flexibility: .rigid, intensity: 1.0), trigger: seconds) { previous, current in
            current == previous - 1 && !updating && self.model.reserveCountdownTick(for: snapshot)
        }
        .task(id: awaitingHost) {
            if awaitingHost { self.model.refresh() }
        }
    }

    /// The displayed name of the selected timer device.
    private var hostName: String {
        self.bluetooth.usesBluetooth ? self.bluetooth.hostName : "iPhone"
    }

    /// Shows connection or timer setup instructions and actions when no live countdown is available.
    private var connectionView: some View {
        let host = self.hostName
        let showRecovery = self.bluetooth.usesBluetooth && (!self.bluetooth.isConnected || self.model.connectionFailed)
        let instruction: String
        if let snapshot = self.model.snapshot {
            let key: String
            if snapshot.timerID == nil {
                key = "SLUG-HOST-NO-TIMER"
            } else if snapshot.phase == .ready {
                key = "SLUG-HOST-SET-TIME"
            } else {
                key = "SLUG-HOST-FOREGROUND"
            }
            instruction = String(format: watchText(key), host)
        } else if self.model.isConnecting {
            instruction = String(format: watchText("SLUG-CONNECTING"), host)
        } else if self.bluetooth.usesBluetooth && !self.bluetooth.status.isEmpty && !self.bluetooth.isConnected {
            instruction = self.bluetooth.status
        } else if self.model.connectionFailed {
            instruction = String(format: watchText("SLUG-CONNECTION-FAILED"), host)
        } else {
            instruction = String(format: watchText("SLUG-OPEN-TIMER-APP"), host)
        }

        return ScrollView {
            VStack(spacing: 6) {
                Group {
                    if let editor = self.model.snapshot?.hostScreen?.editorLabel {
                        editor
                    } else {
                        Text(verbatim: host)
                    }
                }
                .font(.headline)
                Text(verbatim: instruction)
                    .font(.footnote)
                    .multilineTextAlignment(.center)
                if self.model.snapshot?.selectableGroups?.isEmpty == false {
                    Button(watchText("SLUG-WATCH-SELECT-GROUP")) { self.sheet = .groups }
                }
                if self.bluetooth.isPairing {
                    Button(role: .cancel) {
                        self.bluetooth.cancelPairing()
                    } label: {
                        HStack {
                            Text(watchText("SLUG-CANCEL-BUTTON-TEXT"))
                            if let end = self.bluetooth.pairingExpiresAt {
                                Text(timerInterval: min(.now, end)...end, countsDown: true)
                                    .monospacedDigit()
                                    .fixedSize()
                            }
                        }
                    }
                    .accessibilityHint("SLUG-WATCH-PAIR-CANCEL-HINT")
                } else if self.model.isConnecting {
                    ProgressView()
                        .accessibilityHidden(true)
                } else {
                    Button(watchText("SLUG-REFRESH")) {
                        self.reconnect()
                    }
                    .accessibilityLabel("SLUG-ACC-WATCH-RECONNECT-LABEL")
                    .accessibilityHint(self.bluetooth.usesBluetooth && self.bluetooth.selectedDeviceID == nil
                                       ? Text("SLUG-ACC-WATCH-FIND-DEVICES-HINT") : Text("SLUG-ACC-WATCH-RECONNECT-HINT"))
                }
                if self.bluetooth.isRecovering || self.model.connectionFailed {
                    // Offer another host even while the previous one is still retrying.
                    Text(watchText("SLUG-TIMER-DEVICE")).font(.headline)
                    DeviceShortcuts(alternativesOnly: true) { }
                    Button(watchText("SLUG-FIND-DEVICES")) {
                        self.sheet = .devices
                        self.bluetooth.browse()
                    }
                    .accessibilityHint("SLUG-ACC-WATCH-FIND-DEVICES-HINT")
                } else {
                    Button(watchText("SLUG-TIMER-DEVICE")) { self.sheet = .devices }
                        .accessibilityLabel("SLUG-ACC-WATCH-DEVICE-LABEL")
                        .accessibilityHint("SLUG-ACC-WATCH-DEVICE-HINT")
                }
                if showRecovery {
                    ResetPairingButton { self.sheet = .devices }
                }
            }
        }
    }

    /// Opens device discovery when no device is selected or retries the current host.
    private func reconnect() {
        if self.bluetooth.usesBluetooth && self.bluetooth.selectedDeviceID == nil {
            self.sheet = .devices
            self.bluetooth.browse()
        } else {
            self.model.reconnect()
        }
    }
}

/// Apply the same screen-wide gestures to the timer and to any sheet above it.
private struct TimerScreenGestures: ViewModifier {
    /// The live model used to decide whether the current snapshot supports a gesture's command.
    @ObservedObject var model: RiValT_ObservableModel

    func body(content: Content) -> some View {
        let snapshot = model.snapshot
        let isAlarm = snapshot?.phase == .alarm
        let canRewind = !isAlarm && snapshot?.supports(.rewindGroup) == true
        return content
            .frame(maxWidth: .infinity, maxHeight: .infinity)
            // A content shape on the frame would cut off timer taps in the safe-area margins.
            .background { Color.clear.contentShape(Rectangle()).ignoresSafeArea() }
            .highPriorityGesture(TapGesture(count: 2).onEnded {
                if let snapshot { model.send(.rewindGroup, for: snapshot) }
            }, including: canRewind ? .all : .subviews)
            .accessibilityActions {
                if canRewind, let snapshot {
                    Button { model.send(.rewindGroup, for: snapshot) } label: { Operation.rewindGroup.spokenLabel }
                        .accessibilityHint(Operation.rewindGroup.spokenHint)
                }
            }
            .accessibilityHidden(isAlarm)
            .overlay {
                if isAlarm, let snapshot {
                    // A double tap during an alarm also dismisses it just once.
                    let rewind: Operation = snapshot.supports(.rewindGroup) ? .rewindGroup : .reset
                    Color.clear
                        .contentShape(Rectangle())
                        .ignoresSafeArea()
                        .gesture(TapGesture(count: 2).exclusively(before: TapGesture()).onEnded { _ in
                            model.send(rewind, for: snapshot)
                        })
                        .accessibilityElement()
                        .accessibilityLabel("SLUG-ACC-WATCH-ALARM-LABEL")
                        .accessibilityHint("SLUG-ACC-WATCH-ALARM-HINT")
                        .accessibilityAddTraits(.isButton)
                        .accessibilityAction { model.send(rewind, for: snapshot) }
                }
            }
    }
}

/// Presents the host's groups in the same row and timer order as its editor.
private struct GroupPicker: View {
    @ObservedObject var model: RiValT_ObservableModel
    let close: () -> Void
    @State private var requestedGroup: RiValT_RemoteState.GroupSummary?
    @State private var didCenterSelection = false

    private var initialScrollTarget: UUID? {
        guard !didCenterSelection, let snapshot = model.snapshot, let groups = snapshot.selectableGroups else { return nil }
        // Leave room below the selection to center it when it falls at the end of an incoming page.
        let rows = model.hasMoreGroups ? groups.dropLast(2) : groups[...]
        return rows.first { $0.number == snapshot.groupNumber }?.id
    }

    var body: some View {
        ScrollViewReader { proxy in
            groupList
                .task(id: initialScrollTarget) {
                    guard let id = initialScrollTarget else { return }
                    // Let the presented list lay out its rows before positioning the selection.
                    await Task.yield()
                    guard !Task.isCancelled else { return }
                    proxy.scrollTo(id, anchor: .center)
                    didCenterSelection = true
                }
        }
        .navigationTitle(watchText("SLUG-WATCH-SELECT-GROUP"))
        .onChange(of: model.snapshot?.stamp) {
            guard let snapshot = model.snapshot, snapshot.selectableGroups != nil else { close(); return }
            if snapshot.groupNumber == requestedGroup?.number, snapshot.timerNumber == 1, !model.isSendingCommand, !model.commandRejected {
                close()
            } else if !model.isSendingCommand {
                requestedGroup = nil
            }
        }
    }

    private var groupList: some View {
        List {
            if let snapshot = model.snapshot, let groups = snapshot.selectableGroups {
                ForEach(groups) { group in
                    let selected = group.number == snapshot.groupNumber
                    Button {
                        requestedGroup = group
                        model.send(command: .selectGroup(group.id), for: snapshot)
                    } label: {
                        HStack {
                            timerStrip(group.presetPhases, selectedNumber: selected ? snapshot.timerNumber : nil)
                            Spacer(minLength: 2)
                            Text(verbatim: RiValT_ComplicationState.clockText(group.totalDuration))
                                .monospacedDigit()
                                .foregroundStyle(.white)
                                .lineLimit(1)
                                .minimumScaleFactor(0.65)
                        }
                    }
                    .listRowBackground(RoundedRectangle(cornerRadius: 12, style: .continuous)
                        .fill(selected ? Color.accentColor : Color(white: 0.13)))
                    .accessibilityLabel(String.localizedStringWithFormat(watchText("SLUG-ACC-WATCH-GROUP"), group.number, group.presetPhases.count))
                    .accessibilityValue(Duration.seconds(group.totalDuration).formatted(.units(width: .wide)))
                    .accessibilityAddTraits(selected ? .isSelected : [])
                    .disabled(model.isSendingCommand)
                    .id(group.id)
                }
            }
        }
    }

    /// Keeps the preset colors on the same dark surface when the row is highlighted.
    private func timerStrip(_ phases: [RiValT_RemoteState.PresetPhase], selectedNumber: Int?) -> some View {
        let box = RoundedRectangle(cornerRadius: 6, style: .continuous)
        let square = RoundedRectangle(cornerRadius: 2.5, style: .continuous)
        return HStack(spacing: 3) {
            ForEach(phases.indices, id: \.self) { index in
                let phase = phases[index]
                let selected = index + 1 == selectedNumber
                square.fill(Color(selected ? "Selected-Cell-Background" : phase.fillColorName))
                    .overlay {
                        if selected { square.strokeBorder(Color(phase.selectedColorName), lineWidth: 2) }
                    }
                    .frame(width: 13, height: 13)
            }
        }
        .padding(.leading, 5)
        .frame(width: 71, height: 25, alignment: .leading)
        .background(box.fill(Color("Selected-Cell-Background")))
        .overlay { box.strokeBorder(.white.opacity(0.22), lineWidth: 1) }
        .environment(\.colorScheme, .dark)
    }
}

/// A reset forgets RVT's selected device without changing the system Bluetooth pairing.
private struct ResetPairingButton: View {
    @ObservedObject private var bluetooth = RiValT_BluetoothRemote.shared
    @State private var confirming = false
    let onReset: () -> Void

    var body: some View {
        Button(watchText("SLUG-WATCH-RESET-PAIRING"), role: .destructive) {
            confirming = true
        }
        .alert(watchText("SLUG-WATCH-RESET-PAIRING"), isPresented: $confirming) {
            Button(watchText("SLUG-WATCH-RESET-PAIRING"), role: .destructive) {
                bluetooth.resetPairing()
                onReset()
            }
            Button(watchText("SLUG-CANCEL-BUTTON-TEXT"), role: .cancel) { }
        } message: {
            Text(verbatim: String(format: watchText("SLUG-WATCH-RESET-PAIRING-MESSAGE"), bluetooth.hostName))
        }
    }
}

/// One saved shortcut or nearby device. Swiping a saved row forgets only that host.
private struct TimerDeviceRow: View {
    @ObservedObject private var bluetooth = RiValT_BluetoothRemote.shared
    @State private var confirming = false
    let device: RiValT_BluetoothRemote.Device
    let canForget: Bool
    let close: () -> Void

    var body: some View {
        let selected = bluetooth.usesBluetooth && bluetooth.selectedDeviceID == device.id
        Button {
            bluetooth.selectDevice(device)
            close()
        } label: {
            Label(device.name, systemImage: selected ? "checkmark" : device.kind.symbol)
        }
        .accessibilityLabel(String(format: watchText("SLUG-ACC-WATCH-HOST-LABEL"), device.kind.displayName, device.name))
        .accessibilityHint("SLUG-ACC-WATCH-HOST-HINT")
        .accessibilityAddTraits(selected ? .isSelected : [])
        .swipeActions(allowsFullSwipe: false) {
            if canForget {
                Button(role: .destructive) {
                    confirming = true
                } label: {
                    Label(watchText("SLUG-WATCH-FORGET"), systemImage: "trash")
                }
            }
        }
        .alert(watchText("SLUG-WATCH-FORGET"), isPresented: $confirming) {
            Button(watchText("SLUG-WATCH-FORGET"), role: .destructive) {
                bluetooth.forgetDevice(device.id)
            }
            Button(watchText("SLUG-CANCEL-BUTTON-TEXT"), role: .cancel) { }
        } message: {
            let key = selected ? "SLUG-WATCH-RESET-PAIRING-MESSAGE" : "SLUG-WATCH-FORGET-MESSAGE"
            Text(verbatim: String(format: watchText(key), device.name))
        }
    }
}

/// Both the picker and the recovery screen can switch directly to a saved timer.
private struct DeviceShortcuts: View {
    @ObservedObject private var bluetooth = RiValT_BluetoothRemote.shared
    let alternativesOnly: Bool
    let close: () -> Void

    var body: some View {
        if bluetooth.usesBluetooth || !alternativesOnly {
            Button {
                self.bluetooth.selectPhone()
                self.close()
            } label: {
                Label("iPhone", systemImage: self.bluetooth.usesBluetooth ? "iphone" : "checkmark")
            }
            .accessibilityLabel("SLUG-ACC-WATCH-IPHONE-LABEL")
            .accessibilityHint("SLUG-ACC-WATCH-IPHONE-HINT")
            .accessibilityAddTraits(self.bluetooth.usesBluetooth ? [] : .isSelected)
        }
        ForEach(bluetooth.savedDevices) { device in
            if !alternativesOnly || !bluetooth.usesBluetooth || bluetooth.selectedDeviceID != device.id {
                TimerDeviceRow(device: device, canForget: !alternativesOnly, close: close)
            }
        }
    }
}

/// The paired iPhone and saved hosts are available before starting a new search.
private struct DevicePicker: View {
    @ObservedObject private var bluetooth = RiValT_BluetoothRemote.shared
    let close: () -> Void

    var body: some View {
        List {
            DeviceShortcuts(alternativesOnly: false, close: close)
            Button {
                self.bluetooth.browse()
            } label: {
                Label(watchText("SLUG-FIND-DEVICES"), systemImage: "antenna.radiowaves.left.and.right")
            }
            .accessibilityLabel("SLUG-ACC-WATCH-FIND-DEVICES-LABEL")
            .accessibilityHint("SLUG-ACC-WATCH-FIND-DEVICES-HINT")
            if self.bluetooth.isBrowsing {
                ForEach(self.bluetooth.newDevices) { device in
                    TimerDeviceRow(device: device, canForget: false, close: self.close)
                }
            }
            if self.bluetooth.usesBluetooth || self.bluetooth.isBrowsing {
                if !self.bluetooth.status.isEmpty {
                    Text(verbatim: self.bluetooth.status)
                        .font(.footnote)
                        .foregroundStyle(.secondary)
                }
                if self.bluetooth.usesBluetooth {
                    ResetPairingButton { }
                }
            }
        }
        .navigationTitle(watchText("SLUG-WATCH-DEVICES-TITLE"))
        .onDisappear { self.bluetooth.endBrowsing() }
    }
}

private extension RiValT_RemoteState.HostScreen {
    /// Identifies the editor even when its selected timer has no duration.
    var editorLabel: Label<Text, Image>? {
        switch self {
        case .groupEditor: return Label(watchText("SLUG-WATCH-GROUP-EDITOR"), systemImage: "rectangle.grid.1x2")
        case .timerEditor: return Label(watchText("SLUG-WATCH-TIMER-EDITOR"), systemImage: "pencil")
        case .runningTimer: return nil
        }
    }
}

private extension RiValT_WatchDelegate.Phase {
    /// The localized name of the phase displayed next to the time.
    var title: String {
        switch self {
        case .ready:       return watchText("SLUG-READY")
        case .countdown:   return watchText("SLUG-COUNTDOWN")
        case .warning:     return watchText("SLUG-WARNING")
        case .final:       return watchText("SLUG-FINAL")
        case .paused:      return watchText("SLUG-PAUSED")
        case .alarm:       return watchText("SLUG-ALARM")
        case .unavailable: return watchText("SLUG-SYNCING")
        }
    }

    /// The display color for the current countdown phase.
    var color: Color {
        switch self {
        case .countdown:        return Color("Start-Color")
        case .warning:          return Color("Warn-Color")
        case .final, .alarm:    return Color("Final-Color")
        case .paused:           return Color("Paused-Color")
        default:                return .primary
        }
    }

    /// The SF Symbol name used to identify the phase.
    var symbol: String {
        switch self {
        case .ready:       return "timer"
        case .countdown:   return "play.fill"
        case .warning:     return "exclamationmark.triangle.fill"
        case .final:       return "hourglass.bottomhalf.filled"
        case .paused:      return "pause.fill"
        case .alarm:       return "bell.fill"
        case .unavailable: return "arrow.triangle.2.circlepath"
        }
    }
}

private extension RiValT_WatchDelegate.TimerOperation {
    /// The localized VoiceOver name of the timer action.
    var spokenLabel: Text {
        switch self {
        case .start:       Text("SLUG-ACC-PLAY-LABEL")
        case .resume:      Text("SLUG-ACC-RESUME-LABEL")
        case .pause:       Text("SLUG-ACC-PAUSE-LABEL")
        case .stop:        Text("SLUG-ACC-STOP-LABEL")
        case .reset:       Text("SLUG-ACC-REWIND-LABEL")
        case .rewindGroup: Text("SLUG-ACC-WATCH-REWIND-GROUP-LABEL")
        case .fastForward: Text("SLUG-ACC-WATCH-FORWARD-LABEL")
        }
    }

    /// The localized VoiceOver description of what the action will do.
    var spokenHint: Text {
        switch self {
        case .start:       Text("SLUG-ACC-PLAY-HINT")
        case .resume:      Text("SLUG-ACC-RESUME-HINT")
        case .pause:       Text("SLUG-ACC-PAUSE-HINT")
        case .stop:        Text("SLUG-ACC-WATCH-STOP-HINT")
        case .reset:       Text("SLUG-ACC-WATCH-REWIND-HINT")
        case .rewindGroup: Text("SLUG-ACC-WATCH-REWIND-GROUP-HINT")
        case .fastForward: Text("SLUG-ACC-WATCH-FORWARD-HINT")
        }
    }

    /// The localized title and system image shown on an action button.
    var label: Label<Text, Image> {
        switch self {
        case .start:       return Label(watchText("SLUG-START"), systemImage: "play.fill")
        case .resume:      return Label(watchText("SLUG-RESUME"), systemImage: "play.fill")
        case .pause:       return Label(watchText("SLUG-PAUSE"), systemImage: "pause.fill")
        case .stop:        return Label(watchText("SLUG-STOP"), systemImage: "stop.fill")
        case .reset:       return Label(watchText("SLUG-REWIND"), systemImage: "backward.end.fill")
        case .rewindGroup: return Label(watchText("SLUG-ACC-WATCH-REWIND-GROUP-LABEL"), systemImage: "backward.end.fill")
        case .fastForward: return Label(watchText("SLUG-FORWARD"), systemImage: "forward.end.fill")
        }
    }
}
