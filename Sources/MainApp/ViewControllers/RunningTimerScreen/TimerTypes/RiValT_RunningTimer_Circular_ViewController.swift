/*
 © Copyright 2018-2026, The Great Rift Valley Software Company. All rights reserved.
 
 This code is proprietary code, and is not licensed for reuse.
 It is NOT to be reused or combined into any application,
 unless done so, specifically under written license from The Great Rift Valley Software Company.
 
 The Great Rift Valley Software Company: https://riftvalleysoftware.com
 */

import UIKit
import RVS_Generic_Swift_Toolbox
import RVS_UIKit_Toolbox

/* ################################################################################################################################## */
// MARK: RiValT_CirlcleDisplayView
/* ################################################################################################################################## */
/**
 Draws the remaining time as a ring of colored phases. A shared mask sweeps counterclockwise
 along the timeline. The timer engine remains responsible for transitions and alarms.
 */
class RiValT_CirlcleDisplayView: UIView {
    /* ################################################################## */
    /**
     Fraction of the available radius used for the centerline of the ring.
     */
    private static let _circleRadiusProportion = CGFloat(0.75)

    /* ################################################################## */
    /**
     Opacity of the colored phases while the timer is stopped or paused.
     */
    private static let _disabledOpacity = Float(0.25)

    /* ################################################################## */
    /**
     Holds the phase colors in fixed positions. At zero this same layer displays the solid alarm disc.
     */
    private let _ring = CAShapeLayer()

    /* ################################################################## */
    /**
     Reveals the part of the ring still on the clock. One moving edge crosses all the color boundaries.
     */
    private let _sweep = CAShapeLayer()

    /* ################################################################## */
    /**
     The active timer's end date lets ordinary one-second updates leave a running animation alone.
     Pausing, seeking and moving to a different timer invalidate that end date.
     */
    private var _animatedDeadline: Date?

    /* ################################################################## */
    /**
     Supplies the live countdown and the position under the user's finger while scrubbing.
     */
    weak var container: RiValT_RunningTimer_ContainerViewController? { didSet { setNeedsLayout() } }

    /* ################################################################## */
    /**
     Positions the mask on the same timeline as the digits. Core Animation interpolates the edge
     up to the next timer boundary without asking the timer engine for extra ticks.

     - parameters:
       - countdown: The active timer and any other timers included in this ring.
       - remaining: Whole seconds left on the displayed timeline, including the scrub preview.
       - dragging: Whether the user is positioning the timer manually.
     */
    private func updateSweep(_ countdown: TimerCountdown, remaining: Int, dragging: Bool) {
        let total = CGFloat(countdown.totalDuration)
        let following = countdown.followingDuration
        let timer = countdown.timer
        let now = timer.currentPreciseTime ?? TimeInterval(remaining - following)
        // At the alarm the engine can already have reset its start date. Never expose elapsed time.
        let precise = min(CGFloat(remaining), CGFloat(following) + CGFloat(now))
        let position = dragging || UIAccessibility.isReduceMotionEnabled ? CGFloat(remaining) : precise
        _sweep.strokeEnd = position / total

        guard !dragging, !UIAccessibility.isReduceMotionEnabled,
              let deadline = timer.countdownDeadline, precise > CGFloat(following) else {
            _sweep.removeAnimation(forKey: "countdown")
            _animatedDeadline = nil
            return
        }
        guard deadline != _animatedDeadline || _sweep.animation(forKey: "countdown") == nil else { return }

        let sweep = CABasicAnimation(keyPath: "strokeEnd")
        sweep.fromValue = _sweep.strokeEnd
        sweep.toValue = CGFloat(following) / total
        sweep.duration = CFTimeInterval(precise - CGFloat(following))
        sweep.timingFunction = CAMediaTimingFunction(name: .linear)
        // Hold the edge at the boundary until the main thread presents the next timer or the alarm.
        sweep.fillMode = .forwards
        sweep.isRemovedOnCompletion = false
        _sweep.add(sweep, forKey: "countdown")
        _animatedDeadline = deadline
    }

    /* ################################################################## */
    /**
     Reuses the phase layers and circular path across ticks. Layout, rotation, and explicit changes
     of position are immediate. Only elapsed time should move the edge of the ring.
     */
    override func layoutSubviews() {
        super.layoutSubviews()
        CATransaction.begin()
        CATransaction.setDisableActions(true)
        defer { CATransaction.commit() }

        guard let container, let countdown = container.countdown, let remaining = container.displayedRemaining,
              countdown.totalDuration > 0, !bounds.isEmpty else {
            _ring.isHidden = true
            _sweep.removeAnimation(forKey: "countdown")
            _animatedDeadline = nil
            return
        }
        if _ring.superlayer == nil { layer.addSublayer(_ring) }
        _ring.isHidden = false
        if _ring.frame != bounds {
            _ring.frame = bounds
            _sweep.frame = _ring.bounds
            let diameter = min(bounds.width, bounds.height)
            _ring.lineWidth = diameter / 4
            _sweep.path = UIBezierPath(arcCenter: CGPoint(x: bounds.width / 2, y: bounds.height / 2),
                                       radius: diameter * Self._circleRadiusProportion / 2,
                                       startAngle: -.pi / 2, endAngle: 1.5 * .pi, clockwise: true).cgPath
            _sweep.fillColor = nil
            _sweep.strokeColor = UIColor.black.cgColor
            // Let the color layers, rather than the mask, antialias the two circular edges.
            _sweep.lineWidth = _ring.lineWidth + 2
        }

        if container.displayedMode == .alarm, !container.displayIsRunning, remaining == 0 {
            _sweep.removeAnimation(forKey: "countdown")
            _animatedDeadline = nil
            _ring.mask = nil
            _ring.sublayers = nil
            _ring.opacity = 1
            _ring.path = _sweep.path
            _ring.fillColor = UIColor(named: "Final-Color")?.cgColor
            _ring.strokeColor = _ring.fillColor
            return
        }

        _ring.path = nil
        _ring.opacity = container.displayIsRunning ? 1 : Self._disabledOpacity
        if _ring.mask == nil { _ring.mask = _sweep }
        let total = CGFloat(countdown.totalDuration)
        let previousArcs = _ring.sublayers ?? []
        var index = 0

        /* ################################################################## */
        /**
         Assigns a phase to a slice of the common clockwise path, measured from twelve o'clock.

         - parameters:
           - start: Lower boundary in seconds remaining on the timeline.
           - end: Upper boundary in seconds remaining. Empty phases use no layer.
           - color: Asset name for the phase's stroke.
         */
        func addArc(from start: Int, to end: Int, colorNamed color: String) {
            guard start < end else { return }
            let arc: CAShapeLayer
            if index < previousArcs.count, let existing = previousArcs[index] as? CAShapeLayer {
                arc = existing
            } else {
                arc = CAShapeLayer()
                arc.fillColor = nil
                _ring.addSublayer(arc)
            }
            arc.path = _sweep.path
            arc.lineWidth = _ring.lineWidth
            arc.strokeStart = CGFloat(start) / total
            arc.strokeEnd = CGFloat(end) / total
            arc.strokeColor = UIColor(named: color)?.cgColor
            index += 1
        }

        // The last timer ends at twelve o'clock. Earlier timers occupy the ring in reverse order.
        var offset = 0
        for segment in countdown.timers.reversed() {
            let duration = segment.startingTimeInSeconds
            let final = segment.finalTimeInSeconds + 1 < duration ? segment.finalTimeInSeconds : duration
            let warning = segment.warningTimeInSeconds + 1 < duration ? segment.warningTimeInSeconds : duration
            let finalEnd = offset + final
            let warningEnd = offset + max(final, warning)
            addArc(from: offset, to: finalEnd, colorNamed: "Final-Color")
            addArc(from: finalEnd, to: warningEnd, colorNamed: "Warn-Color")
            addArc(from: warningEnd, to: offset + duration, colorNamed: "Start-Color")
            offset += duration
        }
        for arc in previousArcs.dropFirst(index) { arc.removeFromSuperlayer() }
        updateSweep(countdown, remaining: remaining, dragging: container.isDragging)
    }
}

/* ###################################################################################################################################### */
// MARK: - The Main View Controller for the Circular Running Timer -
/* ###################################################################################################################################### */
/**
 This implements the circular running timer display.
 
 The display is a "donut ring," that is "eaten away," in a counterclockwise direction, as the timer progresses.
 */
class RiValT_RunningTimer_Circular_ViewController: RiValT_RunningTimer_Base_ViewController {
    /* ############################################################## */
    /**
     This is the view that actually displays the circle.
     */
    @IBOutlet weak var circleImageDisplayView: RiValT_CirlcleDisplayView?
}

/* ###################################################################################################################################### */
// MARK: Base Class Overrides
/* ###################################################################################################################################### */
extension RiValT_RunningTimer_Circular_ViewController {
    /* ############################################################## */
    /**
     This forces the display to refresh.
     */
    override func updateUI() {
        self.circleImageDisplayView?.container = self.myContainer
        #if targetEnvironment(macCatalyst)
        // Draw the visible ring on the timer tick even if another app owns keyboard focus.
        if self.myContainer?.circularContainerView?.isHidden == false {
            self.circleImageDisplayView?.layoutIfNeeded()
        }
        #endif
    }
}
