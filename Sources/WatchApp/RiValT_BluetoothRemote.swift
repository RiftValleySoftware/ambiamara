/*
 © Copyright 2026, The Great Rift Valley Software Company. All rights reserved.
 This code is proprietary and is not licensed for reuse.
 */

import CoreBluetooth
import Combine
import Foundation

extension RiValT_BluetoothRemotePacket.HostKind {
    var displayName: String { self == .mac ? "Mac" : "iPad" }
    var symbol: String { self == .mac ? "desktopcomputer" : "ipad" }
}

/// Discovers iPad and Mac hosts and connects to the selected timer.
/// GATT indications carry replies and change hints; each request is applied only by the host.
final class RiValT_BluetoothRemote: NSObject, ObservableObject {
    /// The transport shared by the timer delegate and the app's remote settings.
    static let shared = RiValT_BluetoothRemote()

    #if DEBUG && targetEnvironment(simulator)
    private let simulator = RiValT_SimulatorRemote()
    #endif

    /// Shared device identifiers and packet framing for the Bluetooth link.
    private typealias Packet = RiValT_BluetoothRemotePacket

    /// The current assembly for fragments received from the remote device.
    private var incoming = Packet.Assembly()

    typealias HostKind = RiValT_BluetoothRemotePacket.HostKind

    /// The identity and advertised name of a host discovered by the Watch.
    struct Device: Identifiable, Codable, Equatable {
        /// Core Bluetooth's identifier for this peripheral.
        let id: UUID
        let kind: HostKind
        /// The label shown for this device in the picker.
        let name: String
    }

    /// Paused attempts need an explicit retry, even if the radio comes back or a scan finds the host.
    private enum Connection { case idle, connecting, reconnecting, connected, paused }
    @Published private var connection = Connection.idle
    var isConnected: Bool { connection == .connected }
    var isPairing: Bool { connection == .connecting || connection == .reconnecting }
    var isRecovering: Bool { connection == .reconnecting || connection == .paused }

    /// Keep the original preference keys so saved iPads survive the update.
    private let defaults: UserDefaults
    private static let savedDevicesKey = "remote.savedDevices"
    /// A shortcut identifies a host. Each connection still needs the host's approval.
    @Published private(set) var savedDevices = [Device]()
    @Published private(set) var usesBluetooth: Bool
    @Published private(set) var selectedDeviceKind: HostKind
    @Published private(set) var selectedDeviceID: UUID?
    @Published private(set) var selectedDeviceName: String?
    var hostName: String { selectedDeviceName ?? selectedDeviceKind.displayName }

    /// The devices found during the current device scan.
    @Published private(set) var devices = [Device]()
    /// Saved hosts already have their own rows, including while the paired iPhone is selected.
    var newDevices: [Device] {
        devices.filter { device in !savedDevices.contains { $0.id == device.id } }
    }
    /// The localized scan, connection, or pairing status shown on the Watch.
    @Published private(set) var status = ""

    /// One deadline spans discovery, subscription, approval and any intervening retries.
    private let pairingTimeout: TimeInterval
    private static let expiryKey = "remote.pairingExpiry"
    @Published private(set) var pairingExpiresAt: Date?
    private var expiryWork: DispatchWorkItem?
    private var retryDelay: TimeInterval = 1

    private let makeManager: (CBCentralManagerDelegate) -> CBCentralManager?

    init(defaults: UserDefaults = .standard, pairingTimeout: TimeInterval = 60,
         makeManager: @escaping (CBCentralManagerDelegate) -> CBCentralManager? = { CBCentralManager(delegate: $0, queue: .main) }) {
        self.defaults = defaults
        self.pairingTimeout = pairingTimeout
        self.makeManager = makeManager
        usesBluetooth = defaults.bool(forKey: "remote.useIPad")
        selectedDeviceKind = defaults.string(forKey: "remote.hostKind").flatMap(HostKind.init(rawValue:)) ?? .iPad
        selectedDeviceID = defaults.string(forKey: "remote.iPadID").flatMap(UUID.init(uuidString:))
        selectedDeviceName = defaults.string(forKey: "remote.iPadName")
        super.init()
        if let data = defaults.data(forKey: Self.savedDevicesKey) {
            savedDevices = (try? PropertyListDecoder().decode([Device].self, from: data)) ?? []
        } else {
            // Older versions stored only the most recent choice, even after switching to iPhone.
            // Write an empty list too so a future cancelled attempt cannot be mistaken for a legacy host.
            storeDevices(selectedDeviceID.map { [Device(id: $0, kind: selectedDeviceKind, name: hostName)] } ?? [])
        }
    }

    private func storeDevices(_ devices: [Device]) {
        guard let data = try? PropertyListEncoder().encode(devices) else { return }
        savedDevices = devices
        defaults.set(data, forKey: Self.savedDevicesKey)
    }

    /// Keep a stable list in pairing order. Scanning or trying an unapproved device never adds it.
    func receivedReady(from id: UUID) {
        checkPairingDeadline()
        guard usesBluetooth, isPairing, id == selectedDeviceID else { return }
        let device = Device(id: id, kind: selectedDeviceKind, name: hostName)
        if let index = savedDevices.firstIndex(where: { $0.id == id }) {
            if savedDevices[index] != device {
                var updated = savedDevices
                updated[index] = device
                storeDevices(updated)
            }
        } else {
            storeDevices(savedDevices + [device])
        }
        cancelPendingAttempts()
        reportedWatchName = nil
        status = ""
        connection = .connected
        onConnectionChange?()
    }

    /// Notifies the timer delegate that the host asked for a fresh snapshot.
    var onChange: (() -> Void)?
    /// Notifies the timer delegate that link or device selection state changed.
    var onConnectionChange: (() -> Void)?

    /// The Core Bluetooth central manager used to discover and connect to timer hosts.
    private var manager: CBCentralManager?
    /// Recently discovered peripherals keyed by their Bluetooth identifiers.
    private var discovered = [UUID: CBPeripheral]()
    /// The peripheral connecting to or serving the Watch.
    private var peer: CBPeripheral?
    /// The characteristic used to send requests and receive indications.
    private var channel: CBCharacteristic?
    /// Whether the device picker is actively requesting a scan.
    @Published private(set) var isBrowsing = false
    /// The request fragments awaiting acknowledged writes.
    private var outgoing = [Data]()
    /// The packet identifier used to match a reply to the current request.
    private var requestID = UInt32.zero
    /// The last Watch name acknowledged by the host on this connection.
    private var reportedWatchName: String?
    /// The completion callback for the current request's reply.
    private var onReply: (([String: Any]) -> Void)?
    /// The completion callback for a timed-out or failed request.
    private var onFailure: (() -> Void)?
    /// The pending deadline for the current request.
    private var timeout: DispatchWorkItem?
    /// The scheduled reconnect after a dropped peripheral connection.
    private var retry: DispatchWorkItem?

    /// Initializes the central manager or resumes discovery when browsing or using a Bluetooth host.
    func activate() {
        guard usesBluetooth || isBrowsing else { return }
        beginPairingIfNeeded()
        #if DEBUG && targetEnvironment(simulator)
        if simulator != nil, usesBluetooth {
            if let selectedDeviceID {
                receivedReady(from: selectedDeviceID)
            } else if !isConnected {
                connection = .connected
                onConnectionChange?()
            }
            return
        }
        #endif
        if manager == nil {
            manager = makeManager(self)
        } else if let manager, manager.state != .poweredOn {
            centralManagerDidUpdateState(manager)
        } else {
            discover()
        }
    }

    /// Starts a device scan and clears stale results while retaining the currently connected device.
    func browse() {
        if !isBrowsing {
            devices.removeAll { $0.id != peer?.identifier }
            discovered = discovered.filter { $0.key == peer?.identifier }
        }
        isBrowsing = true
        activate()
    }

    private func beginPairingIfNeeded() {
        guard usesBluetooth, selectedDeviceID != nil, connection == .idle else { return }
        connection = .connecting
        startPairingDeadline()
        if isPairing { showConnectionStatus() }
    }

    /// Count time asleep. If watchOS relaunches us mid-attempt, use the same host's original expiry.
    private func startPairingDeadline() {
        guard let key = selectedDeviceID?.uuidString else { return }
        let saved = defaults.dictionary(forKey: Self.expiryKey)?[key] as? Date
        let limit = Date().addingTimeInterval(pairingTimeout)
        let expiry = min(saved ?? limit, limit)
        pairingExpiresAt = expiry
        if saved == nil {
            defaults.set([key: expiry], forKey: Self.expiryKey)
        } else {
            connection = .reconnecting
        }
        checkPairingDeadline()
        guard isPairing else { return }
        let work = DispatchWorkItem { [weak self] in self?.checkPairingDeadline() }
        expiryWork = work
        let remaining = max(0, expiry.timeIntervalSinceNow)
        DispatchQueue.main.asyncAfter(wallDeadline: .now() + remaining, execute: work)
    }

    /// A suspended Watch app may not process its scheduled callback until after the wrist is raised.
    func checkPairingDeadline(at now: Date = Date()) {
        guard isPairing, let pairingExpiresAt, now >= pairingExpiresAt else { return }
        pauseConnection(NSLocalizedString("SLUG-WATCH-PAIR-TIMEOUT", comment: ""), keepExpiry: true)
    }

    /// A lost service starts one retry window. Repeated failures must not extend it.
    func hostBecameUnavailable(_ id: UUID) {
        guard usesBluetooth, id == selectedDeviceID, isConnected || isPairing else { return }
        connection = .reconnecting
        if pairingExpiresAt == nil { startPairingDeadline() }
        if isPairing { showConnectionStatus() }
    }

    /// Keep the reason for a lost link visible while Core Bluetooth tries to restore it.
    private func showConnectionStatus() {
        if connection == .reconnecting {
            status = NSLocalizedString("SLUG-WATCH-REMOTE-UNAVAILABLE", comment: "")
        } else {
            status = String(format: NSLocalizedString("SLUG-CONNECTING", comment: ""), hostName)
        }
    }

    private func cancelPendingAttempts(keepExpiry: Bool = false) {
        expiryWork?.cancel()
        expiryWork = nil
        pairingExpiresAt = nil
        if !keepExpiry { defaults.removeObject(forKey: Self.expiryKey) }
        retry?.cancel()
        retry = nil
        retryDelay = 1
    }

    private func pauseConnection(_ message: String, keepExpiry: Bool = false) {
        manager?.stopScan()
        isBrowsing = false
        status = message
        clearPeer(next: .paused, keepExpiry: keepExpiry)
    }

    /// Stop a pending link without erasing the device the wearer chose.
    func cancelPairing() {
        guard isPairing else { return }
        pauseConnection(NSLocalizedString("SLUG-WATCH-PAIR-CANCELLED", comment: ""))
    }

    /// Forgetting an inactive device must not interrupt the current host.
    func forgetDevice(_ id: UUID) {
        if savedDevices.contains(where: { $0.id == id }) {
            storeDevices(savedDevices.filter { $0.id != id })
        }
        devices.removeAll { $0.id == id }
        discovered[id] = nil
        guard selectedDeviceID == id else { return }
        clearSelection()
        if usesBluetooth { selectPhone() }
    }

    private func clearSelection() {
        selectedDeviceID = nil
        selectedDeviceName = nil
        selectedDeviceKind = .iPad
        for key in ["remote.iPadID", "remote.iPadName", "remote.hostKind"] {
            defaults.removeObject(forKey: key)
        }
    }

    /// Reset only the selected host, leaving other saved devices available for the next switch.
    func resetPairing() {
        if let selectedDeviceID {
            forgetDevice(selectedDeviceID)
        } else {
            clearSelection()
            selectPhone()
        }
        releaseCentral()
    }

    /// Discard only Core Bluetooth's live objects. A restarted host may have a new service.
    private func releaseCentral() {
        if manager?.isScanning == true { manager?.stopScan() }
        manager?.delegate = nil
        manager = nil
        devices.removeAll()
        discovered.removeAll()
    }

    /// Retry with a fresh central, preserving the selection and every saved shortcut.
    func retryConnection() {
        guard usesBluetooth else { return }
        isBrowsing = false
        clearPeer()
        releaseCentral()
        activate()
    }

    /// Stops device browsing and keeps scanning only when needed to reconnect to the selected host.
    func endBrowsing() {
        isBrowsing = false
        if !isPairing || peer != nil { manager?.stopScan() }
        if !usesBluetooth { status = "" }
    }

    /// Switches to the paired iPhone and closes the Bluetooth link.
    func selectPhone() {
        isBrowsing = false
        usesBluetooth = false
        defaults.set(false, forKey: "remote.useIPad")
        manager?.stopScan()
        clearPeer()
        status = ""
    }

    /// Persists the chosen host, resets the old link, and begins connecting.
    func selectDevice(_ device: Device) {
        if usesBluetooth, peer?.identifier == device.id, isConnected { return }
        let retryingSelection = usesBluetooth && !isConnected && selectedDeviceID == device.id
        isBrowsing = false
        usesBluetooth = true
        defaults.set(true, forKey: "remote.useIPad")
        selectedDeviceKind = device.kind
        selectedDeviceID = device.id
        selectedDeviceName = device.name
        defaults.set(device.id.uuidString, forKey: "remote.iPadID")
        defaults.set(device.name, forKey: "remote.iPadName")
        defaults.set(device.kind.rawValue, forKey: "remote.hostKind")
        // The connection callback selects the complication source. Publish the new identity first.
        clearPeer()
        if retryingSelection { releaseCentral() }
        // A saved row can be tapped before the user has ever opened discovery on this launch.
        activate()
    }

    /// Connects to the saved peripheral when available and scans when browsing or searching for it.
    private func discover() {
        guard usesBluetooth || isBrowsing, let manager, manager.state == .poweredOn else { return }
        checkPairingDeadline()
        beginPairingIfNeeded()
        if isPairing, peer == nil, let selectedDeviceID,
           let saved = discovered[selectedDeviceID] ?? manager.retrievePeripherals(withIdentifiers: [selectedDeviceID]).first {
            peer = saved
            saved.delegate = self
            manager.connect(saved)
            showConnectionStatus()
        }
        if isBrowsing || (isPairing && peer == nil) {
            if peer == nil && isBrowsing && devices.isEmpty { status = NSLocalizedString("SLUG-LOOKING-FOR-DEVICES", comment: "") }
            manager.scanForPeripherals(withServices: HostKind.services)
        } else {
            manager.stopScan()
        }
    }

    /// Clears the current peripheral, cancels its connection, and fails any request in flight.
    private func clearPeer(next: Connection = .idle, keepExpiry: Bool = false) {
        cancelPendingAttempts(keepExpiry: keepExpiry)
        let previous = peer
        previous?.delegate = nil
        peer = nil
        channel = nil
        connection = next
        if let previous, manager?.state == .poweredOn { manager?.cancelPeripheralConnection(previous) }
        failRequest()
        onConnectionChange?()
    }

    /// Releases a disconnected peer and schedules discovery again if automatic retry is allowed.
    private func reconnect(after peripheral: CBPeripheral) {
        guard peer === peripheral else { return }
        peripheral.delegate = nil
        peer = nil
        channel = nil
        if isConnected { hostBecameUnavailable(peripheral.identifier) }
        failRequest()
        onConnectionChange?()
        guard isPairing else { return }
        showConnectionStatus()
        retry?.cancel()
        let item = DispatchWorkItem { [weak self] in self?.discover() }
        retry = item
        DispatchQueue.main.asyncAfter(deadline: .now() + retryDelay, execute: item)
        retryDelay = min(8, retryDelay * 2)
    }

    /// Sends a single framed request and calls the matching reply or failure handler.
    func request(_ message: [String: Any], watchName: String, reply: @escaping ([String: Any]) -> Void, failure: @escaping () -> Void) {
        #if DEBUG && targetEnvironment(simulator)
        if let simulator, usesBluetooth {
            simulator.request(message, reply: reply, failure: failure)
            return
        }
        #endif
        guard usesBluetooth, isConnected, onReply == nil, let peer, let channel else {
            failure()
            return
        }
        var packet = message
        if watchName != reportedWatchName { packet[Packet.watchNameKey] = watchName }
        guard let data = Packet.encode(packet) else {
            failure()
            return
        }
        requestID = UInt32.random(in: 1...UInt32.max)
        // Short writes, each acknowledged by the host, avoid opaque long-write offsets.
        outgoing = Packet.frames(data, id: requestID, mtu: min(peer.maximumWriteValueLength(for: .withResponse),
                                                             peer.maximumWriteValueLength(for: .withoutResponse)))
        guard !outgoing.isEmpty else { failure(); return }
        onReply = { [weak self] response in
            self?.reportedWatchName = watchName
            reply(response)
        }
        onFailure = failure
        let item = DispatchWorkItem { [weak self] in self?.failRequest() }
        timeout = item
        DispatchQueue.main.asyncAfter(deadline: .now() + 4, execute: item)
        peer.writeValue(outgoing.removeFirst(), for: channel, type: .withResponse)
    }

    /// Cancels the deadline and clears the assembly, fragments, and handlers for the finished request.
    private func finishRequest() {
        timeout?.cancel()
        timeout = nil
        onReply = nil
        onFailure = nil
        incoming = Packet.Assembly()
        outgoing.removeAll()
    }

    /// Clears the request before notifying its failure handler.
    private func failRequest() {
        let callback = onFailure
        finishRequest()
        callback?()
    }
}

extension RiValT_BluetoothRemote: CBCentralManagerDelegate, CBPeripheralDelegate {
    /// Resumes discovery when Bluetooth powers on or clears the link and displays the unavailable state.
    func centralManagerDidUpdateState(_ central: CBCentralManager) {
        guard central === manager else { return }
        if central.state == .poweredOn { discover(); return }
        devices = []
        discovered = [:]
        if connection == .paused && !isBrowsing { return }
        // A transient radio reset must not grant another minute on every wake.
        if let peer { reconnect(after: peer) }
        guard usesBluetooth || isBrowsing else { return }
        status = NSLocalizedString(central.state == .unauthorized ? "SLUG-WATCH-REMOTE-PERMISSION" : "SLUG-WATCH-REMOTE-RADIO", comment: "")
    }

    /// Adds a discovered host to the picker and connects when it matches the saved selection.
    func centralManager(_ central: CBCentralManager, didDiscover peripheral: CBPeripheral,
                        advertisementData: [String: Any], rssi RSSI: NSNumber) {
        guard central === manager, isPairing || isBrowsing, let kind = HostKind.advertised(in: advertisementData) else { return }
        let name = advertisementData[CBAdvertisementDataLocalNameKey] as? String ?? peripheral.name ?? kind.displayName
        discovered[peripheral.identifier] = peripheral
        if !devices.contains(where: { $0.id == peripheral.identifier }) {
            devices.append(Device(id: peripheral.identifier, kind: kind, name: name))
            if !isPairing { status = "" }
        }
        if isPairing, peripheral.identifier == selectedDeviceID, peer == nil { discover() }
    }

    /// Discovers the RVT service on the selected host after connecting.
    func centralManager(_ central: CBCentralManager, didConnect peripheral: CBPeripheral) {
        guard central === manager, peripheral === peer else { return }
        peripheral.discoverServices([selectedDeviceKind.serviceID])
    }
    /// Schedules reconnection if the selected peripheral fails to connect.
    func centralManager(_ central: CBCentralManager, didFailToConnect peripheral: CBPeripheral, error: Error?) {
        if central === manager { reconnect(after: peripheral) }
    }
    /// Schedules reconnection after losing the selected peripheral.
    func centralManager(_ central: CBCentralManager, didDisconnectPeripheral peripheral: CBPeripheral, error: Error?) {
        if central === manager { reconnect(after: peripheral) }
    }

    /// Finds the host service and requests discovery of its control characteristic.
    func peripheral(_ peripheral: CBPeripheral, didDiscoverServices error: Error?) {
        guard peripheral === peer else { return }
        guard error == nil, let service = peripheral.services?.first(where: { $0.uuid == selectedDeviceKind.serviceID }) else {
            if error == nil { hostBecameUnavailable(peripheral.identifier) }
            manager?.cancelPeripheralConnection(peripheral)
            return
        }
        peripheral.discoverCharacteristics([Packet.channelID], for: service)
    }
    /// Reconnects when the selected host invalidates the timer service.
    func peripheral(_ peripheral: CBPeripheral, didModifyServices invalidatedServices: [CBService]) {
        if peripheral === peer, invalidatedServices.contains(where: { $0.uuid == selectedDeviceKind.serviceID }) {
            hostBecameUnavailable(peripheral.identifier)
            manager?.cancelPeripheralConnection(peripheral)
            reconnect(after: peripheral)
        }
    }
    /// Subscribes to indications on the selected host's control characteristic.
    func peripheral(_ peripheral: CBPeripheral, didDiscoverCharacteristicsFor service: CBService, error: Error?) {
        guard peripheral === peer else { return }
        guard error == nil, let characteristic = service.characteristics?.first(where: { $0.uuid == Packet.channelID }) else {
            manager?.cancelPeripheralConnection(peripheral)
            return
        }
        channel = characteristic
        peripheral.setNotifyValue(true, for: characteristic)
    }
    /// Handles a failed subscription and requires a manual retry after authentication or pairing errors.
    func peripheral(_ peripheral: CBPeripheral, didUpdateNotificationStateFor characteristic: CBCharacteristic, error: Error?) {
        guard peripheral === peer, characteristic === channel else { return }
        if let error = error as NSError? {
            // Retry link losses automatically, but wait for a user action after a pairing failure.
            let attErrors: [CBATTError.Code] = [.insufficientAuthentication, .insufficientAuthorization, .insufficientEncryption, .insufficientEncryptionKeySize]
            let pairingErrors: [CBError.Code] = [.peerRemovedPairingInformation, .encryptionTimedOut, .tooManyLEPairedDevices]
            if (error.domain == CBATTErrorDomain && attErrors.contains { $0.rawValue == error.code })
                || (error.domain == CBErrorDomain && pairingErrors.contains { $0.rawValue == error.code }) {
                pauseConnection(NSLocalizedString("SLUG-WATCH-PAIR-FAILED", comment: ""))
                return
            }
        }
        if error != nil || !characteristic.isNotifying {
            manager?.cancelPeripheralConnection(peripheral)
        }
    }
    /// Sends the next request fragment after a write is acknowledged or fails the exchange.
    func peripheral(_ peripheral: CBPeripheral, didWriteValueFor characteristic: CBCharacteristic, error: Error?) {
        guard peripheral === peer, characteristic === channel, onReply != nil else { return }
        if error != nil { failRequest(); return }
        if !outgoing.isEmpty { peripheral.writeValue(outgoing.removeFirst(), for: characteristic, type: .withResponse) }
    }
    /// Handles authorization and change indications or completes the matching request from reply fragments.
    func peripheral(_ peripheral: CBPeripheral, didUpdateValueFor characteristic: CBCharacteristic, error: Error?) {
        guard peripheral === peer, characteristic === channel, error == nil, let frame = characteristic.value,
              let byte = frame.first, let code = Packet.Code(rawValue: byte) else { return }
        switch code {
        case .ready:
            receivedReady(from: peripheral.identifier)
        case .changed:
            if isConnected { onChange?() }
        case .authorization:
            guard frame.count == 5, let code = String(bytes: frame.dropFirst(), encoding: .ascii),
                  code.allSatisfy(\.isNumber) else { return }
            if isPairing { connection = .connecting }
            status = String(format: NSLocalizedString("SLUG-WATCH-CONFIRM-CODE", comment: ""), code, hostName)
        case .denied:
            pauseConnection(String(format: NSLocalizedString("SLUG-WATCH-ACCESS-DECLINED", comment: ""), hostName))
        default:
            guard let (id, message) = incoming.accept(frame), id == requestID, let callback = onReply else { return }
            finishRequest()
            callback(message)
        }
    }
}
