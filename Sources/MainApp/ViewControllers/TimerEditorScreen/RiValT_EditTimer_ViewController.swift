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

/* ###################################################################################################################################### */
// MARK: - The Main View Controller for the Timer Edit -
/* ###################################################################################################################################### */
/**
 This view controller allows us to set the timer thresholds for each individual timer.
 
 This has a segmented switch, which allows the user to pick which of the thresholds they want to edit. Until a Start Time has been set, the Warning Time and Final time choices are disabled.
 
 Once a Start Time is selected, the Warning Time and Final Time choices become available. They cannot be set equal to, or higher than, the Start Time. The Final Threshold can also not be higher than the Warning Threshold, unless the Warning Threshold is at 00:00:00 (off).
 
 There is also a "Play" triangle, below the time picker. This is disabled, if the Start Time is at 00:00:00, but becomes enabled, once a Start Time has been specified. Selecting this, brings in the Running Timer Screen for the current timer.
 */
class RiValT_EditTimer_ViewController: RiValT_Base_ViewController {
    /* ################################################################################################################################## */
    // MARK: The Various Set Time States
    /* ################################################################################################################################## */
    /**
     These correspond to the selection in the segmented switch.
     */
    enum TimeType: Int {
        /* ########################################################## */
        /**
         This means that we are setting the start time.
         */
        case setTime

        /* ########################################################## */
        /**
         This means that we are setting the warning time threshold.
         */
        case warnTime

        /* ########################################################## */
        /**
         This means that we are setting the final time threshold.
         */
        case finalTime

        /// The asset catalog color for the selected duration or phase threshold.
        fileprivate var colorName: String {
            switch self {
            case .setTime: return "Start-Color"
            case .warnTime: return "Warn-Color"
            case .finalTime: return "Final-Color"
            }
        }

        /// Shades for the small phase caption on the editor's light and dark backgrounds.
        fileprivate var captionColor: UIColor {
            UIColor { traits in
                guard traits.accessibilityContrast != .high else { return UIColor.label.resolvedColor(with: traits) }
                let dark = traits.userInterfaceStyle == .dark
                switch self {
                case .setTime:
                    return UIColor.label.resolvedColor(with: traits)
                case .warnTime:
                    return dark ? UIColor.systemYellow.resolvedColor(with: traits) : UIColor(red: 0.40, green: 0.29, blue: 0, alpha: 1)
                case .finalTime:
                    return dark ? UIColor(red: 1, green: 0.44, blue: 0.42, alpha: 1) : UIColor(red: 0.63, green: 0, blue: 0, alpha: 1)
                }
            }
        }
    }
    
    /* ################################################################################################################################## */
    // MARK: The Various Columns in the Picker
    /* ################################################################################################################################## */
    /**
     These are the indexes for the picker columns.
     */
    enum PickerRow: Int, CaseIterable {
        /* ########################################################## */
        /**
         Set the hours.
         */
        case hours

        /* ########################################################## */
        /**
         Set the minutes.
         */
        case minutes

        /* ########################################################## */
        /**
         Set the seconds.
         */
        case seconds
    }
    
    /* ############################################################## */
    /**
     The large variant of the digital display font.
     */
    private static let _digitalDisplayFont = UIFont(name: "Let\'s go Digital", size: 50)

    /// The stacked phase controls need this much usable height to leave room for the centered picker.
    private static let _minimumHeightForStackedControls: CGFloat = 320

    private static let _captionInset: CGFloat = 4
    private static let _captionTitleSpacing: CGFloat = 8
    
    /* ############################################################## */
    /**
     The ID for segue to the settings editor.
     */
    private static let _editGroupSegueID = "edit-group"

    /* ############################################################## */
    /**
     The storyboard ID for instantiating the class.
     */
    static let storyboardID = "RiValT_EditTimer_ViewController"
    
    /* ############################################################## */
    /**
     The timer instance associated with this screen.
     
     It is implicit optional, because we're in trouble, if it's nil.
     */
    weak var timer: Timer! = nil { didSet { self.view.setNeedsLayout() } }
    
    /* ############################################################## */
    /**
     This is the page view container that "owns" this screen.
     */
    weak var myContainer: RiValT_TimerEditor_PageViewContainer?

    /// Describes how the edited timer fits into its group.
    @IBOutlet weak var groupSummaryLabel: UILabel?

    /* ############################################################## */
    /**
     Container for the set time wheels.
     */
    @IBOutlet weak var setTimeContainerView: UIStackView?

    /// The stack containing the phase selector, starting phase caption, and title.
    @IBOutlet private weak var phaseSelectionStack: UIStackView?
    /// The selector and title share this row at compact heights.
    private let phaseSelectorRow = UIStackView()
    private let phaseTitleRow = UIView()

    /// The storyboard stack containing Play and the associated controls.
    @IBOutlet weak var playControlsStack: UIStackView?

    /// The starting phase caption beneath the start segment of the selector.
    private let startingPhaseMessageLabel = UILabel()
    private let stackedPhaseCaptionRow = UIView()
    private var inlineCaptionConstraints: [NSLayoutConstraint] = []
    private var stackedCaptionConstraints: [NSLayoutConstraint] = []

    /// The button that offers the shortcut for the currently selected phase.
    private let phaseShortcutButton = UIButton(type: .system)
    /// The explanatory text shown with the phase shortcut.
    private let phaseGuideMessageLabel = UILabel()
    /// The play-area stack containing the shortcut and its accompanying text.
    private lazy var phaseGuide = UIStackView(arrangedSubviews: [self.phaseShortcutButton, self.phaseGuideMessageLabel])
    /// Lets the full phase guide remain accessible when the space around the picker is short.
    private let phaseGuideScrollView = UIScrollView()

    /* ############################################################## */
    /**
     This selects between set time, warn time, and final time.
     */
    @IBOutlet weak var timeTypeSegmentedControl: UISegmentedControl?

    /* ############################################################## */
    /**
     The time set picker view.
     */
    @IBOutlet weak var timeSetPicker: UIPickerView?

    /* ############################################################## */
    /**
     The Hours label, above the picker.
     */
    @IBOutlet weak var hoursLabel: UILabel?

    /* ############################################################## */
    /**
     The Minutes label, above the picker.
     */
    @IBOutlet weak var minutesLabel: UILabel?

    /* ############################################################## */
    /**
     The Seconds label, above the picker.
     */
    @IBOutlet weak var secondsLabel: UILabel?
    
    /* ############################################################## */
    /**
     The toolbar at the bottom.
     */
    @IBOutlet weak var toolbar: UIToolbar?

    /* ############################################################## */
    /**
     The label above the time set, indicating the selected time.
     */
    @IBOutlet weak var statusLabel: UILabel?
    
    /* ############################################################## */
    /**
     The "play" triangle, under the pickers.
     */
    @IBOutlet weak var playButton: UIButton?
}

/* ###################################################################################################################################### */
// MARK: Computed Properties
/* ###################################################################################################################################### */
extension RiValT_EditTimer_ViewController {
    /* ############################################################## */
    /**
     This is the current time that we are setting.
     */
    var currentTimeSetState: TimeType {
        guard let timeType = self.timeTypeSegmentedControl?.selectedSegmentIndex,
              let ret = TimeType(rawValue: timeType)
        else { return .setTime }
        
        return ret
    }

    /// The start picker previews the phase that the timer will enter at its full duration.
    private var pickerColorState: TimeType {
        let timeType = self.currentTimeSetState
        guard timeType == .setTime, let timer, timer.startingTimeInSeconds > 0 else { return timeType }
        if timer.finalRangeUpperBound >= timer.startingTimeInSeconds { return .finalTime }
        if timer.warningRangeUpperBound >= timer.startingTimeInSeconds { return .warnTime }
        return .setTime
    }

    /// Describes the phase the timer will enter when editing its starting duration.
    private func startingPhaseMessage(for phase: TimeType) -> String? {
        guard self.currentTimeSetState == .setTime else { return nil }
        switch phase {
        case .setTime:
            return nil
        case .warnTime:
            return "SLUG-TIMER-STARTS-IN-WARNING".localizedVariant
        case .finalTime:
            return "SLUG-TIMER-STARTS-IN-FINAL".localizedVariant
        }
    }
    
    /* ############################################################## */
    /**
     The time (in seconds) currently represented by the picker.
     */
    var currentPickerTimeInSeconds: Int {
        let hours = self.timeSetPicker?.selectedRow(inComponent: PickerRow.hours.rawValue) ?? 0
        let minutes = self.timeSetPicker?.selectedRow(inComponent: PickerRow.minutes.rawValue) ?? 0
        let seconds = self.timeSetPicker?.selectedRow(inComponent: PickerRow.seconds.rawValue) ?? 0
        
        return (hours * TimerEngine.secondsInHour) + (minutes * TimerEngine.secondsInMinute) + seconds
    }
    
    /* ############################################################## */
    /**
     This is the current time that we are setting.
     */
    var currentTimeInSeconds: Int {
        get {
            switch self.currentTimeSetState {
            case .setTime:
                return timer.startingTimeInSeconds
                
            case .warnTime:
                return timer.warningTimeInSeconds
                
            case .finalTime:
                return timer.finalTimeInSeconds
            }
        }
        set {
            switch self.currentTimeSetState {
            case .setTime:
                timer.startingTimeInSeconds = newValue
                
            case .warnTime:
                timer.warningTimeInSeconds = newValue
                
            case .finalTime:
                timer.finalTimeInSeconds = newValue
            }
        }
    }
    
    /* ############################################################## */
    /**
     The group for the current timer.
     */
    var group: TimerGroup? { self.timer?.group }
}

/* ###################################################################################################################################### */
// MARK: Base Class Overrides
/* ###################################################################################################################################### */
extension RiValT_EditTimer_ViewController {
    /* ############################################################## */
    /**
     Called when the view has loaded.
     */
    override func viewDidLoad() {
        super.viewDidLoad()
        self.configureStartingPhaseMessage()
        self.configurePhaseGuide()
        // Let the picker move before compressing its column headings to fit a larger caption.
        for label in [self.hoursLabel, self.minutesLabel, self.secondsLabel] {
            label?.setContentCompressionResistancePriority(UILayoutPriority(999), for: .vertical)
        }
        self.updateTimeTypeSegmentedControl()
        self.timeTypeSegmentedControl?.registerForTraitChanges([UITraitUserInterfaceStyle.self, UITraitAccessibilityContrast.self, UITraitLayoutDirection.self, UITraitDisplayScale.self]) { [weak self] (_: UISegmentedControl, _) in
            self?.updateTimeTypeSegmentImages()
        }
        self.view?.backgroundColor = .clear
    }
    
    /* ############################################################## */
    /**
     Called when the view is about to appear
     
     - parameter inIsAnimated: True, if the appearance is animated.
     */
    override func viewWillAppear(_ inIsAnimated: Bool) {
        super.viewWillAppear(inIsAnimated)
        self.timeTypeSegmentedControl?.selectedSegmentIndex = 0
        self.updateTimeTypeSegmentedControl()
        self.setTime()
    }
    
    /* ############################################################## */
    /**
     Called when the view has appeared
     
     - parameter inIsAnimated: True, if the appearance is animated.
     */
    override func viewDidAppear(_ inIsAnimated: Bool) {
        super.viewDidAppear(inIsAnimated)
        self.timeSetPicker?.reloadAllComponents()
    }

    /// Adapts the controls around the centered picker to the available height.
    override func viewWillLayoutSubviews() {
        super.viewWillLayoutSubviews()
        guard let phaseSelectionStack, let statusLabel, let playControlsStack,
              let playControlsContainer = playControlsStack.superview, let setTimeContainerView else { return }

        let usableHeight = self.view.bounds.inset(by: self.view.safeAreaInsets).height
        let compact = self.traitCollection.verticalSizeClass == .compact || usableHeight < Self._minimumHeightForStackedControls
        let titleStack = compact ? self.phaseSelectorRow : phaseSelectionStack
        let titleMoved = self.phaseTitleRow.superview !== titleStack
        if titleMoved {
            self.phaseTitleRow.removeFromSuperview()
            titleStack.addArrangedSubview(self.phaseTitleRow)
        }
        self.updatePhaseCaptionLayout()

        let scrollView = self.phaseGuideScrollView
        guard scrollView.superview !== playControlsContainer || titleMoved else { return }

        statusLabel.numberOfLines = compact ? 1 : 0
        statusLabel.adjustsFontSizeToFitWidth = compact
        statusLabel.minimumScaleFactor = 0.7
        setTimeContainerView.spacing = compact ? 4 : 8

        scrollView.removeFromSuperview()
        playControlsContainer.addSubview(scrollView)

        // Keep the guide independent of Play's horizontal alignment.
        if compact {
            NSLayoutConstraint.activate([
                scrollView.centerYAnchor.constraint(equalTo: playControlsStack.centerYAnchor),
                scrollView.leadingAnchor.constraint(equalTo: playControlsContainer.leadingAnchor),
                scrollView.trailingAnchor.constraint(equalTo: playControlsStack.leadingAnchor, constant: -16),
                scrollView.topAnchor.constraint(greaterThanOrEqualTo: playControlsContainer.topAnchor),
                scrollView.bottomAnchor.constraint(lessThanOrEqualTo: playControlsContainer.bottomAnchor)
            ])
        } else {
            NSLayoutConstraint.activate([
                scrollView.topAnchor.constraint(equalTo: playControlsContainer.topAnchor, constant: 8),
                scrollView.leadingAnchor.constraint(equalTo: setTimeContainerView.leadingAnchor),
                scrollView.trailingAnchor.constraint(equalTo: setTimeContainerView.trailingAnchor),
                scrollView.bottomAnchor.constraint(lessThanOrEqualTo: playControlsStack.topAnchor, constant: -8)
            ])
        }
    }

    /* ############################################################## */
    /**
     Called when the view has laid itself out.
     */
    override func viewDidLayoutSubviews() {
        super.viewDidLayoutSubviews()
        self.updatePhaseCaptionLayout()
        self.timeTypeSegmentedControl?.setTitleTextAttributes([NSAttributedString.Key.foregroundColor: self.isDarkMode ? UIColor.black : UIColor.label], for: .selected)
        self.timeSetPicker?.reloadAllComponents()
        self.gradientLayer?.removeFromSuperlayer()
        self.updateGroupSummaryVisibility()
    }
}

/* ###################################################################################################################################### */
// MARK: Instance Methods
/* ###################################################################################################################################### */
extension RiValT_EditTimer_ViewController {
    /// Places the caption beneath the first segment and lets longer translations use the full row.
    private func configureStartingPhaseMessage() {
        guard let phaseSelectionStack, let control = self.timeTypeSegmentedControl, let statusLabel else { return }

        let caption = self.startingPhaseMessageLabel
        caption.font = .preferredFont(forTextStyle: .footnote)
        caption.adjustsFontForContentSizeCategory = true
        caption.numberOfLines = 0
        caption.lineBreakMode = .byWordWrapping
        // Let the picker shift below center when the caption needs more vertical space.
        caption.setContentCompressionResistancePriority(UILayoutPriority(999), for: .vertical)
        caption.isAccessibilityElement = true
        caption.accessibilityIdentifier = "timerPhaseMessage"
        caption.translatesAutoresizingMaskIntoConstraints = false
        caption.isHidden = true

        let stackedCaptionRow = self.stackedPhaseCaptionRow
        stackedCaptionRow.isHidden = true

        control.removeFromSuperview()
        let selectorRow = self.phaseSelectorRow
        selectorRow.alignment = .center
        selectorRow.distribution = .fillEqually
        selectorRow.spacing = phaseSelectionStack.spacing
        selectorRow.addArrangedSubview(control)
        phaseSelectionStack.insertArrangedSubview(selectorRow, at: 0)
        phaseSelectionStack.insertArrangedSubview(stackedCaptionRow, at: 1)

        let titleRow = self.phaseTitleRow
        statusLabel.accessibilityIdentifier = "timerPickerTitle"
        statusLabel.removeFromSuperview()
        titleRow.addSubview(statusLabel)
        phaseSelectionStack.addArrangedSubview(titleRow)
        phaseSelectionStack.addSubview(caption)

        let firstSegment = UILayoutGuide()
        phaseSelectionStack.addLayoutGuide(firstSegment)
        let center = caption.centerXAnchor.constraint(equalTo: firstSegment.centerXAnchor)
        // Give the caption its full text width before centering it within the first segment.
        center.priority = UILayoutPriority(749)
        self.stackedCaptionConstraints = [
            caption.topAnchor.constraint(equalTo: stackedCaptionRow.topAnchor),
            caption.bottomAnchor.constraint(equalTo: stackedCaptionRow.bottomAnchor)
        ]
        self.inlineCaptionConstraints = [
            caption.centerYAnchor.constraint(equalTo: statusLabel.centerYAnchor),
            caption.trailingAnchor.constraint(lessThanOrEqualTo: statusLabel.leadingAnchor, constant: -Self._captionTitleSpacing)
        ]
        NSLayoutConstraint.activate([
            statusLabel.centerXAnchor.constraint(equalTo: titleRow.centerXAnchor),
            statusLabel.leadingAnchor.constraint(greaterThanOrEqualTo: titleRow.leadingAnchor),
            statusLabel.trailingAnchor.constraint(lessThanOrEqualTo: titleRow.trailingAnchor),
            statusLabel.topAnchor.constraint(equalTo: titleRow.topAnchor),
            statusLabel.bottomAnchor.constraint(equalTo: titleRow.bottomAnchor),
            firstSegment.leadingAnchor.constraint(equalTo: phaseSelectionStack.leadingAnchor),
            firstSegment.widthAnchor.constraint(equalTo: control.widthAnchor, multiplier: 1 / CGFloat(control.numberOfSegments)),
            firstSegment.topAnchor.constraint(equalTo: phaseSelectionStack.topAnchor),
            firstSegment.bottomAnchor.constraint(equalTo: phaseSelectionStack.bottomAnchor),
            caption.leadingAnchor.constraint(greaterThanOrEqualTo: phaseSelectionStack.leadingAnchor, constant: Self._captionInset),
            caption.trailingAnchor.constraint(lessThanOrEqualTo: phaseSelectionStack.trailingAnchor, constant: -Self._captionInset),
            center
        ] + self.stackedCaptionConstraints)
    }

    /// Shares the centered title's row when the caption fits beside it without growing that row.
    private func updatePhaseCaptionLayout() {
        guard let phaseSelectionStack, let statusLabel else { return }

        let caption = self.startingPhaseMessageLabel
        let hasCaption = caption.text != nil
        var fitsBesideTitle = false
        if hasCaption, self.phaseTitleRow.superview === phaseSelectionStack {
            let unbounded = CGSize(width: CGFloat.greatestFiniteMagnitude, height: CGFloat.greatestFiniteMagnitude)
            let titleSize = statusLabel.sizeThatFits(unbounded)
            let captionSize = caption.sizeThatFits(unbounded)
            let leadingRoom = (phaseSelectionStack.bounds.width - ceil(titleSize.width)) / 2
            fitsBesideTitle = ceil(captionSize.width) + Self._captionInset + Self._captionTitleSpacing <= leadingRoom
                && captionSize.height <= titleSize.height
        }

        let captionConstraints = fitsBesideTitle ? self.inlineCaptionConstraints : self.stackedCaptionConstraints
        if captionConstraints.first?.isActive == false {
            NSLayoutConstraint.deactivate(fitsBesideTitle ? self.stackedCaptionConstraints : self.inlineCaptionConstraints)
            NSLayoutConstraint.activate(captionConstraints)
        }
        let hideStackedRow = !hasCaption || fitsBesideTitle
        if self.stackedPhaseCaptionRow.isHidden != hideStackedRow {
            self.stackedPhaseCaptionRow.isHidden = hideStackedRow
            phaseSelectionStack.setCustomSpacing(hideStackedRow ? UIStackView.spacingUseDefault : Self._captionInset, after: self.phaseSelectorRow)
        }
    }

    /// Configures the phase shortcut action and the appearance and accessibility of its text.
    private func configurePhaseGuide() {
        var configuration = UIButton.Configuration.plain()
        configuration.titleLineBreakMode = .byWordWrapping
        configuration.titleAlignment = .center
        configuration.titleTextAttributesTransformer = UIConfigurationTextAttributesTransformer { attributes in
            var attributes = attributes
            let pointSize = attributes.font?.pointSize ?? UIFont.preferredFont(forTextStyle: .body).pointSize
            attributes.font = .boldSystemFont(ofSize: pointSize)
            return attributes
        }
        configuration.contentInsets = NSDirectionalEdgeInsets(top: 4, leading: 8, bottom: 4, trailing: 8)
        self.phaseShortcutButton.configuration = configuration
        self.phaseShortcutButton.accessibilityIdentifier = "timerPhaseShortcut"
        self.phaseShortcutButton.addTarget(self, action: #selector(self.applyPhaseShortcut), for: .touchUpInside)
        let touchHeight = self.phaseShortcutButton.heightAnchor.constraint(greaterThanOrEqualToConstant: 44)
        touchHeight.priority = .defaultHigh
        touchHeight.isActive = true

        self.phaseGuideMessageLabel.font = .preferredFont(forTextStyle: .footnote)
        self.phaseGuideMessageLabel.adjustsFontForContentSizeCategory = true
        self.phaseGuideMessageLabel.textAlignment = .center
        self.phaseGuideMessageLabel.textColor = .label
        self.phaseGuideMessageLabel.numberOfLines = 0

        self.phaseGuide.axis = .vertical
        self.phaseGuide.spacing = 2
        self.phaseGuide.translatesAutoresizingMaskIntoConstraints = false
        let scrollView = self.phaseGuideScrollView
        scrollView.translatesAutoresizingMaskIntoConstraints = false
        scrollView.contentInsetAdjustmentBehavior = .never
        scrollView.addSubview(self.phaseGuide)

        // Fit the guide when it has room and allow scrolling when it needs more height.
        let fitHeight = scrollView.frameLayoutGuide.heightAnchor.constraint(equalTo: self.phaseGuide.heightAnchor)
        fitHeight.priority = UILayoutPriority(748)
        NSLayoutConstraint.activate([
            self.phaseGuide.topAnchor.constraint(equalTo: scrollView.contentLayoutGuide.topAnchor),
            self.phaseGuide.bottomAnchor.constraint(equalTo: scrollView.contentLayoutGuide.bottomAnchor),
            self.phaseGuide.leadingAnchor.constraint(equalTo: scrollView.contentLayoutGuide.leadingAnchor),
            self.phaseGuide.trailingAnchor.constraint(equalTo: scrollView.contentLayoutGuide.trailingAnchor),
            self.phaseGuide.widthAnchor.constraint(equalTo: scrollView.frameLayoutGuide.widthAnchor),
            fitHeight
        ])
    }

    /// Updates the action and accompanying explanation for the selected time field.
    private func updatePhaseGuide(for phase: TimeType) {
        let shortcut: String?
        let message: String?
        let enabled: Bool
        let timeType = self.currentTimeSetState
        let start = self.timer?.startingTimeInSeconds ?? 0
        let warning = self.timer?.warningTimeInSeconds ?? 0
        let final = self.timer?.finalTimeInSeconds ?? 0

        switch timeType {
        case .setTime:
            enabled = 0 < warning || 0 < final
            shortcut = enabled ? "SLUG-CLEAR-WARNING-AND-FINAL-TIMES".localizedVariant : nil
            switch phase {
            case .warnTime where (self.timer?.finalRangeUpperBound ?? 0) == 0:
                message = "SLUG-TIMER-ENTIRELY-IN-WARNING".localizedVariant
            case .finalTime:
                message = "SLUG-TIMER-ENTIRELY-IN-FINAL".localizedVariant
            default:
                message = nil
            }
        case .warnTime:
            shortcut = 1 < start ? "SLUG-START-IN-WARNING".localizedVariant : nil
            message = nil
            enabled = warning != start - 1
        case .finalTime:
            shortcut = 1 < start ? "SLUG-START-IN-FINAL".localizedVariant : nil
            message = shortcut != nil && 0 < warning ? "SLUG-START-IN-FINAL-TURNS-OFF-WARNING".localizedVariant : nil
            enabled = 0 < warning || final != start - 1
        }

        if self.phaseShortcutButton.configuration?.title != shortcut || self.phaseGuideMessageLabel.text != message {
            self.phaseGuideScrollView.setContentOffset(.zero, animated: false)
        }
        self.phaseShortcutButton.configuration?.title = shortcut
        self.phaseShortcutButton.isHidden = shortcut == nil
        self.phaseShortcutButton.isEnabled = enabled
        self.phaseShortcutButton.accessibilityHint = timeType == .finalTime ? message : nil
        self.phaseGuideMessageLabel.text = message
        self.phaseGuideMessageLabel.isAccessibilityElement = timeType == .setTime
        self.phaseGuideMessageLabel.isHidden = message == nil
        self.phaseGuideScrollView.isHidden = shortcut == nil && message == nil
    }

    /// Shows this preset's position and Combine Timers status for groups with multiple timers.
    private func updateGroupSummary() {
        guard let label = self.groupSummaryLabel else { return }
        guard let timer, let group, group.count > 1, let index = timer.indexPath?.item else {
            label.text = nil
            label.isHidden = true
            return
        }

        let summary: String
        if RiValT_Settings().combineTimers {
            let total = TimerCountdown(timer, combineTimers: true).totalDuration
            let duration = Duration.seconds(total).formatted(.units(allowed: [.hours, .minutes, .seconds], width: .abbreviated))
            summary = String.localizedStringWithFormat("SLUG-GROUP-SUMMARY-COMBINED".localizedVariant, index + 1, group.count, duration)
        } else {
            summary = String.localizedStringWithFormat("SLUG-GROUP-SUMMARY-SEPARATE".localizedVariant, index + 1, group.count)
        }
        if label.text != summary {
            label.text = summary
            self.view.setNeedsLayout()
        }
    }

    /// Hides the summary if Auto Layout compressed it to make room for the centered controls and Play.
    private func updateGroupSummaryVisibility() {
        guard let label = self.groupSummaryLabel, let text = label.text, !text.isEmpty, label.bounds.width > 0 else {
            self.groupSummaryLabel?.isHidden = true
            return
        }

        label.superview?.layoutIfNeeded()
        let fittingSize = label.sizeThatFits(CGSize(width: label.bounds.width, height: .greatestFiniteMagnitude))
        let pixel = 1 / max(self.traitCollection.displayScale, 1)
        label.isHidden = label.bounds.height + pixel < fittingSize.height
    }

    private struct PhaseSegment {
        let type: TimeType
        let seconds: Int
        let symbolName: String
        let label: String
        let hint: String
    }

    /// Shows the configured durations beside the filled symbols of the other phases.
    private func updateTimeTypeSegmentImages() {
        guard let control = self.timeTypeSegmentedControl else { return }
        let start = self.timer?.startingTimeInSeconds ?? 0
        let warning = self.timer?.warningTimeInSeconds ?? 0
        let final = self.timer?.finalTimeInSeconds ?? 0
        let phases = [
            PhaseSegment(type: .setTime, seconds: start, symbolName: 0 < start ? "gauge.with.needle.fill" : "timer",
                         label: "SLUG-ACC-START-SEGMENT-LABEL".localizedVariant, hint: "SLUG-ACC-START-SEGMENT-HINT".localizedVariant),
            PhaseSegment(type: .warnTime, seconds: warning, symbolName: 0 < warning ? "clock.badge.exclamationmark.fill" : "clock.badge.exclamationmark",
                         label: "SLUG-ACC-WARN-SEGMENT-LABEL".localizedVariant, hint: "SLUG-ACC-WARN-SEGMENT-HINT".localizedVariant),
            PhaseSegment(type: .finalTime, seconds: final, symbolName: 0 < final ? "exclamationmark.circle.fill" : "exclamationmark.circle",
                         label: "SLUG-ACC-FINAL-SEGMENT-LABEL".localizedVariant, hint: "SLUG-ACC-FINAL-SEGMENT-HINT".localizedVariant)
        ]
        let traits = control.traitCollection
        let isRightToLeft = control.effectiveUserInterfaceLayoutDirection == .rightToLeft
        for phase in phases {
            guard let color = UIColor(named: phase.type.colorName, in: nil, compatibleWith: traits),
                  let symbol = UIImage(systemName: phase.symbolName) else { continue }

            let index = phase.type.rawValue
            let image: UIImage
            if 0 < phase.seconds, index != control.selectedSegmentIndex {
                let duration = TimerEngine.timerDisplay(for: phase.seconds)
                let coloredSymbol = symbol.withTintColor(color.resolvedColor(with: traits), renderingMode: .alwaysOriginal)
                image = self.timeTypeSegmentImage(symbol: coloredSymbol, duration: duration, traits: traits, isRightToLeft: isRightToLeft)
            } else {
                image = symbol.withTintColor(color)
            }
            image.isAccessibilityElement = true
            image.accessibilityLabel = phase.label
            image.accessibilityHint = phase.hint
            image.accessibilityValue = Duration.seconds(max(0, phase.seconds)).formatted(.units(allowed: [.hours, .minutes, .seconds], width: .wide))
            control.setImage(image, forSegmentAt: index)
        }
        control.applySegmentAccessibility()
    }

    /// UIKit segments take a single image, so draw the symbol and duration side by side.
    private func timeTypeSegmentImage(symbol: UIImage, duration: String, traits: UITraitCollection, isRightToLeft: Bool) -> UIImage {
        let text = NSAttributedString(string: duration, attributes: [
            .font: UIFont.monospacedDigitSystemFont(ofSize: 13, weight: .semibold),
            .foregroundColor: UIColor.label.resolvedColor(with: traits)
        ])
        let textSize = text.size()
        let textWidth = ceil(textSize.width)
        let symbolSize = symbol.size
        let spacing: CGFloat = 4
        let size = CGSize(width: ceil(symbolSize.width + spacing + textWidth), height: ceil(max(symbolSize.height, textSize.height)))
        let symbolOrigin = CGPoint(x: isRightToLeft ? textWidth + spacing : 0, y: (size.height - symbolSize.height) / 2)
        let textOrigin = CGPoint(x: isRightToLeft ? 0 : symbolSize.width + spacing, y: (size.height - textSize.height) / 2)
        let format = UIGraphicsImageRendererFormat.default()
        if 0 < traits.displayScale {
            format.scale = traits.displayScale
        }
        return UIGraphicsImageRenderer(size: size, format: format).image { _ in
            symbol.draw(at: symbolOrigin)
            text.draw(at: textOrigin)
        }.withRenderingMode(.alwaysOriginal)
    }
    
    /* ############################################################## */
    /**
     This enables or disables the play button.
     */
    func setUpPlayButton() {
        if 0 < (self.timer?.startingTimeInSeconds ?? 0) {
            self.playButton?.isEnabled = true
            self.playButton?.tintColor = self.view?.tintColor
        } else {
            self.playButton?.isEnabled = false
            self.playButton?.tintColor = UIColor.systemGray.withAlphaComponent(0.5)
        }
    }
    
    /* ############################################################## */
    /**
     This customizes the time set type segmented control.
     */
    func updateTimeTypeSegmentedControl() {
        let pickerColorState = self.pickerColorState
        guard let color = UIColor(named: pickerColorState.colorName) else { return }

        self.timeTypeSegmentedControl?.setEnabled(true, forSegmentAt: TimeType.setTime.rawValue)
        let start = self.timer?.startingTimeInSeconds ?? 0
        let warning = self.timer?.warningTimeInSeconds ?? 0
        self.timeTypeSegmentedControl?.setEnabled(1 < start, forSegmentAt: TimeType.warnTime.rawValue)
        self.timeTypeSegmentedControl?.setEnabled(1 < start, forSegmentAt: TimeType.finalTime.rawValue)
        // A one-second warning leaves room only for the shortcut, which turns Warning off first.
        self.timeSetPicker?.isUserInteractionEnabled = self.currentTimeSetState != .finalTime || warning != 1
        self.timeTypeSegmentedControl?.setTitleTextAttributes([.foregroundColor: UIColor.white], for: .selected)
        switch self.currentTimeSetState {
        case .setTime:
            self.statusLabel?.text = "SLUG-START-TIME".localizedVariant
        case .warnTime:
            self.statusLabel?.text = "SLUG-WARN-TIME".localizedVariant
        case .finalTime:
            self.statusLabel?.text = "SLUG-FINAL-TIME".localizedVariant
        }
        self.statusLabel?.textColor = color
        self.timeTypeSegmentedControl?.selectedSegmentTintColor = color
        self.hoursLabel?.textColor = color
        self.minutesLabel?.textColor = color
        self.secondsLabel?.textColor = color
        let startingPhaseMessage = self.startingPhaseMessage(for: pickerColorState)
        self.startingPhaseMessageLabel.text = startingPhaseMessage
        self.startingPhaseMessageLabel.textColor = pickerColorState.captionColor
        self.startingPhaseMessageLabel.isHidden = startingPhaseMessage == nil
        self.view.setNeedsLayout()
        self.updatePhaseGuide(for: pickerColorState)
        self.updateTimeTypeSegmentImages()
    }
    
    /* ############################################################## */
    /**
     Sets the picker to reflect the current time.
     
     - parameter inIsAnimated: True, if the set is animated.
     */
    func setTime(_ inIsAnimated: Bool = false) {
        self.updateGroupSummary()
        let hours = Int(self.currentTimeInSeconds / TimerEngine.secondsInHour)
        let minutes = Int((self.currentTimeInSeconds - (hours * TimerEngine.secondsInHour)) / TimerEngine.secondsInMinute)
        let seconds = Int(self.currentTimeInSeconds - ((hours * TimerEngine.secondsInHour) + (minutes * TimerEngine.secondsInMinute)))

        self.timeSetPicker?.selectRow(hours, inComponent: PickerRow.hours.rawValue, animated: inIsAnimated)
        self.timeSetPicker?.selectRow(minutes, inComponent: PickerRow.minutes.rawValue, animated: inIsAnimated)
        self.timeSetPicker?.selectRow(seconds, inComponent: PickerRow.seconds.rawValue, animated: inIsAnimated)
        self.setUpPlayButton()
        self.timeSetPicker?.reloadAllComponents()
    }

    /// Updates the selected time and clamps the warning and final thresholds to valid values.
    private func updateTime(_ seconds: Int, animated: Bool) {
        self.currentTimeInSeconds = seconds
        timer.warningTimeInSeconds = max(0, min(timer.startingTimeInSeconds - 1, timer.warningTimeInSeconds))
        let finalLimit = 0 < timer.warningTimeInSeconds ? timer.warningTimeInSeconds : timer.startingTimeInSeconds
        timer.finalTimeInSeconds = max(0, min(finalLimit - 1, timer.finalTimeInSeconds))
        self.finishTimeUpdate(animated: animated)
    }

    /// Refreshes the editor controls and persists the new time values.
    private func finishTimeUpdate(animated: Bool = false) {
        self.setTime(animated)
        self.impactHaptic()
        self.updateSettings()
        self.updateTimeTypeSegmentedControl()
    }
}

/* ###################################################################################################################################### */
// MARK: Callbacks
/* ###################################################################################################################################### */
extension RiValT_EditTimer_ViewController {
    /* ############################################################## */
    /**
     Called when the time type segmented control is changed.
     
     - parameter inSegmentedControl: The control that was changed
     */
    @IBAction func timeTypeSegmentedControlChanged(_ inSegmentedControl: UISegmentedControl) {
        self.setTime(true)
        self.selectionHaptic()
        self.updateTimeTypeSegmentedControl()
        self.updateSettings()
    }

    /// Clears the thresholds or moves the chosen threshold just below the timer's starting duration.
    @objc private func applyPhaseShortcut() {
        guard let timer else { return }
        let start = timer.startingTimeInSeconds
        switch self.currentTimeSetState {
        case .setTime:
            timer.warningTimeInSeconds = 0
            timer.finalTimeInSeconds = 0
            self.finishTimeUpdate()
        case .warnTime where 1 < start:
            self.updateTime(start - 1, animated: false)
        case .finalTime where 1 < start:
            timer.warningTimeInSeconds = 0
            self.updateTime(start - 1, animated: false)
        default:
            break
        }
    }

    /* ############################################################## */
    /**
     Called when the "play" button is hit.
     
      - parameter: The button (ignored).
     */
    @IBAction func playButtonHit(_: Any) {
        self.impactHaptic()
        self.myContainer?.performSegue(withIdentifier: RiValT_RunningTimer_ContainerViewController.segueID, sender: self.timer)
    }
}

/* ###################################################################################################################################### */
// MARK: UIPickerViewDataSource Conformance
/* ###################################################################################################################################### */
extension RiValT_EditTimer_ViewController: UIPickerViewDataSource {
    /* ############################################################## */
    /**
     This always returns the number of columns.
     
     - parameter: The picker view (ignored).
     */
    func numberOfComponents(in: UIPickerView) -> Int { PickerRow.allCases.count }
    
    /* ############################################################## */
    /**
     Returns the number of rows for the designated column.
     */
    func pickerView(_ inPickerView: UIPickerView, numberOfRowsInComponent inComponent: Int) -> Int {
        guard let selectedColumn = PickerRow(rawValue: inComponent) else { return 0 }
        
        switch selectedColumn {
        case .hours:
            return TimerEngine.maxHours
        case .minutes:
            return TimerEngine.maxMinutes
        case .seconds:
            return TimerEngine.maxSeconds
        }
    }
}

/* ###################################################################################################################################### */
// MARK: UIPickerViewDelegate Conformance
/* ###################################################################################################################################### */
extension RiValT_EditTimer_ViewController: UIPickerViewDelegate {
    /* ############################################################## */
    /**
     Returns the displayed row for the selected column and row.
     
     - parameter inPickerView: The picker view
     - parameter inRow: The specified row.
     - parameter inComponent: The selected column.
     - parameter inReusing: If the view is being reused, it is set here (ignored).
     */
    func pickerView(_ inPickerView: UIPickerView, viewForRow inRow: Int, forComponent inComponent: Int, reusing inReusing: UIView?) -> UIView {
        guard let selectedColumn = PickerRow(rawValue: inComponent) else { return UILabel() }
        
        let selectedRow = inPickerView.selectedRow(inComponent: selectedColumn.rawValue)
        let hours = Int(self.currentTimeInSeconds / TimerEngine.secondsInHour)
        let minutes = Int((self.currentTimeInSeconds - (hours * TimerEngine.secondsInHour)) / TimerEngine.secondsInMinute)

        let ret = UILabel()
        ret.font = Self._digitalDisplayFont
        ret.textAlignment = .center

        var stringFormat = "%d"
        var backgroundColor: UIColor? = .clear
        
        switch selectedColumn {
        case .hours:
            break
            
        case .minutes:
            if 0 < hours,
                      inRow == selectedRow {
                stringFormat = "%02d"
            }

        case .seconds:
            if 0 < hours || 0 < minutes,
                inRow == selectedRow {
                stringFormat = "%02d"
            }
        }
        
        if inRow == selectedRow {
            ret.textAlignment = .center
            ret.cornerRadius = 12
            let colorState = self.pickerColorState
            ret.textColor = colorState == .finalTime && !self.isDarkMode ? .white : .black
            backgroundColor = UIColor(named: colorState.colorName) ?? (colorState == .finalTime ? .black : .white)
        }
        
        ret.backgroundColor = backgroundColor
        if !stringFormat.isEmpty {
            ret.text = String(format: stringFormat, inRow)
        } else {
            ret.text = ""
        }
        
        return ret
    }
    
    /* ############################################################## */
    /**
     The height of each row.
     
     - parameter inPickerView: The picker view (ignored)
     - parameter inComponent: The selected column (ignored)
     
     - returns: 70 (always)
     */
    func pickerView(_ inPickerView: UIPickerView, rowHeightForComponent inComponent: Int) -> CGFloat { 40 }
    
    /* ############################################################## */
    /**
     Called when a column of the picker view has been changed.
     
     - parameter inPickerView: The picker view
     - parameter inRow: The specified row.
     - parameter inComponent: The selected column.
     */
    func pickerView(_ inPickerView: UIPickerView, didSelectRow inRow: Int, inComponent: Int) {
        inPickerView.reloadComponent(inComponent)
        self.updateTime(self.currentPickerTimeInSeconds, animated: true)
        inPickerView.reloadAllComponents()
    }
}

/* ###################################################################################################################################### */
// MARK: UIPickerViewAccessibilityDelegate Conformance
/* ###################################################################################################################################### */
extension RiValT_EditTimer_ViewController: UIPickerViewAccessibilityDelegate {
    /* ################################################################## */
    /**
     This returns the accessibility hint for the picker component.
     
     - parameter inPickerView: The picker instance
     - parameter inComponentIndex: The 0-based component index for the label.
     - returns: An accessibility string for the component.
    */
    func pickerView(_ inPickerView: UIPickerView, accessibilityLabelForComponent inComponentIndex: Int) -> String? {
        "SLUG-ACC-TIME-PICKER-COMPONENT-\(inComponentIndex)-LABEL".localizedVariant
    }
    
    /* ################################################################## */
    /**
     This returns the accessibility hint for the picker component.
     
     - parameter inPickerView: The picker instance
     - parameter inComponentIndex: The 0-based component index for the Hint (ignored).
     - returns: An accessibility string for the component.
    */
    func pickerView(_ inPickerView: UIPickerView, accessibilityHintForComponent inComponentIndex: Int) -> String? {
        "SLUG-ACC-TIME-PICKER-COMPONENT-\(inComponentIndex)-HINT".localizedVariant
    }
}
