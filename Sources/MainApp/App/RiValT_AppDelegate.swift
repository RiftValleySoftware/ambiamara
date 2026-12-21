/*
 © Copyright 2018-2026, The Great Rift Valley Software Company. All rights reserved.
 
 This code is proprietary code, and is not licensed for reuse.
 It is NOT to be reused or combined into any application,
 unless done so, specifically under written license from The Great Rift Valley Software Company.
 
 The Great Rift Valley Software Company: https://riftvalleysoftware.com
 */

import UIKit

/* ###################################################################################################################################### */
// MARK: - Main App Delegate Class -
/* ###################################################################################################################################### */
/**
 This is the app delegate for the main app.
 */
@main
class RiValT_AppDelegate: UIResponder, UIApplicationDelegate {
    /* ################################################################## */
    /**
     Accessor for this instance
     */
    static var appDelegateInstance: RiValT_AppDelegate?
    
    /* ################################################################## */
    /**
     This contains the iOS app instance of the Watch Delegate class.

     "There can only be one."
         - Connor MacLeod
     */
    var watchDelegate: RiValT_WatchDelegate = RiValT_WatchDelegate()
    
    /* ################################################################## */
    /**
     This is the shared timer model instance. We get it from the Watch Delegate instance.
     */
    var timerModel: TimerModel { self.watchDelegate.timerModel }
    
    /* ################################################################## */
    /**
     Easy access to the root-level nav controller (the multi-timer Group Editor Screen).
     */
    weak var groupEditorController: RiValT_GroupEditor_ViewController?
    
    /* ################################################################## */
    /**
     Called when the application has set up, and is preparing to "go live."
     
     - parameter inApplication: The application instance that this is delegated to (ignored).
     - parameter didFinishLaunchingWithOptions: The launch options (ignored)
     
     - returns: True (all the time).
     */
    func application(_ inApplication: UIApplication, didFinishLaunchingWithOptions: [UIApplication.LaunchOptionsKey: Any]?) -> Bool {
        Self.appDelegateInstance = self
        return true
    }
    
    /* ################################################################## */
    /**
     This updates the stored timer model.
     */
    func updateSettings() {
        self.watchDelegate.updateSettings()
    }

    // MARK: UISceneSession Lifecycle

    /* ################################################################## */
    /**
     Returns a new scene configuration.
     
     - parameter inApplication: The application instance that this is delegated to (ignored).
     - parameter inConnectingSceneSession: The session we're generating a scene for.
     - parameter inOptions: The connection options (ignored).
     
     - returns: A new scene configuration for the session.
     */
    func application(_ inApplication: UIApplication, configurationForConnecting inConnectingSceneSession: UISceneSession, options inOptions: UIScene.ConnectionOptions) -> UISceneConfiguration {
        return UISceneConfiguration(name: "Default Configuration", sessionRole: inConnectingSceneSession.role)
    }
}

/* ###################################################################################################################################### */
// MARK: Watch Remote
/* ###################################################################################################################################### */
extension RiValT_AppDelegate {
    /// A Mac presentation can cover the timer window. Keep requiring a connected window and unobstructed controls.
    private var remoteController: UIViewController? {
        guard let navigation = self.groupEditorController?.navigationController,
              RiValT_RemoteState.isAvailable(in: navigation.viewIfLoaded?.window?.windowScene?.activationState),
              navigation.presentedViewController == nil,
              let controller = navigation.topViewController,
              controller.presentedViewController == nil
        else { return nil }
        return controller
    }

    /// The host screen used to sample complication state, including beneath a presented controller.
    private var complicationController: UIViewController? {
        self.groupEditorController?.navigationController?.topViewController
    }

    /// Whether the countdown slider is being dragged, so the host can defer priority complication transfers.
    var isScrubbingComplicationTimer: Bool {
        (self.complicationController as? RiValT_RunningTimer_ContainerViewController)?.isDragging == true
    }

    private func hostScreen(for controller: UIViewController?) -> RiValT_RemoteState.HostScreen? {
        switch controller {
        case is RiValT_GroupEditor_ViewController: return .groupEditor
        case is RiValT_TimerEditor_PageViewContainer: return .timerEditor
        case is RiValT_RunningTimer_ContainerViewController: return .runningTimer
        default: return nil
        }
    }

    /// Read the active screen and selected timer together, on the main thread.
    func remoteSnapshot(forComplication: Bool = false) -> RiValT_WatchDelegate.Snapshot {
        // The face can show the timer under a presented controller while its window is available.
        let controller = forComplication ? self.complicationController : self.remoteController
        let running = controller as? RiValT_RunningTimer_ContainerViewController
        let screen = hostScreen(for: controller)
        guard let timer = running?.timer ?? self.timerModel.selectedTimer,
              let index = timer.indexPath
        else {
            return .init(timerID: nil, groupNumber: 0, timerNumber: 0, groupSize: 0, phase: .unavailable,
                         remaining: 0, deadline: nil, warning: 0, final: 0, commands: [], hostScreen: forComplication ? nil : screen)
        }

        let scrubPreview = running?.timer === timer ? running?.scrubPreview : nil
        let phase: RiValT_WatchDelegate.Phase
        var commands: [RiValT_WatchDelegate.TimerOperation] = []
        var complicationPresetTime: Int?
        let countdown = running?.countdown ?? TimerCountdown(timer, combineTimers: RiValT_Settings().combineTimers)
        var followingDuration = running == nil ? nil : countdown.followingDuration
        if let running, running.timer === timer {
            switch scrubPreview?.mode ?? timer.timerMode {
            case .countdown: phase = .countdown
            case .warning: phase = .warning
            case .final: phase = .final
            case .paused: phase = .paused
            case .alarm: phase = .alarm
            case .stopped: phase = .ready
            }
            switch phase {
            case .countdown, .warning, .final: commands.append(.pause)
            case .paused: commands.append(.resume)
            case .ready where timer.startingTimeInSeconds > 0: commands.append(.start)
            default: break
            }
            commands.append(.stop)
            // A fresh countdown can still display its preset second. Rewind already has an effect then.
            if phase != .ready || !timer.isTimerAtStart || running.prevTimer != nil {
                commands.append(.reset)
            }
            if phase != .alarm {
                commands.append(.fastForward)
            }
            if running.isDragging {
                commands.removeAll()
            }
        } else if screen == .groupEditor || screen == .timerEditor {
            phase = .ready
            if timer.startingTimeInSeconds > 0 {
                commands = [.start]
                if RiValT_Settings().combineTimers {
                    followingDuration = countdown.followingDuration
                    complicationPresetTime = timer.startingTimeInSeconds + countdown.followingDuration
                }
            }
        } else {
            phase = .unavailable
        }

        let remaining = scrubPreview?.remaining ?? (phase == .ready ? timer.startingTimeInSeconds : timer.currentTime)
        let deadline = phase.isCounting && scrubPreview == nil ? timer.countdownDeadline : nil
        // Use the same next-timer test as the controller's alarm handler.
        let alarmAtDeadline = deadline != nil && running?.isDragging == false && running?.nextTimer == nil
        var state = RiValT_WatchDelegate.Snapshot(timerID: timer.id, groupNumber: index.section + 1, timerNumber: index.item + 1,
                                                  groupSize: timer.group?.count ?? 0, phase: phase, remaining: remaining,
                                                  deadline: deadline,
                                                  warning: timer.warningRangeUpperBound, final: timer.finalRangeUpperBound,
                                                  commands: commands, hostScreen: forComplication ? nil : screen,
                                                  canRewindGroup: commands.contains(.stop) ? true : nil,
                                                  followingDuration: followingDuration, complicationPresetTime: complicationPresetTime,
                                                  complicationRewindTime: countdown.totalDuration,
                                                  complicationAlarmAtDeadline: alarmAtDeadline ? true : nil)
        if forComplication {
            let sceneState = groupEditorController?.navigationController?.viewIfLoaded?.window?.windowScene?.activationState
            if !RiValT_RemoteState.isAvailable(in: sceneState, forComplication: true) {
                return state.rewoundForComplication
            }
        } else {
            state.selectableGroups = selectableGroups(on: controller, phase: phase)
        }
        return state
    }

    /// Rewinding stops the engine at its preset. A mid-countdown pause still owns its current group.
    private func selectableGroups(on controller: UIViewController?, phase: RiValT_WatchDelegate.Phase) -> [RiValT_RemoteState.GroupSummary]? {
        guard phase == .ready, (controller as? RiValT_RunningTimer_ContainerViewController)?.isDragging != true,
              (controller as? RiValT_GroupEditor_ViewController)?.isReorderingTimers != true else { return nil }
        return timerModel.enumerated().compactMap { section, group in
            guard let first = group.first else { return nil }
            return .init(id: group.id, number: section + 1, presetPhases: group.map(\.presetPhase),
                         totalDuration: TimerCountdown(first, combineTimers: true).totalDuration)
        }
    }

    /// Run an accepted remote command through the same actions used on the main device.
    func performRemoteCommand(_ command: RiValT_RemoteState.Command) -> Bool {
        guard self.remoteSnapshot().supports(command: command) else { return false }
        switch command {
        case .selectGroup(let id):
            guard let first = timerModel.first(where: { $0.id == id })?.first else { return false }
            switch remoteController {
            case let running as RiValT_RunningTimer_ContainerViewController:
                running.rewind(to: first)
            case let editor as RiValT_GroupEditor_ViewController:
                return editor.selectGroup(firstTimer: first)
            case let editor as RiValT_TimerEditor_PageViewContainer:
                first.isSelected = true
                updateSettings()
                editor.showSelectedTimer()
            default: return false
            }
            return true
        case .timer(let operation):
            return performRemoteTimerOperation(operation)
        }
    }

    private func performRemoteTimerOperation(_ command: RiValT_WatchDelegate.TimerOperation) -> Bool {
        switch self.remoteController {
        case let running as RiValT_RunningTimer_ContainerViewController:
            let item: UIBarButtonItem?
            switch command {
            case .rewindGroup:
                running.rewindToGroupStart()
                return true
            case .start, .pause, .resume: item = running.playPauseToolbarItem
            case .reset: item = running.rewindToolbarItem
            case .fastForward: item = running.fastForwardToolbarItem
            case .stop: item = running.stopToolbarItem
            }
            guard let item else { return false }
            running.toolbarItemHit(item)

        case let editor as RiValT_GroupEditor_ViewController:
            guard command == .start else { return false }
            editor.remotePlay()

        case let editor as RiValT_TimerEditor_PageViewContainer:
            guard command == .start else { return false }
            editor.remotePlay()

        default: return false
        }
        return true
    }
}
