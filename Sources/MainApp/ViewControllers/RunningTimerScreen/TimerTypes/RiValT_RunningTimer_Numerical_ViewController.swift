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
import RVS_RetroLEDDisplay

/* ###################################################################################################################################### */
// MARK: - The Main View Controller for the Numerical Running Timer -
/* ###################################################################################################################################### */
/**
 This implements the numerical (LED numbers) running timer display.
 
 It draws the LEDs, along with a blur filter (to give the "gas" appearance), and a hex grid layer (to simulate gas fluorescent displays).
 */
class RiValT_RunningTimer_Numerical_ViewController: RiValT_RunningTimer_Base_ViewController {
    /* ############################################################## */
    /**
     The color for the digital display, when in "Pause" mode.
     */
    private static let _pausedLEDColor: UIColor? = UIColor(named: "Paused-Color")

    /* ############################################################## */
    /**
     The color of the digits, when the timer is running, and is still in "Start" mode.
     */
    private static let _startLEDColor: UIColor? = UIColor(named: "Start-Color")
    
    /* ############################################################## */
    /**
     The color of the digits, when the timer is running, and is in "Warn" mode.
     */
    private static let _warnLEDColor: UIColor? = UIColor(named: "Warn-Color")
    
    /* ############################################################## */
    /**
     The color of the digits, when the timer is running, and is in "Final" mode.
     */
    private static let _finalLEDColor: UIColor? = UIColor(named: "Final-Color")
    
    /* ############################################################## */
    /**
     This is the main view, containing the digital display.
     */
    @IBOutlet weak var digitalDisplayContainerView: UIView?

    /* ############################################################## */
    /**
     The hours digit pair.
     */
    @IBOutlet weak var digitalDisplayViewHours: RVS_RetroLEDDigitalDisplay?

    /* ############################################################## */
    /**
     The minutes digit pair.
     */
    @IBOutlet weak var digitalDisplayViewMinutes: RVS_RetroLEDDigitalDisplay?

    /* ############################################################## */
    /**
     The seconds digit pair.
     */
    @IBOutlet weak var digitalDisplayViewSeconds: RVS_RetroLEDDigitalDisplay?

    /* ############################################################## */
    /**
     In order to maintain the proper aspect ratio of the digit pairs, we need to ensconce them in container views.
     This is the hours view.
     */
    @IBOutlet weak var hoursContainerView: UIView?
    
    /* ############################################################## */
    /**
     In order to maintain the proper aspect ratio of the digit pairs, we need to ensconce them in container views.
     This is the minutes view.
     */
    @IBOutlet weak var minutesContainerView: UIView?
    
    /* ############################################################## */
    /**
     In order to maintain the proper aspect ratio of the digit pairs, we need to ensconce them in container views.
     This is the seconds view.
     */
    @IBOutlet weak var secondsContainerView: UIView?
    
    /* ############################################################## */
    /**
     The filter that gives the "gas blur" effect.
     */
    @IBOutlet weak var blurFilterView: UIVisualEffectView?
    
    /* ############################################################## */
    /**
     The grid over the digital display.
     */
    @IBOutlet weak var hexGridView: RiValT_HexGridView?
}

/// Tiles a small transparent image over the digits at the resolution of the current display.
final class RiValT_HexGridView: UIImageView {
    override func awakeFromNib() {
        super.awakeFromNib()
        registerForTraitChanges([UITraitDisplayScale.self]) { (view: RiValT_HexGridView, _) in
            view.updateTile()
        }
    }

    override func didMoveToWindow() {
        super.didMoveToWindow()
        updateTile()
    }

    private func updateTile() {
        let scale = traitCollection.displayScale
        guard window != nil, scale > 0, image?.scale != scale else { return }

        // The original iPhone 18 Pro landscape grid fit 40 hexagon diameters in 402 points.
        let radius: CGFloat = 402 / (2 * 40)
        let columns = 10
        let rows = 8  // An even number repeats the stagger at the tile boundary.
        let tileWidth = (CGFloat(columns) * radius * CGFloat(3).squareRoot() * scale).rounded() / scale
        let tileHeight = (CGFloat(rows) * 1.5 * radius * scale).rounded() / scale
        let size = CGSize(width: tileWidth, height: tileHeight)
        let format = UIGraphicsImageRendererFormat()
        format.scale = scale
        format.preferredRange = .standard
        image = UIGraphicsImageRenderer(size: size, format: format).image { renderer in
            let context = renderer.cgContext
            context.setStrokeColor(UIColor.gray.withAlphaComponent(0.8).cgColor)
            context.setLineWidth(1 / scale)

            // Fit whole repeats to the pixel-aligned tile and include strokes crossing its edges.
            let width = size.width / CGFloat(columns)
            let rowSpacing = size.height / CGFloat(rows)
            for row in -1...rows {
                let y = CGFloat(row) * rowSpacing
                let offset = row.isMultiple(of: 2) ? 0 : width / 2
                for column in -1...columns {
                    let x = CGFloat(column) * width + offset
                    context.move(to: CGPoint(x: x, y: y + rowSpacing / 3))
                    context.addLine(to: CGPoint(x: x + width / 2, y: y))
                    context.addLine(to: CGPoint(x: x + width, y: y + rowSpacing / 3))
                    context.addLine(to: CGPoint(x: x + width, y: y + rowSpacing))
                }
            }
            context.strokePath()
        }.resizableImage(withCapInsets: .zero, resizingMode: .tile)
    }
}

/* ###################################################################################################################################### */
// MARK: Base Class Overrides
/* ###################################################################################################################################### */
extension RiValT_RunningTimer_Numerical_ViewController {
    /* ############################################################## */
    /**
     Called, when the view hierarchy has been loaded.
     */
    override func viewDidLoad() {
        super.viewDidLoad()
        self.digitalDisplayViewHours?.radix = 10
        self.digitalDisplayViewMinutes?.radix = 10
        self.digitalDisplayViewSeconds?.radix = 10
        // [ProcessInfo().isMacCatalystApp](https://developer.apple.com/documentation/foundation/nsprocessinfo/3362531-maccatalystapp)
        // is a general-purpose Mac detector, and works better than the precompiler targetEnvironment test.
        // Blur filter looks like crap on Mac.
        self.blurFilterView?.isHidden = ProcessInfo().isMacCatalystApp || isHighContrastMode
        self.hexGridView?.isHidden = isHighContrastMode
    }
    
    /* ############################################################## */
    /**
     Called before the screen is displayed.
     
     - parameter inIsAnimated: True, if animated.
     */
    override func viewWillAppear(_ inIsAnimated: Bool) {
        super.viewWillAppear(inIsAnimated)
        self.updateUI()
    }

    /* ############################################################## */
    /**
     Called when the view will rearrange its view hierarchy.
     */
    override func viewWillLayoutSubviews() {
        super.viewWillLayoutSubviews()
        let duration = myContainer?.countdown?.totalDuration ?? 0
        hoursContainerView?.isHidden = duration < TimerEngine.secondsInHour
        minutesContainerView?.isHidden = duration < TimerEngine.secondsInMinute
    }

    /* ############################################################## */
    /**
     This forces the display to refresh.
     */
    override func updateUI() {
        self.setDigitDisplayTime()
    }
}

/* ###################################################################################################################################### */
// MARK: Instance Methods
/* ###################################################################################################################################### */
extension RiValT_RunningTimer_Numerical_ViewController {
    /* ############################################################## */
    /**
     This calculates the current time, and sets the digital display to that time.
     */
    func setDigitDisplayTime() {
        /* ########################################################## */
        /**
         This determines the proper color for the digit "LEDs."
         */
        func _determineDigitLEDColor() {
            let color: UIColor?
            switch myContainer?.displayedMode {
            case .alarm, .final: color = Self._finalLEDColor
            case .warning: color = Self._warnLEDColor
            default: color = myContainer?.displayIsRunning == true ? Self._startLEDColor : Self._pausedLEDColor
            }
            digitalDisplayViewHours?.onGradientStartColor = color
            digitalDisplayViewMinutes?.onGradientStartColor = color
            digitalDisplayViewSeconds?.onGradientStartColor = color
            
            digitalDisplayViewHours?.onGradientEndColor = nil
            digitalDisplayViewMinutes?.onGradientEndColor = nil
            digitalDisplayViewSeconds?.onGradientEndColor = nil
        }

        /* ########################################################## */
        /**
         This sets the digits, directly.
         - parameter hours: The hour number
         - parameter minutes: The minute number
         - parameter seconds: The second number.
         */
        func _setDigitalTimeAs(hours inHours: Int, minutes inMinutes: Int, seconds inSeconds: Int) {
            self.digitalDisplayViewMinutes?.hasLeadingZeroes = 0 < inHours
            self.digitalDisplayViewSeconds?.hasLeadingZeroes = 0 < inHours || 0 < inMinutes
            
            self.digitalDisplayViewHours?.value = inHours
            self.digitalDisplayViewMinutes?.value = inMinutes
            self.digitalDisplayViewSeconds?.value = inSeconds
        }

        guard var currentTime = myContainer?.displayedRemaining else { return }
        
        let hours = Int(currentTime / (60 * 60))
        currentTime -= (hours * 60 * 60)
        let minutes = Int(currentTime / 60)
        currentTime -= (minutes * 60)
        let seconds = currentTime
        _determineDigitLEDColor()
        _setDigitalTimeAs(hours: 0 < hours ? hours : -2, minutes: (0 < minutes || 0 < hours) ? minutes : -2, seconds: seconds)
    }
}
