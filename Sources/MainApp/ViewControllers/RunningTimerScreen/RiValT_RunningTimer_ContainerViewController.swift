/*
 © Copyright 2018-2026, The Great Rift Valley Software Company. All rights reserved.
 
 This code is proprietary code, and is not licensed for reuse.
 It is NOT to be reused or combined into any application,
 unless done so, specifically under written license from The Great Rift Valley Software Company.
 
 The Great Rift Valley Software Company: https://riftvalleysoftware.com
 */

import UIKit
import AVKit
import RVS_BasicGCDTimer
import CoreHaptics
import os

/// Owns the running timer's player on a serial queue. AVAudioPlayer can activate or release audio hardware during play and stop.
private final class TimerSoundPlayer {
    private let queue = DispatchQueue(label: "com.riftvalleysoftware.ambiamara.timer-audio", qos: .userInitiated)
    private let latestRequest = OSAllocatedUnfairLock<UUID?>(initialState: nil)
    private var player: AVAudioPlayer?

    func play(_ url: URL, loops: Int) {
        let request = UUID()
        latestRequest.withLock { $0 = request }
        queue.async { [self] in
            guard latestRequest.withLock({ $0 == request }) else { return }
            if loops == -1, player?.url == url, player?.numberOfLoops == -1, player?.isPlaying == true { return }

            let session = AVAudioSession.sharedInstance()
            if session.category != .playback {
                // Timer sounds should also play when the phone is in Silent mode.
                try? session.setCategory(.playback, mode: .default, options: [])
            }
            guard let next = try? AVAudioPlayer(contentsOf: url) else { return }
            next.numberOfLoops = loops
            // A rewind, dismissal, or another sound can arrive while the audio hardware is being configured.
            guard latestRequest.withLock({ $0 == request }) else { return }
            player?.stop()
            player = next
            next.play()
        }
    }

    func stop() {
        latestRequest.withLock { $0 = nil }
        queue.async { [self] in
            player?.stop()
            player = nil
        }
    }
}

/* ###################################################################################################################################### */
// MARK: - The Main Container View Controller for the Running Timer -
/* ###################################################################################################################################### */
/**
 This implements a "wrapper" for the running timer views.
 
 It embeds the timer display (either numerical, circular, or stoplight), and handles the all of the user interaction (the timer embed is read-only).
 
 This view references a timer instance, which, in turn, is also referenced by the embedded views.
 */
class RiValT_RunningTimer_ContainerViewController: UIViewController {
    /* ############################################################## */
    /**
     The number of seconds to wait before the toolbar auto-hides.
     */
    private static let _autoHidePeriodInSeconds = TimeInterval(3)

    /* ############################################################## */
    /**
     The period of the auto-hide duration.
     */
    private static let _autoHideAnimationDurationInSeconds = TimeInterval(0.25)

    /* ############################################################## */
    /**
     The repeat rate of the alarm "pulses."
     */
    private static let _alarmDurationInSeconds = TimeInterval(0.85)
    
    /* ############################################################## */
    /**
     The number of milliseconds to allow for timer leeway.
     */
    private static let _leewayInMilliseconds = 25

    /* ############################################################## */
    /**
     The animation duration of the screen flashes.
     */
    private static let _flashDurationInSeconds = TimeInterval(0.75)

    /* ############################################################## */
    /**
     Used to instantiate (if necessary).
     */
    static let storyboardID = "RiValT_RunningTimer_ContainerViewController"
    
    /* ############################################################## */
    /**
     Used to fetch in a segue.
     */
    static let segueID = "run-timer"
    
    /* ################################################################## */
    /**
     This will provide haptic/audio feedback for subtle events.
     */
    private let _selectionFeedbackGenerator = UISelectionFeedbackGenerator()
    
    /* ################################################################## */
    /**
     This will provide haptic/audio feedback for more significant events.
     */
    private let _impactFeedbackGenerator = UIImpactFeedbackGenerator()
    
    /* ############################################################## */
    /**
     The timer for automatically hiding the toolbar.
     */
    private var _autoHideTimer: RVS_BasicGCDTimer?
    
    /* ############################################################## */
    /**
     The timer that is set when the alarm is sounding.
     */
    private var _alarmTimer: RVS_BasicGCDTimer?

    /* ################################################################## */
    /**
     This is the audio player (for playing alarm sounds).
    */
    private let _soundPlayer = TimerSoundPlayer()
    
    /* ############################################################## */
    /**
     If the slider is up, it will be stored here.
     */
    private weak var _timeSetSlider: UISlider?

    /// The host's last redraw while scrubbing. The engine can tick while the finger is stationary.
    private(set) var scrubPreview: (remaining: Int, mode: TimerEngine.Mode)?
    
    /* ############################################################## */
    /**
     If this is true, then the next transition will suppress its flash (used for switching timers).
     */
    private var _suppressFlash: Bool = false

    /* ############################################################## */
    /**
     The running timer.
     */
    weak var timer: Timer?

    /// The preference applies for the lifetime of this running screen.
    private let _combineTimers = RiValT_Settings().combineTimers
    
    /* ############################################################## */
    /**
     This is set to true, if we want to override the pref.
     */
    var forceStart: Bool = false
    
    /* ############################################################## */
    /**
     This is our numerical display instance.
     */
    weak var numericalDisplayController: RiValT_RunningTimer_Numerical_ViewController?
    
    /* ############################################################## */
    /**
     This is our circular display instance.
     */
    weak var circularDisplayController: RiValT_RunningTimer_Circular_ViewController?
    
    /* ############################################################## */
    /**
     This is our stoplights display instance.
     */
    weak var stoplightDisplayController: RiValT_RunningTimer_Stoplights_ViewController?

    /* ################################################################## */
    /**
     This references the main app delegate.
     
     It's an implicit optional, because the whole shebang goes into the crapper, if it doesn't work.
     */
    weak var appDelegateInstance: RiValT_AppDelegate! { RiValT_AppDelegate.appDelegateInstance }

    /* ################################################################## */
    /**
     This references the iOS app instance of the Watch Delegate class.
     
     It's an implicit optional, because the whole shebang goes into the crapper, if it doesn't work.
     */
    weak var watchDelegate: RiValT_WatchDelegate! { self.appDelegateInstance.watchDelegate }

    /* ############################################################## */
    /**
     The view across the back that is filled with a color, during a "flash."
     */
    @IBOutlet weak var flasherView: UIView?
    
    /* ############################################################## */
    /**
     This contains the running timer for numerical format.
     */
    @IBOutlet weak var numericalTimerContainerView: UIView?
    
    /* ############################################################## */
    /**
     This contains the running timer for circular format.
     */
    @IBOutlet weak var circularContainerView: UIView?
    
    /* ############################################################## */
    /**
     This contains the running timer for stoplight format.
     */
    @IBOutlet weak var stoplightTimerContainerView: UIView?

    /* ############################################################## */
    /**
     This is the toolbar that may (or may not) be displayed at the bottom of the screen.
     */
    @IBOutlet weak var controlToolbar: UIToolbar?

    /* ############################################################## */
    /**
     The "Play" or "Pause" toolbar button.
     */
    @IBOutlet weak var playPauseToolbarItem: UIBarButtonItem?

    /* ############################################################## */
    /**
     The "Stop" toolbar button.
     */
    @IBOutlet weak var stopToolbarItem: UIBarButtonItem?

    /* ############################################################## */
    /**
     The "Fast Forward" toolbar button.
     */
    @IBOutlet weak var fastForwardToolbarItem: UIBarButtonItem?

    /* ############################################################## */
    /**
     The "Rewind" toolbar button.
     */
    @IBOutlet weak var rewindToolbarItem: UIBarButtonItem?
    
    /* ############################################################## */
    /**
     The single-tap gesture recognizer.
     */
    @IBOutlet var singleTapGestureRecognizer: UITapGestureRecognizer?
    
    /* ############################################################## */
    /**
     The double-tap gesture recognizer.
     */
    @IBOutlet var doubleTapGestureRecognizer: UITapGestureRecognizer?
    
    /* ############################################################## */
    /**
     The left-swipe gesture recognizer.
     */
    @IBOutlet var leftSwipeGestureRecognizer: UISwipeGestureRecognizer?
    
    /* ############################################################## */
    /**
     The right-swipe gesture recognizer.
     */
    @IBOutlet var rightSwipeGestureRecognizer: UISwipeGestureRecognizer?
    
    /* ############################################################## */
    /**
     The long-press gesture recognizer, for setting the value directly.
     */
    @IBOutlet var dragValueLongPressGestureRecognizer: UILongPressGestureRecognizer?
    
    /* ############################################################## */
    /**
     The view to which the recognizer is attached.
     */
    @IBOutlet weak var longPressDetectionView: UIView?
    
    /* ############################################################## */
    /**
     The view that is used to contain the slider to set the time.
     This is not available in Toolbar Displayed Mode.
     */
    @IBOutlet weak var timeSetSwipeContainerView: UIView?
    
    /* ############################################################## */
    /**
     This label displays the time in the slider.
     */
    @IBOutlet weak var timeSetDisplayLabel: UILabel?
    
    /* ############################################################## */
    /**
     This shows over the screen, when paused.
     */
    @IBOutlet weak var pausedLabel: UILabel?
}

/* ###################################################################################################################################### */
// MARK: Computed Properties
/* ###################################################################################################################################### */
extension RiValT_RunningTimer_ContainerViewController {
    /// The current timer's timeline, including its group when Combine Timers is enabled.
    var countdown: TimerCountdown? {
        timer.map { TimerCountdown($0, combineTimers: _combineTimers) }
    }

    /// The selected second and phase stay on screen until the user releases the combined slider.
    private var combinedPreview: (remaining: Int, mode: TimerEngine.Mode)? {
        _combineTimers ? scrubPreview : nil
    }

    /// The remaining seconds shown by the display, using the preview while the combined slider is dragged.
    var displayedRemaining: Int? {
        guard let countdown else { return nil }
        return combinedPreview.map { $0.remaining + countdown.followingDuration } ?? countdown.remaining
    }

    /// The phase shown by the display, taking the combined slider preview into account.
    var displayedMode: TimerEngine.Mode? { combinedPreview?.mode ?? timer?.timerMode }

    /// Whether the displayed countdown is running, including the simulated position during a scrub.
    var displayIsRunning: Bool {
        combinedPreview.map { $0.remaining > 0 } ?? (timer?.isTimerRunning ?? false)
    }

    /// A zero-duration preset has no place on the combined countdown.
    private var groupTimers: [Timer] {
        _combineTimers ? countdown?.timers ?? [] : timer?.group?.allTimers ?? []
    }

    /// Finds the group timer at a signed offset from the active timer if it has a nonzero duration.
    private func adjacentTimer(offset: Int) -> Timer? {
        let timers = groupTimers
        guard let timer, let index = timers.firstIndex(of: timer),
              timers.indices.contains(index + offset) else { return nil }
        let adjacent = timers[index + offset]
        return adjacent.startingTimeInSeconds > 0 ? adjacent : nil
    }

    /* ############################################################## */
    /**
     If we are in a multi-timer group, this is the previous timer.
     */
    var prevTimer: Timer? { adjacentTimer(offset: -1) }
    
    /* ############################################################## */
    /**
     If we are in a multi-timer group, this is the next timer.
     */
    var nextTimer: Timer? { adjacentTimer(offset: 1) }
    
    /* ############################################################## */
    /**
     If we are in a multi-timer group, this how many timers.
     */
    var count: Int { groupTimers.count }
    
    /* ############################################################## */
    /**
     If we are in a multi-timer group, this is the first timer.
     */
    var firstTimer: Timer? { groupTimers.first }
    
    /* ############################################################## */
    /**
     If we are in a multi-timer group, this is the last timer.
     */
    var lastTimer: Timer? { groupTimers.last }
    
    /* ############################################################## */
    /**
     If we are in a multi-timer group, true, if this is the last timer.
     */
    var isLastTimer: Bool { self.lastTimer == self.timer }
    
    /* ############################################################## */
    /**
     If true, we are dragging the set slider.
     */
    var isDragging: Bool { nil != self._timeSetSlider }
    
    /* ############################################################## */
    /**
     This is true, if the display should flash.
     */
    var shouldFlash: Bool {
        if !(self.numericalTimerContainerView?.isHidden ?? true) {
            return true
        } else if !(self.circularContainerView?.isHidden ?? true) {
            return true
        } else {
            return false
        }
    }
}

/* ###################################################################################################################################### */
// MARK: Base Class Overrides
/* ###################################################################################################################################### */
extension RiValT_RunningTimer_ContainerViewController {
    /* ################################################################## */
    /**
     - returns true, indicating that X-phones should hide the Home Bar.
     */
    override var prefersHomeIndicatorAutoHidden: Bool { true }

    /* ############################################################## */
    /**
     - returns true, indicating the status bar should be hidden.
     */
    override var prefersStatusBarHidden: Bool { true }
    
    /* ############################################################## */
    /**
     Called, when the view hierarchy has been loaded.
     */
    override func viewDidLoad() {
        super.viewDidLoad()
        self.controlToolbar?.isHidden = !RiValT_Settings().displayToolbar
        self.view?.backgroundColor = isHighContrastMode ? .systemBackground : .black

        self._selectionFeedbackGenerator.prepare()
        self._impactFeedbackGenerator.prepare()
        self._alarmTimer = RVS_BasicGCDTimer(timeIntervalInSeconds: Self._alarmDurationInSeconds,
                                             delegate: self,
                                             leewayInMilliseconds: Self._leewayInMilliseconds * 2,
                                             onlyFireOnce: false
        )

        let appearance = UIToolbarAppearance()
        appearance.configureWithTransparentBackground()
        appearance.backgroundColor = .clear
        appearance.backgroundImage = nil
        self.controlToolbar?.standardAppearance = appearance
        self.controlToolbar?.scrollEdgeAppearance = appearance
        if #available(iOS 26.0, *) {
            self.controlToolbar?.items?.forEach { $0.hidesSharedBackground = true }
        }
        self.pausedLabel?.text = self.pausedLabel?.text?.localizedVariant
        if let doubleTap = self.doubleTapGestureRecognizer {
            // Let a double tap finish before either play/pause or scrubbing can change the timer.
            self.singleTapGestureRecognizer?.require(toFail: doubleTap)
            self.dragValueLongPressGestureRecognizer?.require(toFail: doubleTap)
        }
        if let singleTap = self.singleTapGestureRecognizer {
            self.leftSwipeGestureRecognizer?.require(toFail: singleTap)
            self.rightSwipeGestureRecognizer?.require(toFail: singleTap)
            self.dragValueLongPressGestureRecognizer?.require(toFail: singleTap)
        }
        
        self.configureAccessibleTimerControls()

        self.timer?.tickHandler = self.tickHandler
        self.timer?.transitionHandler = self.transitionHandler
        self.setToolbarEnablements()
    }
    
    /* ############################################################## */
    /**
     Called before the screen is displayed.
     
     - parameter inIsAnimated: True, if animated.
     */
    override func viewWillAppear(_ inIsAnimated: Bool) {
        self.navigationController?.isNavigationBarHidden = true
        UIApplication.shared.isIdleTimerDisabled = true // This makes sure we don't fall asleep.
        super.viewWillAppear(inIsAnimated)
        RiValT_Settings().flush()
        if self.forceStart || RiValT_Settings().startTimerImmediately {
            self.flashGreen()
            self.timer?.start()
            self.forceStart = false
        } else {
            self.timer?.stop()
        }
        
        self.exposeCurrentDisplay()
        self.updateDisplays()
        self.showToolbar()
    }

    /* ############################################################## */
    /**
     Called before the screen is hidden.
     
     - parameter inIsAnimated: True, if animated.
     */
    override func viewWillDisappear(_ inIsAnimated: Bool) {
        self.navigationController?.isNavigationBarHidden = false
        super.viewWillDisappear(inIsAnimated)
        // A confirmed file import can pop straight to the Group Editor without going through stopHit().
        if self.isMovingFromParent {
            self.timer?.tickHandler = nil
            self.timer?.transitionHandler = nil
        }
        self.timer?.stop()
        self._soundPlayer.stop()
        self._autoHideTimer?.invalidate()
        self._autoHideTimer = nil
        self._alarmTimer?.invalidate()
        self._alarmTimer = nil
        UIApplication.shared.isIdleTimerDisabled = false
        self.watchDelegate?.publishSnapshot()
    }
    
    /* ############################################################## */
    /**
     This allows Catalyst apps to use the keyboard to control the timer, like gestures.
     
     - parameter inKeyPresses: The pressed keys.
     - parameter inEvent: The event, creating the keypresses.
     */
    override func pressesBegan(_ inKeyPresses: Set<UIPress>, with inEvent: UIPressesEvent?) {
        var didHandleEvent = false
        guard let timer = self.timer,
              let groupCount = timer.group?.count
        else { return }
        
        for press in inKeyPresses {
            guard !didHandleEvent,
                  let key = press.key
            else { continue }
            
            switch key.charactersIgnoringModifiers {
            case UIKeyCommand.inputLeftArrow:
                didHandleEvent = true
                if !(timer.isTimerAtStart && !timer.isTimerAtEnd) || 1 < groupCount {
                    self.rewindHit()
                } else if timer.isTimerInAlarm {
                    didHandleEvent = true
                    playPauseHit()
                }

            case UIKeyCommand.inputRightArrow:
                didHandleEvent = true
                if !(timer.isTimerAtStart && !timer.isTimerAtEnd) || 1 < groupCount {
                    self.fastForwardHit()
                } else if timer.isTimerInAlarm {
                    didHandleEvent = true
                    playPauseHit()
                }

            case UIKeyCommand.inputEscape:
                self.stopHit()

            case " ":
                didHandleEvent = true
                if timer.isTimerRunning {
                    self.playPauseHit()
                } else if timer.isTimerAtStart {
                    timer.start()
                } else if timer.isTimerInAlarm {
                    playPauseHit()
                } else {
                    playPauseHit()
                }

            default:
                if timer.isTimerInAlarm {
                    didHandleEvent = true
                    playPauseHit()
                }
            }
        }
        
        if !didHandleEvent {
            super.pressesBegan(inKeyPresses, with: inEvent)
        }
        
        self.showToolbar()
    }

    /* ################################################################## */
    /**
     This will assign us as the "owner" of our embedded displays.
     
     - parameter inSegue: The segue instance.
     - parameter sender: Ignored.
     */
    override func prepare(for inSegue: UIStoryboardSegue, sender: Any?) {
        if let destination = inSegue.destination as? RiValT_RunningTimer_Numerical_ViewController {
            destination.myContainer = self
            self.numericalDisplayController = destination
        } else if let destination = inSegue.destination as? RiValT_RunningTimer_Circular_ViewController {
            destination.myContainer = self
            self.circularDisplayController = destination
        } else if let destination = inSegue.destination as? RiValT_RunningTimer_Stoplights_ViewController {
            destination.myContainer = self
            self.stoplightDisplayController = destination
        }
    }
}

/* ###################################################################################################################################### */
// MARK: Instance Methods
/* ###################################################################################################################################### */
extension RiValT_RunningTimer_ContainerViewController {
    /* ################################################################## */
    /**
     Triggers a selection haptic.
     */
    func selectionHaptic() {
        self._selectionFeedbackGenerator.selectionChanged()
        self._selectionFeedbackGenerator.prepare()
    }
    
    /* ################################################################## */
    /**
     Triggers an impact haptic.
     
     - parameter inIntensity: 0.0 -> 1.0, with 0 being the least, and 1 being the most. Optional (default is 0.5)
     */
    func impactHaptic(_ inIntensity: CGFloat = 0.5) {
        self._impactFeedbackGenerator.impactOccurred(intensity: inIntensity)
        self._impactFeedbackGenerator.prepare()
    }

    /* ############################################################## */
    /**
     This shows the current display, and hides the others.
     */
    func exposeCurrentDisplay() {
        guard let group = self.timer?.group else { return }
        
        switch group.displayType {
        case .circular:
            self.numericalTimerContainerView?.isHidden = true
            self.circularContainerView?.isHidden = false
            self.stoplightTimerContainerView?.isHidden = true

        case .numerical:
            self.numericalTimerContainerView?.isHidden = false
            self.circularContainerView?.isHidden = true
            self.stoplightTimerContainerView?.isHidden = true

        case .stoplights:
            self.numericalTimerContainerView?.isHidden = true
            self.circularContainerView?.isHidden = true
            self.stoplightTimerContainerView?.isHidden = false
        }
    }
    
    /* ############################################################## */
    /**
     This animates the toolbar into visibility.
     */
    func showToolbar() {
        guard RiValT_Settings().displayToolbar
        else {
            self._autoHideTimer?.delegate = nil
            self._autoHideTimer?.invalidate()
            self._autoHideTimer = nil
            self.controlToolbar?.isHidden = true
            self.controlToolbar?.alpha = 1.0
            return
        }
        
        self.controlToolbar?.isHidden = false
        
        guard self.timer?.isTimerRunning ?? false else {
            self.controlToolbar?.alpha = 1.0
            return
        }
        
        if RiValT_Settings().autoHideToolbar,
           nil == self._autoHideTimer || !(self._autoHideTimer?.isRunning ?? false) {
            self._autoHideTimer?.delegate = nil
            self._autoHideTimer?.invalidate()
            self._autoHideTimer = nil

            self._autoHideTimer = RVS_BasicGCDTimer(timeIntervalInSeconds: Self._autoHidePeriodInSeconds,
                                                    delegate: self,
                                                    leewayInMilliseconds: 100,
                                                    onlyFireOnce: true,
                                                    queue: .main, isWallTime: true)
            self._autoHideTimer?.isRunning = true
            
            if 1.0 > (self.controlToolbar?.alpha ?? 1) {
                self.controlToolbar?.alpha = 0.0
                view.layoutIfNeeded()
                UIView.animate(withDuration: Self._autoHideAnimationDurationInSeconds,
                               animations: { [weak self] in
                                                self?.controlToolbar?.alpha = 1.0
                                                self?.view.layoutIfNeeded()
                                            },
                               completion: nil
                )
            }
        } else {
            self._autoHideTimer?.isRunning = (self.timer?.isTimerRunning ?? false)
        }
    }
    
    /* ############################################################## */
    /**
     This animates the toolbar into invisibility.
     */
    func hideToolbar() {
        self._autoHideTimer?.invalidate()
        self._autoHideTimer = nil
        self.controlToolbar?.isHidden = true

        guard RiValT_Settings().displayToolbar,
              RiValT_Settings().autoHideToolbar
        else { return }
        
        self.controlToolbar?.alpha = 1.0
        view.layoutIfNeeded()
        UIView.animate(withDuration: Self._autoHideAnimationDurationInSeconds,
                       animations: { [weak self] in
                                        self?.controlToolbar?.alpha = 0.0
                                        self?.view.layoutIfNeeded()
                                    },
                       completion: nil
        )
    }
    
    /* ############################################################## */
    /**
     This resets the timer to the start.
     */
    func rewindHit() {
        if self.timer?.isTimerInAlarm == true, self.isLastTimer {
            self.rewindToGroupStart()
            return
        }
        self._alarmTimer?.isRunning = false
        if self.timer?.isTimerAtStart ?? false,
           let prevTimer = self.prevTimer {
            self.timer?.tickHandler = nil
            self.timer?.transitionHandler = nil
            self.timer?.stop()
            self.timer = nil
            prevTimer.stop()
            prevTimer.tickHandler = self.tickHandler
            prevTimer.transitionHandler = self.transitionHandler
            prevTimer.isSelected = true
            self.timer = prevTimer
            self.watchDelegate?.updateSettings()
            if let row = self.timer?.indexPath?.row {
                self.flashTimerNumber(row)
            }
        } else {
            self.timer?.stop()
        }
        
        self.updateDisplays()
    }

    /// Return to the group's first playable preset and leave it waiting for Play on this screen.
    func rewindToGroupStart() {
        guard let first = self.groupTimers.first(where: { $0.startingTimeInSeconds > 0 }) ?? self.timer else { return }
        rewind(to: first)
    }

    /// Installs a rewound preset on this screen without applying the automatic-start preference.
    func rewind(to first: Timer) {
        guard let current = self.timer else { return }
        self._alarmTimer?.isRunning = false
        self._soundPlayer.stop()
        self._autoHideTimer?.isRunning = false
        if first !== current {
            current.tickHandler = nil
            current.transitionHandler = nil
            current.stop()
            first.stop()
            first.tickHandler = self.tickHandler
            first.transitionHandler = self.transitionHandler
            first.isSelected = true
            self.timer = first
            self.watchDelegate?.updateSettings()
            self.exposeCurrentDisplay()
            self.numericalDisplayController?.view.setNeedsLayout()
            if let row = first.indexPath?.row { self.flashTimerNumber(row) }
        } else {
            current.stop()
        }
        self.showToolbar()
        self.updateDisplays()
    }
    
    /* ############################################################## */
    /**
     This stops the timer, and dismisses the screen.
     */
    func stopHit() {
        self._alarmTimer?.isRunning = false
        self._alarmTimer?.invalidate()
        self._alarmTimer = nil
        self._autoHideTimer?.isRunning = false
        self._autoHideTimer?.invalidate()
        self._autoHideTimer = nil
        self.flashRed(true)
        if let timer = self.timer {
            self.timer = nil
            timer.transitionHandler = nil
            timer.tickHandler = nil
            timer.stop()
        }
        self.navigationController?.popViewController(animated: true)
    }
    
    /* ############################################################## */
    /**
     This either pauses a running timer, resumes a paused timer, or starts a stopped timer.
     */
    func playPauseHit() {
        self._alarmTimer?.isRunning = false
        if self.timer?.isTimerRunning ?? false {
            self.flashCyan()
            self._autoHideTimer?.isRunning = false
            self.timer?.pause()
            self.updateDisplays()
        } else {
            if self.timer?.isTimerPaused ?? false {
                self.flashGreen()
                self._autoHideTimer?.isRunning = true
                self.timer?.resume()
            } else if self.timer?.isTimerInAlarm ?? false,
                      let oldRow = self.timer?.indexPath?.row,
                      let timer = self.firstTimer {
                self.timer?.stop()
                self.timer = nil
                timer.stop()
                timer.isSelected = true
                timer.tickHandler = self.tickHandler
                timer.transitionHandler = self.transitionHandler
                self.timer = timer
                self.watchDelegate?.updateSettings()
                if let row = self.timer?.indexPath?.row,
                   row != oldRow {
                    self.flashTimerNumber(row)
                }
            } else {
                self.flashGreen()
                self.impactHaptic()
                self._autoHideTimer?.isRunning = true
                self.timer?.start()
           }
            self.updateDisplays()
        }
    }

    /* ############################################################## */
    /**
     This pushes the timer to the end (alarm state).
     */
    func fastForwardHit() {
        self._alarmTimer?.isRunning = false
        if self.timer?.isTimerAtStart ?? false || self.timer?.isTimerAtEnd ?? false,
           !(self.timer?.isTimerRunning ?? false),
           let nextTimer = self.nextTimer {
            self.timer?.tickHandler = nil
            self.timer?.transitionHandler = nil
            self.timer?.stop()
            self.timer = nil
            nextTimer.stop()
            nextTimer.tickHandler = self.tickHandler
            nextTimer.transitionHandler = self.transitionHandler
            nextTimer.isSelected = true
            self.timer = nextTimer
            self.watchDelegate?.updateSettings()
            if let row = self.timer?.indexPath?.row {
                self.flashTimerNumber(row)
            }
        } else {
            self.timer?.end()
            self.alarmReached()
        }
        
        self.updateDisplays()
    }
    
    /* ############################################################## */
    /**
     This flashes the screen briefly cyan (pause)
     */
    func flashCyan() {
        self.flasherView?.backgroundColor = UIColor(named: "Paused-Color")
        self.impactHaptic(1.0)
        UIView.animate(withDuration: Self._flashDurationInSeconds,
                       animations: { [weak self] in
                                        self?.flasherView?.backgroundColor = .clear
                                    },
                       completion: nil
        )
    }
    
    /* ############################################################## */
    /**
     This flashes the screen briefly green
     */
    func flashGreen() {
        guard self.shouldFlash else { return }
        self.flasherView?.backgroundColor = UIColor(named: "Start-Color")
        self.impactHaptic()
        UIView.animate(withDuration: Self._flashDurationInSeconds,
                       animations: { [weak self] in
                                        self?.flasherView?.backgroundColor = .clear
                                    },
                       completion: nil
        )
    }

    /* ############################################################## */
    /**
     This flashes the screen briefly yellow
     */
    func flashYellow() {
        guard self.shouldFlash else { return }
        self.flasherView?.backgroundColor = UIColor(named: "Warn-Color")
        self.impactHaptic()
        UIView.animate(withDuration: Self._flashDurationInSeconds,
                       animations: { [weak self] in
                                        self?.flasherView?.backgroundColor = .clear
                                    },
                       completion: nil
        )
    }

    /* ############################################################## */
    /**
     This flashes the screen briefly red
     */
    func flashRed(_ inIsHard: Bool = false) {
        guard self.timer?.isTimerInAlarm ?? false || self.shouldFlash else { return }
        self.impactHaptic(inIsHard ? 1.0 : 0.5)
        self.flasherView?.backgroundColor = UIColor(named: "Final-Color")
        UIView.animate(withDuration: Self._flashDurationInSeconds,
                       animations: { [weak self] in
                                        self?.flasherView?.backgroundColor = .clear
                                    },
                       completion: nil
        )
    }

    /* ############################################################## */
    /**
     This flashes the given timer number, in an expanding and fading image.
     */
    func flashTimerNumber(_ inNumber: Int) {
        guard let view = view else { return }
        
        let timerLabel = UILabel()
        view.addSubview(timerLabel)
        timerLabel.translatesAutoresizingMaskIntoConstraints = false
        timerLabel.centerXAnchor.constraint(equalTo: view.centerXAnchor).isActive = true
        timerLabel.centerYAnchor.constraint(equalTo: view.centerYAnchor).isActive = true
        timerLabel.text = isHighContrastMode ? "" : String(inNumber + 1)    // No flash for high contrast.
        timerLabel.textAlignment = .center
        timerLabel.translatesAutoresizingMaskIntoConstraints = false
        timerLabel.font = .monospacedDigitSystemFont(ofSize: view.bounds.size.height * 3, weight: .bold)
        timerLabel.transform = timerLabel.transform.scaledBy(x: 0.1, y: 0.1)
        timerLabel.textColor = UIColor(named: "Paused-Color")

        flasherView?.backgroundColor = UIColor(named: "Paused-Color")
        UIView.animate(withDuration: Self._flashDurationInSeconds,
                       animations: { [weak self] in
                                        timerLabel.transform = CGAffineTransform.identity
                                        timerLabel.alpha = 0.0
                                        self?.flasherView?.backgroundColor = .clear
                                    },
                       completion: { _ in timerLabel.removeFromSuperview() }
        )
    }

    /// The three displays share a single VoiceOver control for reading and operating the countdown.
    private func configureAccessibleTimerControls() {
        guard let surface = flasherView, let position = timeSetSwipeContainerView, let toolbar = controlToolbar else { return }
        surface.isAccessibilityElement = true
        surface.accessibilityTraits = [.button, .updatesFrequently]
        surface.accessibilityHint = "SLUG-ACC-TIMER-GESTURE-HINT".localizedVariant
        surface.accessibilityLabelBlock = { [weak self] in self?.playPauseToolbarItem?.accessibilityLabel }
        let remainingTime: () -> String? = { [weak self] in
            guard let remaining = self?.displayedRemaining else { return nil }
            return Duration.seconds(remaining).formatted(.units(allowed: [.hours, .minutes, .seconds], width: .wide))
        }
        surface.accessibilityValueBlock = remainingTime
        surface.accessibilityActivateBlock = { [weak self] in
            guard let self, let item = playPauseToolbarItem, item.isEnabled else { return false }
            toolbarItemHit(item)
            return true
        }
        surface.accessibilityCustomActionsBlock = { [weak self] in
            guard let self, controlToolbar?.isHidden == true else { return nil }
            return [rewindToolbarItem, fastForwardToolbarItem, stopToolbarItem].compactMap { item in
                guard let item, item.isEnabled, let label = item.accessibilityLabel else { return nil }
                return UIAccessibilityCustomAction(name: label) { [weak self] _ in
                    guard let self, item.isEnabled else { return false }
                    toolbarItemHit(item)
                    return true
                }
            }
        }
        // Keep scrubbing available even before a sighted user would reveal the temporary slider.
        position.isAccessibilityElement = true
        position.accessibilityTraits = [.adjustable, .updatesFrequently]
        position.accessibilityLabel = "SLUG-ACC-TIMER-POSITION-LABEL".localizedVariant
        position.accessibilityHint = "SLUG-ACC-TIMER-POSITION-HINT".localizedVariant
        position.accessibilityValueBlock = remainingTime
        position.accessibilityIncrementBlock = { [weak self] in self?.adjustCountdownPosition(by: 1) }
        position.accessibilityDecrementBlock = { [weak self] in self?.adjustCountdownPosition(by: -1) }
        view.accessibilityElements = [surface, position, toolbar]
    }

    /* ############################################################## */
    /**
     This enables (or disables) toolbar items, as necessary for the current state.
     */
    func setToolbarEnablements() {
        guard let timer = self.timer else { return }
        let isInAlarm = displayedMode == .alarm
        let remaining = combinedPreview?.remaining ?? timer.currentTime
        self.stopToolbarItem?.isEnabled = true
        self.fastForwardToolbarItem?.isEnabled = !isInAlarm
        self.rewindToolbarItem?.isEnabled = isInAlarm || remaining < timer.startingTimeInSeconds || self.prevTimer != nil
        self.playPauseToolbarItem?.image = UIImage(systemName: "\(displayIsRunning ? "pause" : "play").fill")
        
        self.rewindToolbarItem?.accessibilityLabel = "SLUG-ACC-REWIND-LABEL".localizedVariant
        self.rewindToolbarItem?.accessibilityHint = "SLUG-ACC-REWIND-HINT".localizedVariant
        
        self.stopToolbarItem?.accessibilityLabel = "SLUG-ACC-STOP-LABEL".localizedVariant
        self.stopToolbarItem?.accessibilityHint = "SLUG-ACC-STOP-HINT".localizedVariant
        
        if isInAlarm {
            self.playPauseToolbarItem?.accessibilityLabel = "SLUG-ACC-DISMISS-ALARM-LABEL".localizedVariant
            self.playPauseToolbarItem?.accessibilityHint = "SLUG-ACC-DISMISS-ALARM-HINT".localizedVariant
        } else if displayIsRunning {
            self.playPauseToolbarItem?.accessibilityLabel = "SLUG-ACC-PAUSE-LABEL".localizedVariant
            self.playPauseToolbarItem?.accessibilityHint = "SLUG-ACC-PAUSE-HINT".localizedVariant
        } else if case .paused = displayedMode {
            self.playPauseToolbarItem?.accessibilityLabel = "SLUG-ACC-RESUME-LABEL".localizedVariant
            self.playPauseToolbarItem?.accessibilityHint = "SLUG-ACC-RESUME-HINT".localizedVariant
        } else {
            self.playPauseToolbarItem?.accessibilityLabel = "SLUG-ACC-PLAY-LABEL".localizedVariant
            self.playPauseToolbarItem?.accessibilityHint = "SLUG-ACC-PLAY-HINT".localizedVariant
        }
        
        self.fastForwardToolbarItem?.accessibilityLabel = "SLUG-ACC-FAST-FORWARD-LABEL".localizedVariant
        self.fastForwardToolbarItem?.accessibilityHint = "SLUG-ACC-FAST-FORWARD-HINT".localizedVariant
    }

    /* ############################################################## */
    /**
     Updates all the embeds.
     */
    func updateDisplays() {
        if !isDragging {
            scrubPreview = nil
        }
        self.setToolbarEnablements()
        self.watchDelegate?.publishSnapshot()
        if case .paused = displayedMode {
            self.pausedLabel?.isHidden = false
        } else {
            self.pausedLabel?.isHidden = true
        }
        self.numericalDisplayController?.updateUI()
        self.circularDisplayController?.updateUI()
        self.stoplightDisplayController?.updateUI()
    }
    
    /* ############################################################## */
    /**
     Called when this timer reaches the end.
     */
    func alarmReached() {
        self._alarmTimer?.isRunning = false
        if nil != self.nextTimer {
            self.triggerTransitionAlarm()
        } else {
            self.triggerFinalAlarm()
        }
    }
    
    /* ############################################################## */
    /**
     Called when this timer transitions to the next timer.
     */
    func triggerTransitionAlarm() {
        if let timer = self.nextTimer {
            self._suppressFlash = true
            self.timer?.tickHandler = nil
            self.timer?.transitionHandler = nil
            self.playTransitionSound()
            self.timer?.stop()
            self.timer = nil
            timer.isSelected = true
            timer.stop()
            self.timer = timer
            self.timer?.start()
            if .warning == timer.timerMode {
                self.flashYellow()
            } else if .final == timer.timerMode {
                self.flashRed()
            }
            self.updateDisplays()
            self.timer?.tickHandler = self.tickHandler
            self.timer?.transitionHandler = self.transitionHandler
            self.watchDelegate?.updateSettings()
        } else {
            self._suppressFlash = false
            self.flashRed(true)
        }
    }

    /* ############################################################## */
    /**
     Called when all timers in the group are done.
     */
    func triggerFinalAlarm() {
        self._suppressFlash = false
        self.flashRed(true)
        self.playAlarmSound()
        self.watchDelegate?.updateSettings()
        self._alarmTimer?.isRunning = true
    }
    
    /* ############################################################## */
    /**
     This just plays an alarm sound, vibrates the phone, or does nothing.
     */
    func playAlarmSound() {
        guard let soundType = self.timer?.group?.soundType else { return }
        switch soundType {
        case .sound(soundFileName: let soundFileURLString):
            if let actualURLString = RiValT_Settings.soundURIs.first(where: { $0.contains(soundFileURLString) }),
               let soundURL = URL(string: actualURLString) {
                self._soundPlayer.play(soundURL, loops: -1)
            }

        case .vibrate:
            self._soundPlayer.stop()  // Belt and suspenders.
            AudioServicesPlayAlertSound(kSystemSoundID_Vibrate)

        case .soundVibrate(soundFileName: let soundFileURLString):
            if let actualURLString = RiValT_Settings.soundURIs.first(where: { $0.contains(soundFileURLString) }),
               let soundURL = URL(string: actualURLString) {
                self._soundPlayer.play(soundURL, loops: -1)
            }
            AudioServicesPlayAlertSound(kSystemSoundID_Vibrate)
            
        case .none:
            self._soundPlayer.stop()
        }
    }
    
    /* ############################################################## */
    /**
     This just plays the transition sound.
     */
    func playTransitionSound() {
        if let transitionSoundURLString = self.timer?.group?.transitionSoundFilename,
           let actualURLString = RiValT_Settings.transitionSoundURIs.first(where: { $0.contains(transitionSoundURLString) }),
           let transitionSoundURL = URL(string: actualURLString) {
            self._soundPlayer.play(transitionSoundURL, loops: 0)
        }
    }
}

/* ###################################################################################################################################### */
// MARK: Callbacks
/* ###################################################################################################################################### */
extension RiValT_RunningTimer_ContainerViewController {
    /* ############################################################## */
    /**
     Called when the user does a right-swipe
     
     - parameter: Ignored.
     */
    @IBAction func rightSwipeReceived(_: Any) {
        self._alarmTimer?.isRunning = false
        self._soundPlayer.stop()
        if !RiValT_Settings().displayToolbar {
            self.fastForwardHit()
            self.updateDisplays()
        }
    }
    
    /* ############################################################## */
    /**
     Called when the user does a left-swipe
     
     - parameter: Ignored.
     */
    @IBAction func leftSwipeReceived(_: Any) {
        self._alarmTimer?.isRunning = false
        self._soundPlayer.stop()
        if !RiValT_Settings().displayToolbar {
            self.rewindHit()
            self.updateDisplays()
        }
    }
    
    /* ############################################################## */
    /**
     Stops the timer and returns to the previous screen in either toolbar or gesture mode.
     
     - parameter: Ignored.
     */
    @IBAction func doubleTapReceived(_: Any) {
        self._alarmTimer?.isRunning = false
        self._soundPlayer.stop()
        self.stopHit()
    }
    
    /* ############################################################## */
    /**
     Called when the user taps on the screen once.
     
     - parameter: Ignored.
     */
    @IBAction func singleTapReceived(_: Any) {
        if self.timer?.isTimerInAlarm == true {
            self.rewindToGroupStart()
            return
        }
        self._alarmTimer?.isRunning = false
        self._soundPlayer.stop()
        if !RiValT_Settings().displayToolbar {
            self.playPauseHit()
        } else if RiValT_Settings().autoHideToolbar {
            self.showToolbar()
        }
        
        self.updateDisplays()
    }
    
    /// Use the same elapsed-time scale for the touch slider and the accessible adjustment.
    private func setCountdownPosition(_ elapsed: Int, in countdown: TimerCountdown) {
        let position = countdown.position(atElapsedTime: elapsed)
        let changedTimer = position.timer !== countdown.timer
        if changedTimer {
            countdown.timer.tickHandler = nil
            countdown.timer.transitionHandler = nil
            countdown.timer.stop()
            self.timer = position.timer
            position.timer.isSelected = true
            position.timer.tickHandler = self.tickHandler
            position.timer.transitionHandler = self.transitionHandler
        }
        let changedTime = position.remaining != position.timer.currentTime
        if changedTimer || changedTime {
            self.selectionHaptic()
        }
        if _combineTimers {
            position.timer.seek(toRemaining: position.remaining)
        } else if changedTime {
            position.timer.currentTime = position.remaining
            if case .paused = position.timer.timerMode {
                position.timer.resume()
            }
        }
        if changedTimer {
            self.watchDelegate?.updateSettings()
        }
        if let slider = self._timeSetSlider {
            slider.value = Float(elapsed)
            scrubPreview = (position.remaining, position.timer.timerMode)
        }
        self.timeSetDisplayLabel?.text = TimerEngine.timerDisplay(for: countdown.totalDuration - elapsed)
        self.updateDisplays()
    }

    /// Advances or rewinds the countdown by one tenth of the range for an accessibility adjustment.
    private func adjustCountdownPosition(by direction: Int) {
        guard let countdown, countdown.totalDuration > 0 else { return }
        let elapsed = countdown.totalDuration - countdown.remaining
        // Move one tenth of the range, as a native slider does, and land exactly on either end.
        let step = max(1, countdown.totalDuration / 10)
        let target = min(countdown.totalDuration, max(0, elapsed + direction * step))
        guard target != elapsed else { return }
        let timer = countdown.timer
        if timer.isTimerInAlarm {
            self._alarmTimer?.isRunning = false
            self._soundPlayer.stop()
        }
        if !_combineTimers, !timer.isTimerRunning {
            timer.start()
            timer.pause()
        }
        setCountdownPosition(target, in: countdown)
        if target == 0 {
            self.timer?.stop()
            updateDisplays()
        } else if _combineTimers, target == countdown.totalDuration {
            triggerFinalAlarm()
        }
    }

    /* ############################################################## */
    /**
     The long-press on the bottom of the screen was detected.
     
     - parameter inGestureRecognizer: The gesture recognizer that was triggered.
     */
    @IBAction func longPressGestureDetected(_ inGestureRecognizer: UILongPressGestureRecognizer) {
        /* ############################################################## */
        /**
         This prepares the time set slider.
         - parameter atThisLocation: A float, from 0, to 1, with the starting thumb location (0 is left, 1 is right).
         */
        func _prepareSlider(atThisLocation inLocation: Float) {
            guard let timeSetSwipeDetectorView = self.timeSetSwipeContainerView,
                  let countdown = self.countdown
            else { return }
            
            self._timeSetSlider?.removeFromSuperview()
            self._timeSetSlider = nil
            
            let slider = UISlider()
            slider.accessibilityLabel = "SLUG-ACC-TIMER-POSITION-LABEL".localizedVariant
            slider.accessibilityHint = "SLUG-ACC-TIMER-POSITION-HINT".localizedVariant
            slider.maximumValue = Float(countdown.totalDuration)
            slider.minimumValue = 0.0
            slider.value = inLocation * slider.maximumValue

            timeSetSwipeDetectorView.addSubview(slider)
            slider.translatesAutoresizingMaskIntoConstraints = false
            slider.leadingAnchor.constraint(equalTo: timeSetSwipeDetectorView.leadingAnchor).isActive = true
            slider.trailingAnchor.constraint(equalTo: timeSetSwipeDetectorView.trailingAnchor).isActive = true
            slider.centerYAnchor.constraint(equalTo: timeSetSwipeDetectorView.centerYAnchor).isActive = true
            self.timeSetDisplayLabel?.isHidden = false
            self.timeSetDisplayLabel?.text = TimerEngine.timerDisplay(for: countdown.remaining)
            self._timeSetSlider = slider
        }
        
        guard let detectionView = self.longPressDetectionView,
              !detectionView.isHidden,
              detectionView.bounds.width > 0,
              let countdown = self.countdown
        else {
            inGestureRecognizer.state = .cancelled
            self.timeSetDisplayLabel?.isHidden = true
            self._timeSetSlider?.removeFromSuperview()
            self._timeSetSlider = nil
            self.updateDisplays()
            return
        }
        
        let timer = countdown.timer
        let gestureLocation = inGestureRecognizer.location(in: detectionView)
        let fraction = Float(gestureLocation.x / detectionView.bounds.width)
        let location = _combineTimers ? min(1, max(0, fraction)) : fraction
        
        switch inGestureRecognizer.state {
        case .began:
            if (0...1).contains(location) {
                self.impactHaptic(1.0)
                if _combineTimers, timer.isTimerInAlarm {
                    self._alarmTimer?.isRunning = false
                    self._soundPlayer.stop()
                }
                if !_combineTimers, !timer.isTimerRunning {
                    timer.start()
                    timer.pause()
                }
                _prepareSlider(atThisLocation: location)
            }
            
            fallthrough

        case .changed:
            if (0...1).contains(location) {
                setCountdownPosition(Int(round(Float(countdown.totalDuration) * location)), in: countdown)
            }

        default:
            self.impactHaptic()
            self.timeSetDisplayLabel?.isHidden = true
            let elapsed = self._timeSetSlider.map { Int($0.value.rounded()) }
            self._timeSetSlider?.removeFromSuperview()
            self._timeSetSlider = nil
            if _combineTimers, let elapsed {
                // A stationary finger can outlast the selected timer. Resume from the thumb's exact position.
                if elapsed == 0 {
                    timer.stop()
                } else {
                    let position = countdown.position(atElapsedTime: elapsed)
                    position.timer.seek(toRemaining: position.remaining)
                    if elapsed == countdown.totalDuration, inGestureRecognizer.state == .ended {
                        self.triggerFinalAlarm()
                    }
                }
            } else if countdown.remaining == countdown.totalDuration {
                timer.stop()
            }
            self.updateDisplays()
        }
    }
    
    /* ############################################################## */
    /**
     One of the toolbar controls was hit.
     
     - parameter inSender: The item that was activated.
     */
    @IBAction func toolbarItemHit(_ inSender: UIBarButtonItem) {
        self._alarmTimer?.isRunning = false
        self._soundPlayer.stop()
        self.selectionHaptic()
        if stopToolbarItem == inSender {
            self.stopHit()
        } else if rewindToolbarItem == inSender {
            rewindHit()
        } else if fastForwardToolbarItem == inSender {
            fastForwardHit()
        } else if playPauseToolbarItem == inSender {
            self.playPauseHit()
        }
        
        self.showToolbar()
        self.updateDisplays()
    }
    
    /* ############################################################## */
    /**
     This is called by the model, and represents one "tick" of the timer.
     
     - parameter: The timer instance (ignored).
     */
    func tickHandler(_: Timer) {
        if !self.isDragging {
            self.selectionHaptic()
            self.updateDisplays()
        }
    }

    /* ############################################################## */
    /**
     This is called by the model, and represents a transition, from one state to another.
     
     - parameter inTimer: The timer instance.
     - parameter inFromMode: The state the timer is moving from (ignored).
     - parameter inToMode: The new timer state.
     */
    func transitionHandler(_ inTimer: Timer, _ inFromMode: TimerEngine.Mode, _ inToMode: TimerEngine.Mode) {
        // The engine delivers callbacks on main asynchronously. A command or group transition may already have replaced this timer.
        guard inTimer === self.timer else { return }
        if !self.isDragging,
           .stopped != inFromMode {
            self.impactHaptic(1.0)
            switch inToMode {
            case .countdown:
                if !self._suppressFlash {
                    self.flashGreen()
                } else {
                    self._suppressFlash = false
                }

            case .warning:
                if !self._suppressFlash {
                    self.flashYellow()
                } else {
                    self._suppressFlash = false
                }
                
            case .final:
                if !self._suppressFlash {
                    self.flashRed()
                } else {
                    self._suppressFlash = false
                }
                
            case .alarm:
                // Fast-forward handles its alarm immediately. A later callback must not start it again.
                if inTimer.isTimerInAlarm, self._alarmTimer?.isRunning != true {
                    self.alarmReached()
                }
                
            case .paused, .stopped:
                if !self.isDragging {
                    self.flashCyan()
                }
            }
        }
    }
}

/* ###################################################################################################################################### */
// MARK: RVS_BasicGCDTimerDelegate Conformance
/* ###################################################################################################################################### */
extension RiValT_RunningTimer_ContainerViewController: RVS_BasicGCDTimerDelegate {
    /* ############################################################## */
    /**
     Called when the timer fires.
     
     - parameter inTimer: The timer
     */
    func basicGCDTimerCallback(_ inTimer: RVS_BasicGCDTimer) {
        DispatchQueue.main.async { [weak self] in
            switch inTimer {
            case self?._autoHideTimer:
                #if DEBUG
                    print("Triggering the auto-hide timer")
                #endif
                if self?.timer?.isTimerRunning ?? false {
                    self?.hideToolbar()
                } else {
                    self?._autoHideTimer = nil
                    self?.showToolbar() // This ensures that we restart the timer.
                }
                
            case self?._alarmTimer:
                guard self?._alarmTimer?.isRunning == true, self?.timer?.isTimerInAlarm == true else { return }
                #if DEBUG
                    print("Triggering the alarm timer")
                #endif
                self?.flashRed(true)
                guard let soundType = self?.timer?.group?.soundType else { return }
                switch soundType {
                case .vibrate, .soundVibrate:
                    AudioServicesPlayAlertSound(kSystemSoundID_Vibrate)
                    
                default:
                    break
                }
            default:
                break
            }
        }
    }
}
