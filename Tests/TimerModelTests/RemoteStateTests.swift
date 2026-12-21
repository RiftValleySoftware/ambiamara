/*
 © Copyright 2026, The Great Rift Valley Software Company. All rights reserved.
 */

import CoreBluetooth
import XCTest

final class RemoteStateTests: XCTestCase {
    private typealias Remote = RiValT_RemoteState
    private let timerID = UUID()
    private let deadline = Date(timeIntervalSinceReferenceDate: 1_000)

    private func sample(id: UUID? = nil, phase: Remote.Phase = .countdown, remaining: Int = 12,
                        deadline: Date? = nil, commands: [Remote.TimerOperation] = [.pause, .stop]) -> Remote.Snapshot {
        Remote.Snapshot(timerID: id ?? timerID, groupNumber: 1, timerNumber: 1, groupSize: 3,
                        phase: phase, remaining: remaining, deadline: deadline, warning: 8, final: 3, commands: commands)
    }

    func testCatalystKeepsTheRemoteAvailableWhenAnotherAppHasFocus() {
        XCTAssertTrue(Remote.isAvailable(in: .foregroundActive, isMacCatalyst: true))
        XCTAssertTrue(Remote.isAvailable(in: .foregroundInactive, isMacCatalyst: true))
        XCTAssertTrue(Remote.isAvailable(in: .background, isMacCatalyst: true))
        XCTAssertTrue(Remote.isAvailable(in: .background, forComplication: true, isMacCatalyst: true))
        XCTAssertFalse(Remote.isAvailable(in: .unattached, isMacCatalyst: true))
        XCTAssertFalse(Remote.isAvailable(in: nil, isMacCatalyst: true))
    }

    func testMobileRemoteStillRequiresAnActiveSceneForCommands() {
        XCTAssertTrue(Remote.isAvailable(in: .foregroundActive, isMacCatalyst: false))
        XCTAssertFalse(Remote.isAvailable(in: .foregroundInactive, isMacCatalyst: false))
        XCTAssertFalse(Remote.isAvailable(in: .background, isMacCatalyst: false))
        XCTAssertTrue(Remote.isAvailable(in: .foregroundInactive, forComplication: true, isMacCatalyst: false))
        XCTAssertFalse(Remote.isAvailable(in: .background, forComplication: true, isMacCatalyst: false))
    }

    func testWatchIdentifiesMacAndLegacyIPadByServiceWithoutRelyingOnNames() {
        typealias Kind = RiValT_BluetoothRemotePacket.HostKind
        let legacyService = CBUUID(string: "0250A104-0738-42F6-BF10-847791B599CA")
        XCTAssertTrue(Kind.services.contains(legacyService))
        XCTAssertTrue(Kind.services.contains(Kind.mac.serviceID))
        XCTAssertEqual(Kind.advertised(in: [CBAdvertisementDataServiceUUIDsKey: [legacyService],
                                           CBAdvertisementDataLocalNameKey: "Mac-ABCD"]), .iPad)
        XCTAssertEqual(Kind.advertised(in: [CBAdvertisementDataServiceUUIDsKey: [Kind.mac.serviceID]]), .mac)
        XCTAssertEqual(Kind.advertised(in: [CBAdvertisementDataOverflowServiceUUIDsKey: [Kind.mac.serviceID]]), .mac)
        XCTAssertNil(Kind.advertised(in: [CBAdvertisementDataLocalNameKey: "Mac-ABCD"]))
    }

    func testComplicationSourcesStaySeparateWhenSwitchingBetweenMacAndIPad() {
        typealias Kind = RiValT_BluetoothRemotePacket.HostKind
        let id = UUID()
        XCTAssertEqual(Kind.iPad.complicationSource(id: nil), "ipad-unknown")
        XCTAssertEqual(Kind.iPad.complicationSource(id: id), "ipad-\(id.uuidString)")
        XCTAssertEqual(Kind.mac.complicationSource(id: id), "mac-\(id.uuidString)")
    }

    /// Keep saved-host tests separate from the app's Bluetooth preferences.
    private func remoteDefaults() throws -> UserDefaults {
        let suite = "RemoteStateTests.\(UUID().uuidString)"
        let defaults = try XCTUnwrap(UserDefaults(suiteName: suite))
        addTeardownBlock { defaults.removePersistentDomain(forName: suite) }
        return defaults
    }

    private func testLink(_ defaults: UserDefaults, timeout: TimeInterval = 60) -> RiValT_BluetoothRemote {
        RiValT_BluetoothRemote(defaults: defaults, pairingTimeout: timeout, makeManager: { _ in nil })
    }

    func testSavedHostsSurvivePhoneSelectionAndRelaunchWithoutDiscovery() throws {
        let defaults = try remoteDefaults()
        let link = testLink(defaults)
        let mac = RiValT_BluetoothRemote.Device(id: UUID(), kind: .mac, name: "Office")
        let pad = RiValT_BluetoothRemote.Device(id: UUID(), kind: .iPad, name: "Office")
        let otherMac = RiValT_BluetoothRemote.Device(id: UUID(), kind: .mac, name: "Office")
        for device in [mac, pad, otherMac, pad] {
            link.selectDevice(device)
            link.receivedReady(from: device.id)
        }
        link.selectPhone()
        var managerRequested = false
        let restored = RiValT_BluetoothRemote(defaults: defaults) { _ in
            managerRequested = true
            return nil
        }
        XCTAssertFalse(restored.usesBluetooth)
        XCTAssertEqual(restored.savedDevices, [mac, pad, otherMac])
        XCTAssertFalse(managerRequested)
        restored.selectDevice(mac)
        XCTAssertTrue(managerRequested)
        XCTAssertFalse(restored.isBrowsing)
        XCTAssertTrue(restored.isPairing)
        XCTAssertEqual(restored.selectedDeviceID, mac.id)
        XCTAssertEqual(restored.selectedDeviceKind, .mac)
        restored.cancelPairing()
        XCTAssertEqual(testLink(defaults).savedDevices, [mac, pad, otherMac])
    }

    func testOnlyTheCurrentApprovedHostIsAddedAndEachAppearsOnce() throws {
        let defaults = try remoteDefaults()
        let link = testLink(defaults)
        let mac = RiValT_BluetoothRemote.Device(id: UUID(), kind: .mac, name: "Mac-1234")
        let pad = RiValT_BluetoothRemote.Device(id: UUID(), kind: .iPad, name: "iPad")
        link.selectDevice(mac)
        link.selectDevice(pad)
        link.receivedReady(from: mac.id)
        XCTAssertTrue(link.isPairing)
        XCTAssertTrue(link.savedDevices.isEmpty)
        link.cancelPairing()
        link.receivedReady(from: pad.id)
        XCTAssertFalse(link.isConnected)
        XCTAssertTrue(testLink(defaults).savedDevices.isEmpty)
        let renamed = RiValT_BluetoothRemote.Device(id: mac.id, kind: .mac, name: "Desk")
        for host in [mac, renamed] {
            link.selectDevice(host)
            link.receivedReady(from: host.id)
        }
        XCTAssertEqual(testLink(defaults).savedDevices, [renamed])
    }

    func testUpgradePreservesLastBluetoothShortcutEvenWhenUsingPhone() throws {
        for kind in RiValT_BluetoothRemote.HostKind.allCases {
            let defaults = try remoteDefaults()
            let device = RiValT_BluetoothRemote.Device(id: UUID(), kind: kind, name: "Host")
            defaults.set(device.id.uuidString, forKey: "remote.iPadID")
            defaults.set(device.name, forKey: "remote.iPadName")
            if kind == .mac { defaults.set(kind.rawValue, forKey: "remote.hostKind") }
            let link = testLink(defaults)
            XCTAssertEqual(link.savedDevices, [device])
            XCTAssertFalse(link.usesBluetooth)
            link.forgetDevice(device.id)
            XCTAssertNil(link.selectedDeviceID)
            XCTAssertTrue(testLink(defaults).savedDevices.isEmpty)
        }
    }

    func testForgettingOneHostLeavesOtherDevicesAndTheirConnectionsAlone() throws {
        let defaults = try remoteDefaults()
        let link = testLink(defaults)
        let mac = RiValT_BluetoothRemote.Device(id: UUID(), kind: .mac, name: "Mac")
        let pad = RiValT_BluetoothRemote.Device(id: UUID(), kind: .iPad, name: "iPad")
        for device in [mac, pad] {
            link.selectDevice(device)
            link.receivedReady(from: device.id)
        }
        link.forgetDevice(mac.id)
        XCTAssertEqual(link.selectedDeviceID, pad.id)
        XCTAssertTrue(link.isConnected)
        XCTAssertEqual(testLink(defaults).savedDevices, [pad])
        link.selectDevice(mac)
        link.receivedReady(from: mac.id)
        link.resetPairing()
        XCTAssertFalse(link.usesBluetooth)
        XCTAssertEqual(testLink(defaults).savedDevices, [pad])
    }

    func testCancelKeepsTheSelectedMacAndStopsTheAttempt() throws {
        let defaults = try remoteDefaults()
        let link = testLink(defaults)
        let mac = RiValT_BluetoothRemote.Device(id: UUID(), kind: .mac, name: "Mac-1234")
        link.selectDevice(mac)
        XCTAssertTrue(link.isPairing)
        link.cancelPairing()
        XCTAssertFalse(link.isPairing)
        XCTAssertFalse(link.isConnected)
        XCTAssertFalse(link.isBrowsing)
        XCTAssertTrue(link.usesBluetooth)
        let saved = RiValT_BluetoothRemote(defaults: defaults)
        XCTAssertEqual(saved.selectedDeviceID, mac.id)
        XCTAssertEqual(saved.hostName, mac.name)
        XCTAssertEqual(saved.selectedDeviceKind, .mac)
        link.selectDevice(mac)
        XCTAssertTrue(link.isPairing)
        link.cancelPairing()
    }

    func testResetForgetsOnlyTheBluetoothSelectionAndReturnsToPhone() throws {
        let defaults = try remoteDefaults()
        defaults.set("preserve", forKey: "unrelated")
        let link = testLink(defaults)
        link.selectDevice(.init(id: UUID(), kind: .mac, name: "Mac-1234"))
        var changedToPhone = false
        link.onConnectionChange = { [weak link] in
            changedToPhone = link?.usesBluetooth == false && link?.selectedDeviceID == nil
        }
        link.resetPairing()
        XCTAssertTrue(changedToPhone)
        XCTAssertFalse(link.isPairing)
        XCTAssertTrue(link.devices.isEmpty)
        XCTAssertTrue(link.status.isEmpty)
        let saved = RiValT_BluetoothRemote(defaults: defaults)
        XCTAssertFalse(saved.usesBluetooth)
        XCTAssertNil(saved.selectedDeviceID)
        XCTAssertNil(saved.selectedDeviceName)
        XCTAssertNil(defaults.object(forKey: "remote.hostKind"))
        XCTAssertEqual(defaults.string(forKey: "unrelated"), "preserve")
    }

    func testUnansweredPairingTimesOutAndCanBeReset() throws {
        let link = testLink(try remoteDefaults(), timeout: 0.01)
        let device = RiValT_BluetoothRemote.Device(id: UUID(), kind: .iPad, name: "RVT-1234")
        link.selectDevice(device)
        let timedOut = expectation(description: "No approval received")
        link.onConnectionChange = { timedOut.fulfill() }
        wait(for: [timedOut], timeout: 2)
        link.onConnectionChange = nil
        XCTAssertFalse(link.isPairing)
        XCTAssertFalse(link.isConnected)
        XCTAssertEqual(link.selectedDeviceID, device.id)
        XCTAssertEqual(link.status, NSLocalizedString("SLUG-WATCH-PAIR-TIMEOUT", comment: ""))
        link.resetPairing()
        XCTAssertFalse(link.usesBluetooth)
    }

    func testWakingOrRelaunchingCannotExtendTheOriginalPairingDeadline() throws {
        let defaults = try remoteDefaults()
        let mac = RiValT_BluetoothRemote.Device(id: UUID(), kind: .mac, name: "Mac")
        var link = testLink(defaults)
        link.selectDevice(mac)
        link.receivedReady(from: mac.id)
        XCTAssertNil(link.pairingExpiresAt)
        link.hostBecameUnavailable(mac.id)
        let expiry = try XCTUnwrap(link.pairingExpiresAt)
        for remaining in [45.0, 20.0, 1.0] {
            link.checkPairingDeadline(at: expiry.addingTimeInterval(-remaining))
            link.hostBecameUnavailable(mac.id)
            link = testLink(defaults)
            link.activate()
            XCTAssertEqual(link.pairingExpiresAt, expiry)
            XCTAssertTrue(link.isPairing)
        }
        link.checkPairingDeadline(at: expiry)
        XCTAssertFalse(link.isPairing)
        XCTAssertNil(link.pairingExpiresAt)
        XCTAssertEqual(link.status, NSLocalizedString("SLUG-WATCH-PAIR-TIMEOUT", comment: ""))
        link.receivedReady(from: mac.id)
        XCTAssertFalse(link.isConnected)
        XCTAssertEqual(link.savedDevices, [mac])
    }

    func testExpiredAttemptDoesNotRestartOnLaunchAndOnlyExplicitRetryGetsANewMinute() throws {
        let defaults = try remoteDefaults()
        let pad = RiValT_BluetoothRemote.Device(id: UUID(), kind: .iPad, name: "iPad")
        let link = testLink(defaults, timeout: 0.01)
        link.selectDevice(pad)
        let timedOut = expectation(description: "Expired before relaunch")
        link.onConnectionChange = { timedOut.fulfill() }
        wait(for: [timedOut], timeout: 2)
        let restored = testLink(defaults)
        restored.activate()
        XCTAssertFalse(restored.isPairing)
        XCTAssertTrue(restored.isRecovering)
        XCTAssertEqual(restored.status, NSLocalizedString("SLUG-WATCH-PAIR-TIMEOUT", comment: ""))
        restored.retryConnection()
        XCTAssertTrue(restored.isPairing)
        XCTAssertGreaterThan(try XCTUnwrap(restored.pairingExpiresAt).timeIntervalSinceNow, 59)
        restored.receivedReady(from: pad.id)
        XCTAssertTrue(restored.isConnected)
        XCTAssertNil(restored.pairingExpiresAt)
    }

    func testUnavailableSavedHostCanBeRetriedAfterSwitchingToAnotherDevice() throws {
        let defaults = try remoteDefaults()
        let mac = RiValT_BluetoothRemote.Device(id: UUID(), kind: .mac, name: "Mac")
        let pad = RiValT_BluetoothRemote.Device(id: UUID(), kind: .iPad, name: "iPad")
        let link = testLink(defaults, timeout: 0.01)
        for device in [mac, pad] {
            link.selectDevice(device)
            link.receivedReady(from: device.id)
        }
        for (offline, available) in [(mac, pad), (pad, mac)] {
            link.selectDevice(offline)
            link.receivedReady(from: offline.id)
            link.hostBecameUnavailable(offline.id)
            XCTAssertTrue(link.isRecovering)
            XCTAssertTrue(link.isPairing)
            XCTAssertFalse(link.isConnected)
            XCTAssertEqual(link.status, NSLocalizedString("SLUG-WATCH-REMOTE-UNAVAILABLE", comment: ""))
            let timedOut = expectation(description: "Remote disabled on \(offline.name)")
            link.onConnectionChange = { timedOut.fulfill() }
            wait(for: [timedOut], timeout: 2)
            link.onConnectionChange = nil
            XCTAssertFalse(link.isConnected)
            XCTAssertFalse(link.isPairing)
            XCTAssertTrue(link.isRecovering)
            XCTAssertEqual(testLink(defaults).savedDevices, [mac, pad])
            link.selectDevice(available)
            link.receivedReady(from: offline.id)
            XCTAssertFalse(link.isConnected)
            link.receivedReady(from: available.id)
            link.hostBecameUnavailable(offline.id)
            XCTAssertFalse(link.isRecovering)
            XCTAssertTrue(link.isConnected)
            link.selectDevice(offline)
            link.receivedReady(from: offline.id)
            XCTAssertTrue(link.isConnected)
            XCTAssertFalse(link.isBrowsing)
            XCTAssertEqual(link.savedDevices, [mac, pad])
        }
    }

    func testSwitchingBeforeReconnectDeadlineCancelsRecoveryForTheOldHost() throws {
        let defaults = try remoteDefaults()
        let link = testLink(defaults, timeout: 0.01)
        let mac = RiValT_BluetoothRemote.Device(id: UUID(), kind: .mac, name: "Mac")
        let pad = RiValT_BluetoothRemote.Device(id: UUID(), kind: .iPad, name: "iPad")
        for device in [mac, pad] {
            link.selectDevice(device)
            link.receivedReady(from: device.id)
        }
        link.hostBecameUnavailable(pad.id)
        link.selectDevice(mac)
        link.receivedReady(from: mac.id)
        let deadline = expectation(description: "Old iPad deadline passed")
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.05) { deadline.fulfill() }
        wait(for: [deadline], timeout: 2)
        XCTAssertTrue(link.isConnected)
        XCTAssertFalse(link.isRecovering)
        XCTAssertEqual(link.selectedDeviceID, mac.id)
        XCTAssertEqual(link.savedDevices, [mac, pad])
    }

    func testManualReconnectRetainsSavedHostsAndWaitsForFreshApproval() throws {
        let defaults = try remoteDefaults()
        let link = testLink(defaults)
        let pad = RiValT_BluetoothRemote.Device(id: UUID(), kind: .iPad, name: "iPad")
        let mac = RiValT_BluetoothRemote.Device(id: UUID(), kind: .mac, name: "Mac")
        for device in [pad, mac] {
            link.selectDevice(device)
            link.receivedReady(from: device.id)
        }
        link.hostBecameUnavailable(mac.id)
        link.cancelPairing()
        link.browse()
        link.retryConnection()
        XCTAssertFalse(link.isBrowsing)
        XCTAssertTrue(link.isPairing)
        XCTAssertFalse(link.isConnected)
        XCTAssertTrue(link.usesBluetooth)
        XCTAssertEqual(link.selectedDeviceID, mac.id)
        XCTAssertEqual(testLink(defaults).savedDevices, [pad, mac])
        link.receivedReady(from: pad.id)
        XCTAssertFalse(link.isConnected)
        link.receivedReady(from: mac.id)
        XCTAssertTrue(link.isConnected)
        XCTAssertEqual(link.savedDevices, [pad, mac])
        XCTAssertNil(link.pairingExpiresAt)
    }

    func testDelayedSnapshotMatchesHostSecondAndThresholds() {
        let state = sample(deadline: deadline)
        // The host sent 12. Even if it arrives later, the Watch uses the host's original deadline.
        for (secondsLeft, expectedSecond, phase): (Double, Int, Remote.Phase) in [
            (9.01, 10, .countdown), (8.01, 9, .countdown), (8, 8, .warning),
            (3.01, 4, .warning), (3, 3, .final), (0.01, 1, .final)
        ] {
            let instant = deadline.addingTimeInterval(-secondsLeft)
            XCTAssertEqual(state.remaining(at: instant), expectedSecond)
            XCTAssertEqual(state.phase(at: instant), phase)
        }
        let afterExpiry = deadline.addingTimeInterval(10)
        XCTAssertEqual(state.remaining(at: afterExpiry), 0)
        XCTAssertNotEqual(state.phase(at: afterExpiry), .alarm, "Only the host knows whether the next timer started.")
        XCTAssertNotEqual(state.complicationPhase(at: afterExpiry), .alarm)
    }

    func testInteractiveReadoutWaitsForWarningAndFinalConfirmation() {
        let running = sample(deadline: deadline)
        let warning = deadline.addingTimeInterval(-8)
        let final = deadline.addingTimeInterval(-3)
        XCTAssertFalse(running.needsPhaseConfirmation(at: warning.addingTimeInterval(-0.01)))
        XCTAssertTrue(running.needsPhaseConfirmation(at: warning))
        XCTAssertTrue(running.needsPhaseConfirmation(at: final))
        XCTAssertEqual(running.phase, .countdown)
        XCTAssertEqual(running.interactiveRefreshInterval, 1)
        let yellow = sample(phase: .warning, remaining: 8, deadline: deadline)
        XCTAssertFalse(yellow.needsPhaseConfirmation(at: warning))
        XCTAssertTrue(yellow.needsPhaseConfirmation(at: final))
        let red = sample(phase: .final, remaining: 3, deadline: deadline)
        XCTAssertFalse(red.needsPhaseConfirmation(at: final))
        XCTAssertTrue(red.needsPhaseConfirmation(at: deadline))
        XCTAssertEqual(running.complicationPhase(at: final), .final)
    }

    func testHostResetOrPauseCancelsBothPredictedTransitions() {
        for phase in [Remote.Phase.ready, .paused] {
            let stopped = sample(phase: phase, remaining: 12)
            for seconds in [8.0, 3.0, 0.0, -1.0] {
                let date = deadline.addingTimeInterval(-seconds)
                XCTAssertFalse(stopped.needsPhaseConfirmation(at: date))
                XCTAssertEqual(stopped.displayRemaining(at: date), 12)
            }
            XCTAssertEqual(stopped.interactiveRefreshInterval, 3)
        }
    }

    func testWatchChecksForHandoffAtActiveDeadlineEvenWithLaterTimers() {
        var running = sample(phase: .final, remaining: 3, deadline: deadline)
        running.followingDuration = 120
        XCTAssertEqual(running.displayRemaining(at: deadline), 120)
        XCTAssertFalse(running.needsPhaseConfirmation(at: deadline.addingTimeInterval(-0.1)))
        XCTAssertTrue(running.needsPhaseConfirmation(at: deadline))
        XCTAssertTrue(running.needsPhaseConfirmation(at: deadline.addingTimeInterval(1)))
    }

    func testHostCanScheduleAnAlarmOnTheComplicationAtTheFinalDeadline() throws {
        let running = sample(deadline: deadline)
        var scheduled = running
        scheduled.complicationAlarmAtDeadline = true
        let payload = try PropertyListEncoder().encode(scheduled)
        let received = try PropertyListDecoder().decode(Remote.Snapshot.self, from: payload)

        XCTAssertFalse(received.representsSameControlState(as: running))
        XCTAssertEqual(received.complicationPhase(at: deadline.addingTimeInterval(-0.01)), .final)
        XCTAssertEqual(received.complicationPhase(at: deadline), .alarm)
        XCTAssertEqual(received.complicationRemaining(at: deadline), 0)
        XCTAssertEqual(received.complicationPhase(at: deadline.addingTimeInterval(6)), .alarm)
        XCTAssertNotEqual(received.phase(at: deadline), .alarm)

        // A combined countdown with another segment ahead must not show an alarm at this handoff.
        scheduled.followingDuration = 40
        XCTAssertNotEqual(scheduled.complicationPhase(at: deadline), .alarm)
    }

    func testOnlyHostCanResumePausedTimer() {
        let paused = sample(phase: .paused, remaining: 5, commands: [.resume, .stop])
        let minutesLater = deadline.addingTimeInterval(600)
        XCTAssertEqual(paused.remaining(at: minutesLater), 5)
        XCTAssertEqual(paused.phase(at: minutesLater), .paused)
    }

    func testCombinedReadoutKeepsWarningsAndControlsOnTheActiveTimer() {
        let segment = sample(remaining: 600, deadline: deadline)
        var combined = segment
        combined.followingDuration = 150
        XCTAssertEqual(combined.displayRemaining(at: deadline.addingTimeInterval(-600)), 750)
        let warning = deadline.addingTimeInterval(-8)
        XCTAssertEqual(combined.displayRemaining(at: warning), 158)
        XCTAssertEqual(combined.phase(at: warning), .warning)
        XCTAssertEqual(combined.phase(at: deadline.addingTimeInterval(-3)), .final)
        // The combined digits continue while the Watch waits for the host to confirm the next timer and its controls.
        let delayed = deadline.addingTimeInterval(2)
        XCTAssertEqual(combined.remaining(at: delayed), 0)
        XCTAssertEqual(combined.displayRemaining(at: deadline), 150)
        XCTAssertEqual(combined.displayRemaining(at: delayed), 148)
        XCTAssertEqual(segment.displayRemaining(at: delayed), 0)
        XCTAssertEqual(combined.displayRemaining(at: deadline.addingTimeInterval(151)), 0)
        XCTAssertFalse(combined.representsSameControlState(as: segment))
    }

    func testStationarySeekPreviewUsesTheTimeAndPhaseOnTheHost() {
        var frozen = sample(phase: .warning, remaining: 5, commands: [])
        frozen.followingDuration = 30
        XCTAssertNil(frozen.displayDeadline)
        XCTAssertEqual(frozen.displayRemaining(at: deadline.addingTimeInterval(60)), 35)
        XCTAssertEqual(frozen.phase(at: deadline), .warning)
        var moved = sample(phase: .warning, remaining: 4, commands: [])
        moved.followingDuration = 30
        XCTAssertFalse(frozen.representsSameControlState(as: moved))
    }

    func testPausedCombinedReadoutAndLegacySnapshotDecoding() throws {
        var paused = sample(phase: .paused, remaining: 47, commands: [.resume, .stop])
        let encoder = PropertyListEncoder()
        let decoder = PropertyListDecoder()
        // Older live messages and complication records omit the duration of subsequent timers.
        let legacy = try decoder.decode(Remote.Snapshot.self, from: encoder.encode(paused))
        XCTAssertNil(legacy.hostScreen)
        XCTAssertNil(legacy.followingDuration)
        XCTAssertNil(legacy.complicationAlarmAtDeadline)
        XCTAssertEqual(legacy.displayRemaining(at: deadline), 47)

        paused.followingDuration = 30
        let combined = try decoder.decode(Remote.Snapshot.self, from: encoder.encode(paused))
        XCTAssertEqual(combined.displayRemaining(at: deadline.addingTimeInterval(600)), 77)
    }

    func testControlRevisionSurvivesTicksButChangesWhenCommandMeaningChanges() {
        let original = sample(deadline: deadline)
        XCTAssertTrue(original.representsSameControlState(as: sample(phase: .final, remaining: 2, deadline: deadline)))
        XCTAssertFalse(original.representsSameControlState(as: sample(id: UUID(), deadline: deadline)))
        XCTAssertFalse(original.representsSameControlState(as: sample(deadline: deadline.addingTimeInterval(1))))
        XCTAssertFalse(original.representsSameControlState(as: sample(phase: .paused, remaining: 8, commands: [.resume, .stop])))
        let paused = sample(phase: .paused, remaining: 8, commands: [.resume, .stop])
        XCTAssertFalse(paused.representsSameControlState(as: sample(phase: .paused, remaining: 7, commands: [.resume, .stop])))
    }

    private func pauseRequest(for host: Remote.Host) -> [String: Any] {
        ["session": host.session, "revision": host.revision, "command": "pause",
         "expires": deadline.addingTimeInterval(3).timeIntervalSince1970]
    }

    func testChangingScreensPublishesAnOtherwiseIdenticalReadyTimer() throws {
        var host = Remote.Host()
        var state = sample(phase: .ready, commands: [.start])
        for screen: Remote.HostScreen in [.groupEditor, .timerEditor, .runningTimer] {
            state.hostScreen = screen
            let received = try PropertyListDecoder().decode(Remote.Snapshot.self, from: PropertyListEncoder().encode(state))
            XCTAssertEqual(received.hostScreen, screen)
            let previousRevision = host.revision
            host.update(received)
            XCTAssertEqual(host.revision, previousRevision + 1)
            host.update(received)
            XCTAssertEqual(host.revision, previousRevision + 1)
        }
    }

    func testGroupRewindRequiresAnAdvertisedCapabilityAndCurrentRevision() throws {
        var host = Remote.Host()
        var ready = sample(phase: .ready, commands: [.start, .stop])
        func rewindRequest() -> [String: Any] {
            ["command": "rewindGroup", "session": host.session, "revision": host.revision,
             "expires": deadline.addingTimeInterval(3).timeIntervalSince1970]
        }
        host.update(ready)
        XCTAssertNil(host.consumeCommand(rewindRequest(), at: deadline))

        ready.canRewindGroup = true
        let encoded = try PropertyListEncoder().encode(ready)
        let received = try PropertyListDecoder().decode(Remote.Snapshot.self, from: encoded)
        XCTAssertTrue(received.supports(.rewindGroup))
        XCTAssertEqual(received.commands, [.start, .stop])
        host.update(received)
        let request = rewindRequest()
        XCTAssertEqual(host.consumeCommand(request, at: deadline), .timer(.rewindGroup))
        XCTAssertNil(host.consumeCommand(request, at: deadline))

        let queued = rewindRequest()
        ready.canRewindGroup = nil
        host.update(ready)
        XCTAssertNil(host.consumeCommand(queued, at: deadline))
    }

    func testDuplicateCommandCannotPauseAgainAfterResume() {
        var host = Remote.Host()
        let running = sample(deadline: deadline.addingTimeInterval(12))
        host.update(running)
        let command = pauseRequest(for: host)
        XCTAssertEqual(host.consumeCommand(command, at: deadline), .timer(.pause))
        // Re-delivery before the UI switches to paused must also be harmless.
        XCTAssertNil(host.consumeCommand(command, at: deadline))
        host.update(sample(phase: .paused, remaining: 12, commands: [.resume, .stop]))
        host.update(running)
        XCTAssertNil(host.consumeCommand(command, at: deadline))
        XCTAssertEqual(host.consumeCommand(pauseRequest(for: host), at: deadline), .timer(.pause))
    }

    func testSelectGroupUsesTheAdvertisedGroupIDAndRejectsStaleSelections() throws {
        var host = Remote.Host()
        var ready = sample(phase: .ready, commands: [.start])
        let first = Remote.GroupSummary(id: UUID(), number: 2, presetPhases: [.standard, .warning, .final], totalDuration: 3661)
        ready.selectableGroups = [first]
        let received = try PropertyListDecoder().decode(Remote.Snapshot.self, from: PropertyListEncoder().encode(ready))
        XCTAssertEqual(received.selectableGroups, [first])
        XCTAssertEqual(received.commands, [.start])
        host.update(received)
        func selection(_ id: UUID) -> [String: Any] {
            var request = pauseRequest(for: host)
            Remote.Command.selectGroup(id).write(to: &request)
            return request
        }
        XCTAssertNil(host.consumeCommand(selection(UUID()), at: deadline))
        let valid = selection(first.id)
        XCTAssertEqual(host.consumeCommand(valid, at: deadline), .selectGroup(first.id))
        XCTAssertNil(host.consumeCommand(valid, at: deadline))

        let stale = selection(first.id)
        ready.selectableGroups = [.init(id: first.id, number: 1, presetPhases: [.warningThenFinal, .standard], totalDuration: 0)]
        host.update(ready)
        XCTAssertNil(host.consumeCommand(stale, at: deadline))
        for phase: Remote.Phase in [.countdown, .paused, .alarm, .unavailable] {
            host.update(sample(phase: phase))
            XCTAssertNil(host.consumeCommand(selection(first.id), at: deadline))
        }
    }

    func testGroupPagesPreserveOrderAndRestartAfterHostEdits() throws {
        var host = Remote.Host()
        var ready = sample(phase: .ready)
        let groups = (1...65).map { Remote.GroupSummary(id: UUID(), number: $0, presetPhases: [.standard], totalDuration: $0) }
        ready.selectableGroups = groups
        host.update(ready)
        XCTAssertNil(host.groupPage(for: [:]), "Older Watches do not request a group list.")
        var request: [String: Any] = ["groupOffset": 0, "session": host.session, "revision": host.revision]
        var page = try XCTUnwrap(host.groupPage(for: request))
        var loaded = page.groups
        while page.hasMore {
            request["groupOffset"] = loaded.count
            page = try XCTUnwrap(host.groupPage(for: request))
            XCTAssertEqual(page.offset, loaded.count)
            guard !page.groups.isEmpty else { return XCTFail("Missing next page") }
            loaded += page.groups
        }
        XCTAssertEqual(loaded, groups)
        ready.selectableGroups?.removeFirst()
        host.update(ready)
        let restarted = try XCTUnwrap(host.groupPage(for: request))
        XCTAssertEqual(restarted.offset, 0)
        XCTAssertEqual(restarted.groups.first, groups[1])
    }

    func testGroupColorsFollowTheConfiguredStartingPhaseInPresetOrder() {
        let model = TimerModel()
        for (duration, warning, final) in [(0, 0, 0), (60, 59, 0), (60, 59, 15), (60, 0, 59)] {
            let timer = model.createNewTimerAtEndOf(group: 0)
            timer.startingTimeInSeconds = duration
            timer.warningTimeInSeconds = warning
            timer.finalTimeInSeconds = final
        }
        XCTAssertEqual(model[0].map(\.presetPhase), [.standard, .warning, .warningThenFinal, .final])
    }

    func testLateWrongHostAndOutOfOrderCommandsAreIgnored() {
        var host = Remote.Host()
        let running = sample(deadline: deadline.addingTimeInterval(12))
        host.update(running)
        let command = pauseRequest(for: host)
        XCTAssertNil(host.consumeCommand(command, at: deadline.addingTimeInterval(4)))

        var restarted = Remote.Host()
        restarted.update(running)
        XCTAssertEqual(host.revision, restarted.revision)
        XCTAssertNil(restarted.consumeCommand(command, at: deadline))

        host.update(sample(id: UUID(), deadline: deadline.addingTimeInterval(12)))
        XCTAssertNil(host.consumeCommand(command, at: deadline))
        let fresh = pauseRequest(for: host)
        var unavailableAction = fresh
        unavailableAction["command"] = "resume"
        XCTAssertNil(host.consumeCommand(unavailableAction, at: deadline))
        XCTAssertEqual(host.consumeCommand(fresh, at: deadline), .timer(.pause))
    }

    func testClockCompensatesForSkewProcessingAndVariableTransit() {
        var clock = Remote.Clock()
        let sent = Date(timeIntervalSinceReferenceDate: 5_000)
        // Host clock is 120 seconds ahead. Both legs take 0.125s and the host spends 0.25s handling the request.
        XCTAssertTrue(clock.record(sent: sent, received: sent.addingTimeInterval(0.5),
                                   hostReceived: sent.addingTimeInterval(120.125), hostReplied: sent.addingTimeInterval(120.375)))
        let hostDeadline = sent.addingTimeInterval(130)
        XCTAssertEqual(clock.localDate(forHostDate: hostDeadline), sent.addingTimeInterval(10))
        XCTAssertEqual(clock.hostDate(forLocalDate: sent), sent.addingTimeInterval(120))

        // A slower, asymmetric sample must not move the displayed countdown.
        let nextRequest = sent.addingTimeInterval(1)
        _ = clock.record(sent: nextRequest, received: nextRequest.addingTimeInterval(0.625),
                         hostReceived: nextRequest.addingTimeInterval(120.0625), hostReplied: nextRequest.addingTimeInterval(120.0625))
        XCTAssertEqual(clock.localDate(forHostDate: hostDeadline), sent.addingTimeInterval(10))
    }

    func testInvalidClockMeasurementPreservesLastCalibration() {
        var clock = Remote.Clock()
        let sent = Date(timeIntervalSinceReferenceDate: 5_000)
        let hostTime = sent.addingTimeInterval(-20)
        XCTAssertTrue(clock.record(sent: sent, received: sent.addingTimeInterval(0.25),
                                   hostReceived: hostTime.addingTimeInterval(0.125), hostReplied: hostTime.addingTimeInterval(0.125)))
        XCTAssertFalse(clock.record(sent: sent, received: sent.addingTimeInterval(-1),
                                    hostReceived: hostTime, hostReplied: hostTime))
        XCTAssertEqual(clock.localDate(forHostDate: hostTime), sent)
    }
}

/// Complication state uses an isolated preferences suite, never the application's presets.
final class ComplicationStateTests: XCTestCase {
    private typealias Store = RiValT_ComplicationState

    private func withStore(_ test: (UserDefaults) throws -> Void) rethrows {
        let name = "RiValT.ComplicationTests.\(UUID().uuidString)"
        let defaults = UserDefaults(suiteName: name)!
        defer { defaults.removePersistentDomain(forName: name) }
        try test(defaults)
    }

    private func sample(_ phase: RiValT_RemoteState.Phase, seconds: Int, deadline: Date? = nil,
                        timerID: UUID = UUID()) -> RiValT_RemoteState.Snapshot {
        .init(timerID: timerID, groupNumber: 1, timerNumber: 1, groupSize: 2, phase: phase,
              remaining: seconds, deadline: deadline, warning: 60, final: 30, commands: [])
    }

    func testDelayedBackgroundDeliveryCannotReplacePausedTimer() {
        withStore { defaults in
            let now = Date()
            Store.save(sample(.paused, seconds: 47), updatedAt: now, source: "phone", in: defaults)
            Store.save(sample(.countdown, seconds: 50, deadline: now.addingTimeInterval(50)),
                       updatedAt: now.addingTimeInterval(-3), source: "phone", in: defaults)
            let result = Store.read(from: defaults)?.snapshot
            XCTAssertEqual(result?.phase, .paused)
            XCTAssertEqual(result?.remaining(at: now.addingTimeInterval(600)), 47)
        }
    }

    func testReadyComplicationUsesCombinedPresetOnlyWhenEnabled() {
        withStore { defaults in
            let now = Date()
            let individual = sample(.ready, seconds: 120)
            var combined = individual
            combined.complicationPresetTime = 150
            XCTAssertFalse(combined.representsSameControlState(as: individual))

            for source in ["phone", "ipad-test"] {
                Store.selectSource(source, in: defaults)
                Store.save(combined, updatedAt: now, source: source, in: defaults)
                let saved = Store.read(from: defaults)?.snapshot
                XCTAssertEqual(saved?.complicationRemaining(at: now), 150)
                XCTAssertEqual(saved?.displayRemaining(at: now), 120)

                Store.save(individual, updatedAt: now.addingTimeInterval(1), source: source, in: defaults)
                XCTAssertEqual(Store.read(from: defaults)?.snapshot.complicationRemaining(at: now), 120)
            }
        }
    }

    func testChangingHostsClearsOldTimerAndRejectsPhoneUpdates() {
        withStore { defaults in
            let now = Date()
            Store.save(sample(.ready, seconds: 300), updatedAt: now, source: "phone", in: defaults)
            XCTAssertEqual(Store.read(from: defaults)?.snapshot.remaining, 300)
            Store.selectSource("ipad-test", in: defaults)
            XCTAssertNil(Store.read(from: defaults))
            Store.save(sample(.ready, seconds: 600), updatedAt: now, source: "phone", in: defaults)
            XCTAssertNil(Store.read(from: defaults))
            Store.save(sample(.ready, seconds: 120), updatedAt: now, source: "ipad-test", in: defaults)
            XCTAssertEqual(Store.read(from: defaults)?.snapshot.remaining, 120)
            Store.selectSource("phone", in: defaults)
            XCTAssertNil(Store.read(from: defaults))
        }
    }

    func testCachedCountdownStopsAtZeroWithoutAdvancingGroup() {
        withStore { defaults in
            let now = Date()
            Store.save(sample(.countdown, seconds: 90, deadline: now.addingTimeInterval(90)), updatedAt: now, source: "phone", in: defaults)
            let result = Store.read(from: defaults)?.snapshot
            XCTAssertEqual(result?.remaining(at: now.addingTimeInterval(30)), 60)
            XCTAssertEqual(result?.remaining(at: now.addingTimeInterval(120)), 0)
            XCTAssertEqual(result?.complicationRemaining(at: now.addingTimeInterval(120)), 0)
            XCTAssertEqual(result?.timerNumber, 1)

            var combined = sample(.countdown, seconds: 90, deadline: now.addingTimeInterval(90))
            combined.followingDuration = 150
            Store.save(combined, updatedAt: now.addingTimeInterval(1), source: "phone", in: defaults)
            let countdown = Store.read(from: defaults)?.snapshot
            XCTAssertEqual(countdown?.complicationRemaining(at: now.addingTimeInterval(120)), 120)
            XCTAssertEqual(countdown?.complicationRemaining(at: now.addingTimeInterval(240)), 0)
        }
    }

    func testDisconnectRestoresTheConfiguredPresetAndRemovesTheLiveDeadline() {
        withStore { defaults in
            let now = Date()
            var running = sample(.countdown, seconds: 42, deadline: now.addingTimeInterval(42))
            running.followingDuration = 30
            running.complicationRewindTime = 180
            Store.save(running, updatedAt: now, source: "phone", in: defaults)
            Store.rewind(source: "ipad-test", at: now, in: defaults)
            XCTAssertEqual(Store.read(from: defaults)?.snapshot.complicationRemaining(at: now), 72)

            Store.rewind(source: "phone", at: now.addingTimeInterval(1), in: defaults)
            let stopped = Store.read(from: defaults)?.snapshot
            XCTAssertEqual(stopped?.phase, .ready)
            XCTAssertNil(stopped?.displayDeadline)
            XCTAssertEqual(stopped?.complicationRemaining(at: now.addingTimeInterval(2)), 180)
            XCTAssertEqual(stopped?.complicationRemaining(at: now.addingTimeInterval(600)), 180)
        }
    }

    func testAlarmSurvivesDisconnectUntilHostDismissesIt() {
        withStore { defaults in
            let now = Date()
            let timerID = UUID()
            var alarm = sample(.alarm, seconds: 0, timerID: timerID)
            alarm.complicationRewindTime = 180
            Store.save(alarm, updatedAt: now, source: "phone", in: defaults)

            let disconnectedAt = now.addingTimeInterval(2)
            Store.rewind(source: "phone", at: disconnectedAt, in: defaults)
            let later = now.addingTimeInterval(3 * Store.confirmationInterval)
            XCTAssertEqual(Store.read(from: defaults)?.snapshot(at: later).phase(at: later), .alarm)

            let dismissed = sample(.ready, seconds: 180, timerID: timerID)
            Store.save(dismissed, updatedAt: later, source: "phone", in: defaults)
            Store.save(alarm, updatedAt: disconnectedAt, source: "phone", in: defaults)
            XCTAssertEqual(Store.read(from: defaults)?.snapshot(at: later).phase(at: later), .ready)
        }
    }

    func testPauseAndDisconnectCancelAnOutstandingScheduledAlarm() {
        withStore { defaults in
            let now = Date()
            let deadline = now.addingTimeInterval(40)
            let timerID = UUID()
            var running = sample(.countdown, seconds: 40, deadline: deadline, timerID: timerID)
            running.complicationRewindTime = 180
            running.complicationAlarmAtDeadline = true
            Store.save(running, updatedAt: now, source: "phone", in: defaults)
            XCTAssertEqual(Store.read(from: defaults)?.snapshot(at: deadline).complicationPhase(at: deadline), .alarm)

            let paused = sample(.paused, seconds: 38, timerID: timerID)
            Store.save(paused, updatedAt: now.addingTimeInterval(2), source: "phone", in: defaults)
            Store.save(running, updatedAt: now.addingTimeInterval(1), source: "phone", in: defaults)
            XCTAssertEqual(Store.read(from: defaults)?.snapshot(at: deadline).complicationPhase(at: deadline), .paused)

            Store.save(running, updatedAt: now.addingTimeInterval(3), source: "phone", in: defaults)
            Store.rewind(source: "phone", at: now.addingTimeInterval(4), in: defaults)
            XCTAssertEqual(Store.read(from: defaults)?.snapshot(at: deadline).complicationPhase(at: deadline), .ready)

            Store.selectSource("ipad-test", in: defaults)
            Store.save(running, updatedAt: now, source: "ipad-test", in: defaults)
            XCTAssertNotEqual(Store.read(from: defaults)?.snapshot(at: deadline).complicationPhase(at: deadline), .alarm)
        }
    }

    func testDelayedContextCannotRestartCountdownAfterDisconnect() {
        withStore { defaults in
            let now = Date()
            var running = sample(.countdown, seconds: 15, deadline: now.addingTimeInterval(15))
            running.complicationRewindTime = 90
            Store.save(running, updatedAt: now, source: "phone", in: defaults)
            Store.rewind(source: "phone", at: now.addingTimeInterval(2), in: defaults)

            // This context was newer than the live sample but was sent before the disconnection.
            Store.save(running, updatedAt: now.addingTimeInterval(1), source: "phone", in: defaults)
            XCTAssertEqual(Store.read(from: defaults)?.snapshot.complicationRemaining(at: now.addingTimeInterval(5)), 90)
            XCTAssertNil(Store.read(from: defaults)?.snapshot.displayDeadline)

            Store.save(running, updatedAt: now.addingTimeInterval(6), source: "phone", in: defaults)
            XCTAssertEqual(Store.read(from: defaults)?.snapshot.complicationRemaining(at: now.addingTimeInterval(7)), 8)
        }
    }

    func testDisconnectUsesOnlyKnownPresetTimesFromOlderHosts() {
        let now = Date()
        let running = sample(.countdown, seconds: 42, deadline: now.addingTimeInterval(42))
        XCTAssertEqual(running.rewoundForComplication.phase, .unavailable)
        XCTAssertNil(running.rewoundForComplication.displayDeadline)

        var ready = sample(.ready, seconds: 120)
        ready.complicationPresetTime = 150
        XCTAssertEqual(ready.rewoundForComplication.complicationRemaining(at: now), 150)
    }

    func testUnconfirmedPhoneCountdownRewindsAndAConfirmationExtendsItsTimeline() throws {
        try withStore { defaults in
            let now = Date()
            let interval = Store.confirmationInterval
            let deadline = now.addingTimeInterval(8 * interval)
            var running = sample(.countdown, seconds: Int(8 * interval), deadline: deadline)
            running.complicationRewindTime = 10_800
            running.complicationAlarmAtDeadline = true
            Store.save(running, updatedAt: now, source: "phone", in: defaults)
            let first = try XCTUnwrap(Store.read(from: defaults))
            let firstExpiry = try XCTUnwrap(first.rewindDate)
            XCTAssertEqual(first.snapshot(at: firstExpiry.addingTimeInterval(-1)).displayDeadline, deadline)
            XCTAssertNil(first.snapshot(at: firstExpiry).displayDeadline)
            XCTAssertEqual(first.snapshot(at: firstExpiry).complicationRemaining(at: firstExpiry), 10_800)
            XCTAssertEqual(first.snapshot(at: deadline).complicationPhase(at: deadline), .ready)

            let confirmation = now.addingTimeInterval(interval + 1)
            Store.save(running, updatedAt: confirmation, source: "phone", in: defaults)
            let renewed = try XCTUnwrap(Store.read(from: defaults))
            let nextExpiry = try XCTUnwrap(renewed.rewindDate)
            XCTAssertGreaterThan(nextExpiry, firstExpiry)
            XCTAssertEqual(renewed.snapshot(at: firstExpiry).displayDeadline, deadline)
            XCTAssertEqual(renewed.snapshot(at: nextExpiry).phase, .ready)
        }
    }

    func testTimeFormattingIncludesHoursAndClampsNegativeValues() {
        XCTAssertEqual(Store.clockText(-1), "0:00")
        XCTAssertEqual(Store.clockText(0), "0:00")
        XCTAssertEqual(Store.clockText(59), "0:59")
        XCTAssertEqual(Store.clockText(300), "5:00")
        XCTAssertEqual(Store.clockText(3600), "1:00:00")
        XCTAssertEqual(Store.clockText(3661), "1:01:01")
    }
}
