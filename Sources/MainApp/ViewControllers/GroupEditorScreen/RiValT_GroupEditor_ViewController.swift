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
// MARK: - The Main View Controller for the Matrix of Timers -
/* ###################################################################################################################################### */
/**
 This is the view controller for the "multi-timer" screen, where we can arrange timers in groups and add new ones.

 It allows the user to drag and drop timers, so they can visually rearrange the matrix.
 
 ## BASIC STRUCTURE
 
 This controller displays a [UICollectionView](https://developer.apple.com/documentation/uikit/uicollectionview) instance, filled with vertical rows, representing "timer groups." Each row is a group.
 
 Each group can have up to 4 horizontally-arranged timers. Timers in a group, execute sequentially, from left, to right.
 
 When a timer transitions from a left timer, to the one to its right (the left timer ends, and starts the right timer automatically), a "transition sound" may be played.
 
 When the rightmost timer ends, the "alarm sound" is played.
 
 The user can drag timers around, by long-pressing on a timer. The timer can move within a group, or from one group to another.
 Dragging the space around the timers lifts a whole group. Drop it in the list to reorder it,
 or in Files or Finder to save a copy.

 Swipe right on a row to reveal Duplicate Group. A full swipe makes the copy immediately.
 The copy appears below the original with its first timer selected.
 
 Groups can have options specified, that apply to all timers in a group. When a timer is moved from one group to another, it adapts to the group setings for the new group.
 
 ### Timer Selection and Group Selection
 
 One timer must always be selected. This is indicated by a black background, and a colored digital font for the timer value[s].
 
 If a timer is selected, then its group is also selected. Group selection is indicated by a horizontal "gradient" highlight, across the row.
 
 If there is more than one row, or more than one timer in a group, then a number will appear, at the right end of the row selection highlight.
 
 Tapping a timer selects that timer and its group.
 Tapping an unselected row's background selects the group's first timer.
 In the selected row, only the background to the right of the last timer selects the first timer.
 
 ## GROUP FILES

 The arrows beside Settings open a popover to export the selected group or import a group from a file.
 Imports can replace the selected group or add a new group at the end.

 ## GLOBAL SETTINGS
 
 In the left of the Navigation Bar, is a "gear" icon. This displays a popover, with checkboxes that affect options for the entire app (not just single groups).
 
 ### Start Timer Immediately Checkbox
 
 If this checkbox is checked, then hitting the "Play" triangle will immediately start the timer. If it is unchecked, then the timer will start in a "paused" state, and will require an additional step, to start counting down.
 
 ### "One-Tap" Timer Editing Checkbox
 
 If this checkbox is checked, then simply tapping on a timer, will bring in the Timer Editor Screen for that timer.
 
 If it is unchecked, then tapping on a timer will simply select the timer, and an "Edit" item will appear in the Toolbar, at the bottom of the screen.
 
 That "Edit" item will need to be tapped, to bring in the Timer Editor Screen for whichever timer is selected.
 
 ### Show Toolbar In Timer Checkbox (Not displayed for Mac -Mac always shows the toolbar, and it can't be hidden)
 
 In iPhone and iPad, you can have a toolbar optionally displayed across the bottom of the Running Timer Screen. This toolbar is always shown, for Mac Catalyst.
 
 If the toolbar is shown, then the user must tap on items in the toolbar, to control the timer.
 
 If the toolbar is not shown, then swipe and tap gestures are used to control the running timer (discussed in the Running Timer Screen).
 
 ### Auto-Hide Toolbar Checkbox (Only displayed when "Show Toolbar In Timer" is shown and selected)
 
 If this is selected, then the toolbar will fade out, after a few seconds of user inactivity (the timer keeps going, though). Tapping on the screen, brings the toolbar back.
 
 ### About This App Button
 
 Tapping on this button will dismiss the popover, and bring in the "About This App" Screen. The app name in the navigation bar also opens this screen.
 
 ## GROUP SETTINGS
 
 In the top, right of the Navigation Bar, are two items: A little "screen" icon, representing the current display mode for the group, and a "clock" icon, representing the final alarm state for the group.
 
 These apply to the currently selected group, and may change, to reflect the current group's setting.
 
 ### Display Type
 
 Tapping on the Display icon, brings up a popover, allowing the user to select the type of Running Timer Display to be used for the group. It is a simple popover, with a segmented switch, and a preview area, under it, showing the display type.
 
 ### Sounds
 
 Tapping on the sound icon, will bring up a ppopver, allowing the user to choose a final alarm sound, and, optionally, a transition sound (only shown, when there is more than one timer in the group).
 
 This popover is a bit more complex than the Display Popover, as it has a segmented switch, allowing the user to choose the type of alarm to use, at the end of the countdown, an optional picker, for selecting a sound, and, optionally, a second picker, allowing the user to select a transition sound.
 
 ## TOOLBAR
 
 There's a toolbar, displayed at the bottom of the screen, that affects the selected timer.
 
 ### Delete Button (Trash Can Icon)
 
 Selecting this, will bring up a confirmation alert, asking if you really want to delete the timer. If you confirm, the timer is deleted, and the next one is selected.

 When there is more than one group, pressing and holding the trash can asks for confirmation to delete the entire selected group.
 Swipe left anywhere on a group to reveal its trash can. A full swipe goes straight to the same confirmation for that row.
 
 ### Play Button (Triangle)
 
 Selecting this, starts the selected timer (goes directly to the Running Timer Screen).
 
 ### Edit Button (Optional)
 
 This is only displayed, if "One-Tap Edit" is off. Selecting it, opens the Timer Editor Screen for the selected timer.
 */
class RiValT_GroupEditor_ViewController: RiValT_Base_ViewController {
    /* ############################################################## */
    /**
     The width of the "gutters" around each cell.
     */
    private static let _itemGuttersInDisplayUnits = CGFloat(4)

    /// Distance from an existing row boundary at which to preview a new row.
    private static let _insertionSnapDistance = CGFloat(12)
    
    /* ############################################################## */
    /**
     The ID of the segue to edit a timer.
     */
    private static let _timerEditSegueID = "edit-timer"
    
    /* ############################################################## */
    /**
     The storyboard ID for instantiating the class.
     */
    private static let _aboutScreenSegueID = "show-about"

    /* ############################################################## */
    /**
     Used to track scrolling, and to prevent horizontal scroll.
     */
    private var _initialContentOffset: CGPoint = .zero

    /** A proposed new group, expressed in the unchanged model's section coordinates. */
    private(set) var insertionPreviewSection: Int?
    /// The temporary view that marks where dropping a timer will create a group.
    private var _insertionPreviewView: UIView?
    /// The insertion preview's frame in collection view coordinates.
    private var _insertionPreviewFrame = CGRect.zero
    /// Lets a timer cross a row boundary before opening space for a new group.
    private var _insertionPreviewTask: Task<Void, Never>?

    /** The displayed number includes the uncommitted insertion, if any. */
    func displayedGroupNumber(for inSection: Int) -> Int {
        inSection + 1 + ((self.insertionPreviewSection.map { inSection >= $0 }) == true ? 1 : 0)
    }

    /** Opens or closes a row without adding anything to the timer model or snapshot. */
    private func setInsertionPreview(_ inSection: Int?) {
        guard self.insertionPreviewSection != inSection,
              let collectionView = self.collectionView else { return }
        self.insertionPreviewSection = inSection
        self._insertionPreviewView?.removeFromSuperview()
        self._insertionPreviewView = nil
        self._insertionPreviewFrame = .zero
        self.createLayout()
        collectionView.layoutIfNeeded()
        guard let section = inSection,
              let attributes = collectionView.layoutAttributesForItem(at: IndexPath(item: 0, section: section)) else { return }
        let height = RiValT_BaseCollectionCell.itemSize.heightDimension.dimension + 1
        let frame = CGRect(x: 0, y: attributes.frame.minY - height - Self._itemGuttersInDisplayUnits - 1,
                           width: collectionView.bounds.width, height: height)
        self._insertionPreviewFrame = frame
        let preview = UIView(frame: frame.insetBy(dx: 4, dy: 2))
        preview.backgroundColor = self.view.tintColor.withAlphaComponent(0.18)
        preview.layer.cornerRadius = SectionBackgroundView.rowCornerRadius
        preview.layer.borderWidth = 2
        preview.layer.borderColor = self.view.tintColor.cgColor
        preview.isUserInteractionEnabled = false
        let number = UILabel(frame: CGRect(x: preview.bounds.width - 40, y: 0, width: 40, height: preview.bounds.height))
        number.font = .systemFont(ofSize: 30)
        number.text = " \(section + 1) "
        number.textColor = .label
        preview.addSubview(number)
        collectionView.addSubview(preview)
        self._insertionPreviewView = preview
    }

    /** Records the accepted destination and gives one selection tick per snap. */
    private func updateDropPosition(_ inPosition: DropPosition?) {
        guard self._dropPosition != inPosition else { return }
        self._dropPosition = inPosition
        self._insertionPreviewTask?.cancel()
        self._insertionPreviewTask = nil
        if case .newGroup(let section) = inPosition {
            self._insertionPreviewTask = Task { [weak self] in
                try? await Task.sleep(for: .milliseconds(180))
                guard let self, !Task.isCancelled else { return }
                self._insertionPreviewTask = nil
                self.setInsertionPreview(section)
                self.giveDropFeedback(at: .newGroup(section))
            }
            return
        }
        if let collectionView = self.collectionView {
            collectionView.collectionViewLayout.invalidateLayout()
            UIView.animate(withDuration: 0.18, delay: 0, options: [.beginFromCurrentState, .allowUserInteraction]) {
                collectionView.layoutIfNeeded()
            }
        }
        if let inPosition { self.giveDropFeedback(at: inPosition) }
    }

    /// Gives feedback only when the preview snaps to a different position.
    private func giveDropFeedback(at inPosition: DropPosition) {
        guard self._lastDropPosition != inPosition else { return }
        self._lastDropPosition = inPosition
        self.selectionHaptic()
    }

    /** Tests row boundaries in the layout without the insertion gap. */
    private func insertionSection(at inLocation: CGPoint, source inSource: IndexPath) -> Int? {
        if let section = self.insertionPreviewSection,
           self._insertionPreviewFrame.insetBy(dx: 0, dy: -Self._insertionSnapDistance).contains(inLocation) {
            return section
        }
        self.setInsertionPreview(nil)
        guard self.timerModel.count > 1 else { return nil }
        for section in 1..<self.timerModel.count {
            guard let attributes = self.collectionView?.layoutAttributesForItem(at: IndexPath(item: 0, section: section)) else { continue }
            let boundary = attributes.frame.minY - Self._itemGuttersInDisplayUnits - 1
            // A single-timer row moved to either adjacent boundary would leave the order unchanged.
            if self.timerModel[inSource.section].count == 1,
               section == inSource.section || section == inSource.section + 1 { continue }
            if abs(inLocation.y - boundary) < Self._insertionSnapDistance { return section }
        }
        return nil
    }

    /// Resolves a timer slot from the row and the original column centers, which stay fixed during a nudge.
    private func timerDropPosition(at inLocation: CGPoint, from inSource: TimerDragSource) -> DropPosition? {
        guard let section = (0...self.timerModel.count).first(where: { self.groupFrame(at: $0)?.contains(inLocation) == true }) else { return nil }
        if section == self.timerModel.count {
            return .timer(IndexPath(item: 0, section: section))
        }
        let count = self.timerModel[section].count
        let lastSlot = section == inSource.indexPath.section ? count - 1 : count
        let column = Int(((inLocation.x - inSource.firstColumnCenter) / inSource.columnSpacing).rounded())
        let destination = IndexPath(item: min(lastSlot, max(0, column)), section: section)
        guard self.timerModel.canInsertTimer(at: destination, from: inSource.indexPath) else { return nil }
        return .timer(destination)
    }

    /* ############################################################## */
    /**
     This is set to true, if we want to override the pref.
     */
    var forceStart: Bool = false

    /** Recognizes row starts before any single-tap action is delivered. */
    var rowDoubleTapRecognizer: UITapGestureRecognizer?
    
    /* ############################################################## */
    /// The saved scroll position, if one has been established.
    private var _lastScrollPos: CGPoint?

    /* ############################################################## */
    /**
     The settings button, in the navbar.
     */
    @IBOutlet weak var settingsBarButtonItem: UIBarButtonItem?

    private let groupFilePicker = RiValT_TimerFilePicker()

    /* ############################################################## */
    /// The selected group's summary, overlaid on the scrolling timer matrix.
    @IBOutlet private weak var groupSummaryLabel: UILabel?
    /// Reserves the header area for the list insets and scroll-edge backdrop.
    @IBOutlet private weak var groupSummaryContainer: UIView?

    /// Backdrops for the scrolling rows beneath the summary and toolbar.
    private let _headerBlur = UIVisualEffectView(effect: UIBlurEffect(style: .systemMaterial))
    private let _toolbarBlur = UIVisualEffectView(effect: UIBlurEffect(style: .systemMaterial))
    // Keep the background gradient opaque under the summary. The edge mask supplies the fade.
    private let _headerBlurTint = CAGradientLayer()
    private let _toolbarBlurTint = CAGradientLayer()
    private let _toolbarBlurTintMask = CAGradientLayer()

    /* ############################################################## */
    /**
     The main collection view.
     */
    @IBOutlet weak var collectionView: UICollectionView?
    
    /* ############################################################## */
    /**
     The toolbar at the bottom of the screen.
     */
    @IBOutlet weak var toolbar: UIToolbar?

    /* ############################################################## */
    /**
     The trash button in the toolbar.
     */
    @IBOutlet weak var toolbarDeleteButton: UIBarButtonItem?

    private lazy var _trashLongPress = UILongPressGestureRecognizer(target: self, action: #selector(trashLongPressed))
    private lazy var _groupPan = UIPanGestureRecognizer(target: self, action: #selector(swipeGroup(_:)))
    private var _swipeStart = CGPoint.zero
    private var _groupSwipe: GroupSwipe?

    private lazy var _deleteGroupAction = UIAccessibilityCustomAction(name: "SLUG-DELETE-GROUP-BUTTON-TEXT".localizedVariant) { [weak self] _ in
        self?.confirmGroupDeletion() ?? false
    }

    /* ############################################################## */
    /**
     The "Play" (start) button in the toolbar.
     */
    @IBOutlet weak var toolbarPlayButton: UIBarButtonItem?

    /* ############################################################## */
    /**
     The edit button in the toolbar.
     */
    @IBOutlet weak var toolbarEditButton: RiValT_DisappearingBarButton?

    /* ############################################################## */
    /**
     This is the datasource for the collection view. We manage it dynamically.
     */
    var dataSource: UICollectionViewDiffableDataSource<Int, RiValT_TimerArray_Placeholder>?

    /* ############################################################## */
    /**
     Identifies each kind of snap position, including an uncommitted new row.
     */
    private enum DropPosition: Equatable {
        /// A drop position within an existing group.
        case timer(IndexPath)
        /// An insertion boundary where the drop would create a group.
        case newGroup(Int)
    }

    /// The starting position and column geometry, before any cells have moved.
    private struct TimerDragSource {
        let indexPath: IndexPath
        let firstColumnCenter: CGFloat
        let columnSpacing: CGFloat
    }

    /// The local timer drag session and its currently accepted destination.
    private weak var _timerDragSession: UIDragSession?
    private var _dropPosition: DropPosition?

    /// Keeps the original cell hidden while UIKit displays the lifted timer.
    private var _liftedTimerIndexPath: IndexPath? {
        didSet {
            if oldValue != self._liftedTimerIndexPath {
                self.collectionView?.collectionViewLayout.invalidateLayout()
            }
        }
    }

    /** The last position that produced feedback, kept through transient invalid proposals. */
    private var _lastDropPosition: DropPosition?

    private let _dragFeedback = RiValT_DragFeedback()

    /// Geometry of a lifted row, in the original collection layout.
    private struct GroupDrag {
        /// The original group being moved.
        let group: TimerGroup
        /// The group's section index when the drag began.
        let source: Int
        /// The original row rectangle in collection view coordinates.
        let frame: CGRect
        /// The vertical offset from the touch to the row's center.
        let grabOffsetY: CGFloat
        /// A local destination exists only while hovering over the editor.
        var destination: Int?
    }

    /// The active whole-group drag, if any.
    private var _groupDrag: GroupDrag?
    
    /* ############################################################## */
    /**
     This allows us to force-close the popover, easily.
     */
    weak var currentPopover: UIPopoverPresentationController?

    /// The iPad settings popover can reflow while its presenting window is resized.
    private var presentedIPadSettings: RiValT_Settings_ViewController? {
        guard UIDevice.current.userInterfaceIdiom == .pad, !ProcessInfo.processInfo.isMacCatalystApp else { return nil }
        return (self.presentedViewController ?? self.navigationController?.presentedViewController) as? RiValT_Settings_ViewController
    }
}

/* ###################################################################################################################################### */
// MARK: Base Class Overrides
/* ###################################################################################################################################### */
extension RiValT_GroupEditor_ViewController {
    /* ############################################################## */
    /**
     Called when the view has loaded.
     */
    override func viewDidLoad() {
        super.viewDidLoad()
        RiValT_AppDelegate.appDelegateInstance?.groupEditorController = self
        self.navigationItem.backButtonTitle = "SLUG-TIMERS-BACK".localizedVariant

        var titleConfiguration = UIButton.Configuration.plain()
        titleConfiguration.title = self.navigationItem.title
        titleConfiguration.baseForegroundColor = .label
        titleConfiguration.titleTextAttributesTransformer = UIConfigurationTextAttributesTransformer { attributes in
            var attributes = attributes
            attributes.font = .preferredFont(forTextStyle: .headline)
            return attributes
        }
        let titleButton = UIButton(configuration: titleConfiguration, primaryAction: UIAction { [weak self] _ in
            self?.openAboutScreen()
        })
        titleButton.titleLabel?.adjustsFontForContentSizeCategory = true
        titleButton.accessibilityHint = "SLUG-ACC-ABOUT-HINT".localizedVariant
        self.navigationItem.titleView = titleButton

        self.groupSummaryLabel?.maximumContentSizeCategory = .extraExtraExtraLarge
        self.collectionView?.isDirectionalLockEnabled = true
        let doubleTapper = UITapGestureRecognizer(target: self, action: #selector(self.groupDoubleTapped))
        doubleTapper.numberOfTapsRequired = 2
        doubleTapper.delaysTouchesBegan = true
        self.collectionView?.addGestureRecognizer(doubleTapper)
        self.rowDoubleTapRecognizer = doubleTapper

        // Trackpad swipes reveal row actions. A click and drag still lifts the group or timer.
        self._groupPan.delegate = self
        self._groupPan.maximumNumberOfTouches = 1
        self._groupPan.allowedScrollTypesMask = .all
        self.collectionView?.addGestureRecognizer(self._groupPan)
        self.collectionView?.panGestureRecognizer.require(toFail: self._groupPan)

        // The collection view owns individual timer drags. Its parent handles the row backgrounds.
        let groupDrag = UIDragInteraction(delegate: self)
        groupDrag.isEnabled = true
        self.view.addInteraction(groupDrag)
        self._trashLongPress.delegate = self
        self.toolbar?.addGestureRecognizer(self._trashLongPress)
        self.settingsBarButtonItem?.accessibilityLabel = "SLUG-ACC-SETTINGS-BUTTON-LABEL".localizedVariant
        self.settingsBarButtonItem?.accessibilityHint = "SLUG-ACC-SETTINGS-BUTTON-HINT".localizedVariant
        self.configureGroupFileButton()
        self.toolbarDeleteButton?.accessibilityIdentifier = "targetItem"
        self.toolbarDeleteButton?.accessibilityLabel = "SLUG-ACC-TOOLBAR-DELETE-LABEL".localizedVariant
        self.toolbarDeleteButton?.accessibilityHint = "SLUG-ACC-TOOLBAR-DELETE-HINT".localizedVariant
        self.toolbarPlayButton?.accessibilityLabel = "SLUG-ACC-TOOLBAR-PLAY-LABEL".localizedVariant
        self.toolbarPlayButton?.accessibilityHint = "SLUG-ACC-TOOLBAR-PLAY-HINT".localizedVariant
        self.toolbarEditButton?.accessibilityLabel = "SLUG-ACC-TOOLBAR-EDIT-LABEL".localizedVariant
        self.toolbarEditButton?.accessibilityHint = "SLUG-ACC-TOOLBAR-EDIT-HINT".localizedVariant
        
        let appearance = UIToolbarAppearance()
        appearance.configureWithTransparentBackground()
        appearance.backgroundColor = .clear
        appearance.backgroundImage = nil
        self.toolbar?.standardAppearance = appearance
        self.toolbar?.scrollEdgeAppearance = appearance

        self._toolbarBlurTint.mask = self._toolbarBlurTintMask
        if let collectionView = self.collectionView {
            if #available(iOS 26.0, *) {
                collectionView.topEdgeEffect.isHidden = true
                collectionView.bottomEdgeEffect.isHidden = true
            }
            for (blur, tint) in [(self._headerBlur, self._headerBlurTint), (self._toolbarBlur, self._toolbarBlurTint)] {
                blur.isUserInteractionEnabled = false
                blur.isHidden = true
                blur.contentView.layer.addSublayer(tint)
                self.view.insertSubview(blur, aboveSubview: collectionView)
            }
        }
        self.registerForTraitChanges([UITraitUserInterfaceStyle.self, UITraitAccessibilityContrast.self]) { (controller: RiValT_GroupEditor_ViewController, _) in
            controller.view.setNeedsLayout()
        }
    }

    /* ############################################################## */
    /**
     Called just before the view appears.
     
     We use the opportunity to switch to the editor, if we have just one timer, and this is the first time through.
     
     - parameter inIsAnimated: True, if the appearance is animated.
     */
    override func viewWillAppear(_ inIsAnimated: Bool) {
        super.viewWillAppear(inIsAnimated)
        self.navigationController?.isNavigationBarHidden = false
        // The timer editor can change a timer's contents or delete it entirely.
        self.updateSnapshot(reloadingData: true)
        self.checkForFastForward()
    }

    /* ############################################################## */
    /**
     Called just after the view appeared.
     
     - parameter inIsAnimated: True, if the appearance is animated.
     */
    override func viewDidAppear(_ inIsAnimated: Bool) {
        super.viewDidAppear(inIsAnimated)
        if self._lastScrollPos == nil,
           let collectionView = self.collectionView,
           let selectedSectionIndex = self.timerModel?.selectedTimer?.indexPath,
           selectedSectionIndex.section < collectionView.numberOfSections,
           selectedSectionIndex.item < collectionView.numberOfItems(inSection: selectedSectionIndex.section) {
            collectionView.scrollToItem(at: selectedSectionIndex, at: .bottom, animated: false)
            self._lastScrollPos = collectionView.contentOffset
        }
        self.updateScrollEdgeBlurVisibility()
    }

    /* ############################################################## */
    /**
     Called just before the view disappears.
     
     - parameter inIsAnimated: True, if the disappearance is animated.
     */
    override func viewWillDisappear(_ inIsAnimated: Bool) {
        self.closeGroupSwipe()
        self.finishGroupDrag(commit: false)
        RiValT_Settings.ephemeralFirstTime = false
        self._lastScrollPos = collectionView?.contentOffset
        super.viewWillDisappear(inIsAnimated)
    }
    
    /* ############################################################## */
    /**
     Called when the view lays out its view hierarchy.
     */
    override func viewDidLayoutSubviews() {
        super.viewDidLayoutSubviews()
        self.presentedIPadSettings?.viewIfLoaded?.setNeedsLayout()
        // Replacing the layout or snapshot while UIKit is opening a drop gap resets its preview.
        guard self._groupDrag == nil, self._timerDragSession == nil, self.collectionView?.hasActiveDrop != true else { return }
        if let collectionView = self.collectionView {
            var insets = collectionView.contentInset
            insets.top = self.groupSummaryContainer?.bounds.height ?? 0
            insets.bottom = self.toolbar?.bounds.height ?? 0
            if collectionView.contentInset != insets {
                // The first and last rows clear the overlays at their respective scroll limits.
                let lastScrollPos = self._lastScrollPos
                collectionView.contentInset = insets
                collectionView.verticalScrollIndicatorInsets = UIEdgeInsets(top: insets.top, left: 0, bottom: insets.bottom, right: 0)
                self._lastScrollPos = lastScrollPos
            }
        }
        self.setupDataSource()
        self.createLayout()
        self.updateSnapshot()
        self.watchDelegate?.updateSettings()
        if let lastScrollPos = self._lastScrollPos {
            self.collectionView?.setContentOffset(lastScrollPos, animated: false)
        } else if let collectionView = self.collectionView,
                  let selectedSectionIndex = self.timerModel?.selectedTimer?.indexPath,
                  selectedSectionIndex.section < collectionView.numberOfSections,
                  selectedSectionIndex.item < collectionView.numberOfItems(inSection: selectedSectionIndex.section) {
            collectionView.scrollToItem(at: selectedSectionIndex, at: .centeredVertically, animated: false)
            self._lastScrollPos = collectionView.contentOffset
        }
        self.updateToolbar()
        if let groupSummaryContainer = self.groupSummaryContainer {
            self.layoutScrollEdgeBlur(self._headerBlur, tint: self._headerBlurTint, behind: groupSummaryContainer, atTop: true)
        }
        if let toolbar = self.toolbar {
            self.layoutScrollEdgeBlur(self._toolbarBlur, tint: self._toolbarBlurTint, behind: toolbar, atTop: false)
        }
        self.updateScrollEdgeBlurVisibility()
    }

    /// Fades in the blur toward the outside of the list, then blends it back into the surrounding background.
    private func layoutScrollEdgeBlur(_ blur: UIVisualEffectView, tint: CAGradientLayer, behind overlay: UIView, atTop: Bool) {
        let overlayFrame = overlay.convert(overlay.bounds, to: self.view)
        let bounds = self.view.bounds
        let insideFade: CGFloat = 16
        let outsideSpace = atTop ? overlayFrame.minY - bounds.minY : bounds.maxY - overlayFrame.maxY
        let outsideFade = max(0, min(16, outsideSpace))
        let frame = CGRect(x: bounds.minX, y: overlayFrame.minY - (atTop ? outsideFade : insideFade),
                           width: bounds.width, height: insideFade + overlayFrame.height + outsideFade)
        guard overlayFrame.height > 0 else { return }

        // Match the screen gradient so the material blends into the background around the rows.
        let background = self.gradientLayer as? CAGradientLayer
        let backgroundFrame = background?.frame ?? bounds
        let solidColor = (self.view.backgroundColor ?? .systemBackground).resolvedColor(with: self.traitCollection).cgColor
        CATransaction.begin()
        CATransaction.setDisableActions(true)
        tint.frame = backgroundFrame.offsetBy(dx: -frame.minX, dy: -frame.minY)
        tint.colors = background?.colors ?? [solidColor, solidColor]
        if !atTop {
            // Keep the blur above the toolbar and match the background beneath its controls.
            let mask = self._toolbarBlurTintMask
            mask.frame = frame.offsetBy(dx: -backgroundFrame.minX, dy: -backgroundFrame.minY)
            mask.colors = [UIColor.black.withAlphaComponent(self.isDarkMode ? 0.76 : 0.93).cgColor,
                           UIColor.black.cgColor, UIColor.black.cgColor]
            mask.locations = [0, NSNumber(value: Double(insideFade / frame.height)), 1]
        }
        CATransaction.commit()

        guard blur.frame != frame else { return }
        blur.frame = frame

        let gradient = CAGradientLayer()
        gradient.frame = blur.bounds
        gradient.startPoint = CGPoint(x: 0.5, y: atTop ? 1 : 0)
        gradient.endPoint = CGPoint(x: 0.5, y: atTop ? 0 : 1)
        // Reach full blur just inside the overlay so row details soften before meeting the controls.
        let overlayStart = Double(insideFade / frame.height)
        let fullBlur = Double((insideFade + overlayFrame.height * 0.18) / frame.height)
        let overlayEnd = Double((insideFade + overlayFrame.height) / frame.height)
        gradient.locations = [0, NSNumber(value: overlayStart), NSNumber(value: fullBlur), NSNumber(value: overlayEnd), 1]
        gradient.colors = [UIColor.clear.cgColor, UIColor.black.withAlphaComponent(0.7).cgColor,
                           UIColor.black.cgColor, UIColor.black.cgColor, UIColor.clear.cgColor]
        let mask = UIView(frame: blur.bounds)
        mask.layer.addSublayer(gradient)
        blur.mask = mask
    }

    /// Applies the backdrops only at edges where the list extends behind the controls.
    private func updateScrollEdgeBlurVisibility() {
        guard let collectionView = self.collectionView else { return }
        let viewport = collectionView.bounds.inset(by: collectionView.adjustedContentInset)
        let hasContent = collectionView.contentSize.height > 0
        self._headerBlur.isHidden = !hasContent || viewport.minY <= 0
        self._toolbarBlur.isHidden = !hasContent || viewport.maxY >= collectionView.contentSize.height
    }

    /* ################################################################## */
    /**
     Called to allow us to do something when we change layout size (like rotating)
     
     - parameter inSize: The new size
     - parameter inCoordinator: The coordinator object.
     */
    override func viewWillTransition(to inSize: CGSize, with inCoordinator: any UIViewControllerTransitionCoordinator) {
        self.closeGroupSwipe()
        self.finishGroupDrag(commit: false)
        super.viewWillTransition(to: inSize, with: inCoordinator)
        guard self.presentedIPadSettings == nil else { return }
        self.currentPopover?.presentedViewController.dismiss(animated: true)
        self.currentPopover = nil
    }
    
    /* ################################################################## */
    /**
     Called to allow us to do something before dismissing a popover.
     
     - parameter: ignored.
     
     - returns: True (all the time).
     */
    override func popoverPresentationControllerShouldDismissPopover(_: UIPopoverPresentationController) -> Bool {
        self.setUpNavBarItems()
        self.currentPopover = nil
        return true
    }

    /* ################################################################## */
    /**
     Refreshes the controls after a popover has finished dismissing.

     - parameter inController: The dismissed popover controller.
     */
    func popoverPresentationControllerDidDismissPopover(_ inController: UIPopoverPresentationController) {
        self.updateToolbar()
        self.setUpNavBarItems()
        self.currentPopover = nil
    }
    
    /* ################################################################## */
    /**
     Called to allow us to do something before displaying a popover.
     
     - parameter inController: The popover controller about to be displayed.
     */
    override func prepareForPopoverPresentation(_ inController: UIPopoverPresentationController) {
        self.currentPopover = inController
    }
    
    /* ############################################################## */
    /**
     Called when we are to segue to another view controller.

     - parameter inSegue: The segue instance.
     - parameter inData: An opaque parameter with any associated data.
     */
    override func prepare(for inSegue: UIStoryboardSegue, sender inData: Any?) {
        if let destination = inSegue.destination as? RiValT_RunningTimer_ContainerViewController,
           let timer = inData as? Timer {
            destination.timer = timer
            destination.forceStart = self.forceStart
        } else if let destination = inSegue.destination as? RiValT_TimerEditor_PageViewContainer,
                  let optionalString = inData as? String,
                  !optionalString.isEmpty {
            destination.optionalTitle = optionalString
        }
        
        self.forceStart = false
    }
}

/* ###################################################################################################################################### */
// MARK: Instance Methods
/* ###################################################################################################################################### */
extension RiValT_GroupEditor_ViewController {
    /* ############################################################## */
    /**
     This simply opens the about this app screen.
     */
    func openAboutScreen() {
        self.performSegue(withIdentifier: Self._aboutScreenSegueID, sender: nil)
    }
    
    /* ############################################################## */
    /**
     We set up the navbar buttons.
     */
    func setUpNavBarItems() {
        let soundSettingsButtonItem = SoundBarButtonItem()
        soundSettingsButtonItem.isAccessibilityElement = true
        soundSettingsButtonItem.accessibilityLabel = "SLUG-ACC-SOUND-SETTINGS-BUTTON-LABEL".localizedVariant
        soundSettingsButtonItem.accessibilityHint = "SLUG-ACC-SOUND-SETTINGS-BUTTON-HINT".localizedVariant
        soundSettingsButtonItem.group = self.timerModel.selectedTimer?.group
        soundSettingsButtonItem.target = self
        soundSettingsButtonItem.action = #selector(soundSettingsButtonHit)
        soundSettingsButtonItem.tintColor = .accent
        let displaySettingsButtonItem = DisplayBarButtonItem()
        displaySettingsButtonItem.isAccessibilityElement = true
        displaySettingsButtonItem.accessibilityLabel = "SLUG-ACC-DISPLAY-SETTINGS-BUTTON-LABEL".localizedVariant
        displaySettingsButtonItem.accessibilityHint = "SLUG-ACC-DISPLAY-SETTINGS-BUTTON-HINT".localizedVariant
        displaySettingsButtonItem.group = self.timerModel.selectedTimer?.group
        displaySettingsButtonItem.target = self
        displaySettingsButtonItem.action = #selector(displaySettingsButtonHit)
        displaySettingsButtonItem.tintColor = .accent
        if #available(iOS 26.0, *) {
            soundSettingsButtonItem.hidesSharedBackground = true
            displaySettingsButtonItem.hidesSharedBackground = true
        }
        self.navigationItem.rightBarButtonItems = nil
        self.navigationItem.rightBarButtonItems = [soundSettingsButtonItem, UIBarButtonItem.flexibleSpace(), displaySettingsButtonItem]
    }

    /* ############################################################## */
    /**
     If the first time through, and we only have one timer, we go straight to the editor.
     */
    func checkForFastForward() {
        let wasFirstTime = RiValT_Settings.ephemeralFirstTime
        RiValT_Settings.ephemeralFirstTime = false
        if wasFirstTime,
           2 > self.navigationController?.viewControllers.count ?? 0,
           1 == timerModel.allTimers.count {
            self.goEditYourself()
        }
    }

    /* ############################################################## */
    /**
     This establishes the display layout for our collection view.
     
     Each group of timers is a row, with up to 4 timers each.
     
     At the end of rows with less than 4 timers, or at the end of the collection view, we have "add" items.
     */
    func createLayout() {
        let layout = UICollectionViewCompositionalLayout { [weak self] inSection, _ -> NSCollectionLayoutSection? in
            // The reason for the weird width, is to prevent the end "add" item from vertically flowing.
            // This only happens, if there are 3 items already there, and a new item is being dragged in from another group.
            let groupSize = NSCollectionLayoutSize(widthDimension: .fractionalWidth(1.5),
                                                   heightDimension: .absolute(RiValT_BaseCollectionCell.itemSize.heightDimension.dimension + 1)
            )

            let item = NSCollectionLayoutItem(layoutSize: RiValT_TimerArray_IconCell.itemSize)

            item.contentInsets = NSDirectionalEdgeInsets(top: Self._itemGuttersInDisplayUnits + 1,
                                                         leading: Self._itemGuttersInDisplayUnits + 1,
                                                         bottom: Self._itemGuttersInDisplayUnits,
                                                         trailing: Self._itemGuttersInDisplayUnits
            )
            
            let group = NSCollectionLayoutGroup.horizontal(layoutSize: groupSize, subitems: [item])
            
            let section = NSCollectionLayoutSection(group: group)
            
            let background = NSCollectionLayoutDecorationItem.background(elementKind: SectionBackgroundView.reuseIdentifier)
            if let swipe = self?._groupSwipe, swipe.section == inSection {
                if swipe.action == .duplicate {
                    background.contentInsets.leading = swipe.reveal
                } else {
                    background.contentInsets.trailing = swipe.reveal
                }
            }
            if self?.insertionPreviewSection == inSection {
                let height = RiValT_BaseCollectionCell.itemSize.heightDimension.dimension + 1
                section.contentInsets.top = height
                background.contentInsets.top = height
            }
            section.decorationItems = [background]
            section.visibleItemsInvalidationHandler = { [weak self] items, _, _ in
                guard let self else { return }
                if let swipe = self._groupSwipe, swipe.section == inSection {
                    swipe.apply(to: items)
                    return
                }
                guard let drag = self._groupDrag, let destination = drag.destination else {
                    self.applyTimerDropLayout(to: items, in: inSection)
                    return
                }
                // Slide the intervening rows into the vacated slot. UIKit carries the lifted row.
                var offset: CGFloat = 0
                if inSection > drag.source && inSection <= destination {
                    offset = -drag.frame.height
                } else if inSection >= destination && inSection < drag.source {
                    offset = drag.frame.height
                }
                for item in items {
                    item.alpha = inSection == drag.source ? 0 : 1
                    item.transform = CGAffineTransform(translationX: 0, y: offset)
                }
            }
            
            return section
        }
        
        layout.register(SectionBackgroundView.self, forDecorationViewOfKind: SectionBackgroundView.reuseIdentifier)
        
        self.collectionView?.collectionViewLayout = layout
    }

    /// Closes the lifted timer's slot and opens space at the proposed destination.
    private func applyTimerDropLayout(to inItems: [any NSCollectionLayoutVisibleItem], in inSection: Int) {
        let source = self._timerDragSession?.localContext as? TimerDragSource
        let sourceItem = source?.indexPath.section == inSection ? source?.indexPath.item : nil
        let destinationItem: Int?
        if case .timer(let destination) = self._dropPosition, destination.section == inSection {
            destinationItem = destination.item
        } else {
            destinationItem = nil
        }
        let isTrailingRow = inSection == self.timerModel.count
        let addCellIndex = isTrailingRow ? 0 : TimerGroup.maxTimersInGroup - 1
        let hidesAddCell = destinationItem != nil && sourceItem == nil
            && (isTrailingRow || self.timerModel[inSection].count == addCellIndex)
        for item in inItems where item.representedElementCategory == .cell {
            let index = item.indexPath.item
            // Keep the source slot in place whenever the timer has no valid destination.
            let closesSourceSlot = self._dropPosition != nil && (sourceItem.map { index > $0 } ?? false)
            let shiftedIndex = index - (closesSourceSlot ? 1 : 0)
            let opensDestinationSlot = destinationItem.map { shiftedIndex >= $0 } ?? false
            let targetIndex = shiftedIndex + (opensDestinationSlot ? 1 : 0)
            item.transform = CGAffineTransform(translationX: CGFloat(targetIndex - index) * (source?.columnSpacing ?? 0), y: 0)
            let isLiftedTimer = item.indexPath == self._liftedTimerIndexPath
            let isHiddenAddCell = hidesAddCell && index == addCellIndex
            item.alpha = isLiftedTimer || isHiddenAddCell ? 0 : 1
        }
    }
    
    /* ############################################################## */
    /**
     This sets up the data source cells.
     */
    func setupDataSource() {
        // Keep the populated snapshot when another layout pass occurs during startup.
        guard self.dataSource == nil, let collectionView = self.collectionView else { return }
        self.dataSource = UICollectionViewDiffableDataSource<Int, RiValT_TimerArray_Placeholder>(collectionView: collectionView) { [self] inCollectionView, inIndexPath, inItem in
            var ret = UICollectionViewCell()
            
            // If this cell has a timer, we create a timer cell.
            if let timer = inItem.timer,
               let cell = inCollectionView.dequeueReusableCell(withReuseIdentifier: RiValT_TimerArray_IconCell.reuseIdentifier, for: inIndexPath) as? RiValT_TimerArray_IconCell {
                self.configureTimerCell(cell, with: timer, at: inIndexPath)
                ret = cell
            // Otherwise, we create an add cell.
            } else if let cell = inCollectionView.dequeueReusableCell(withReuseIdentifier: RiValT_TimerArray_AddCell.reuseIdentifier, for: inIndexPath) as? RiValT_TimerArray_AddCell {
                cell.configure(indexPath: inIndexPath, myController: self)
                ret = cell
            }
            
            return ret
        }
        
        collectionView.dataSource = self.dataSource
    }

    /// Configures the timer display and its accessibility state together.
    private func configureTimerCell(_ inCell: RiValT_TimerArray_IconCell, with inTimer: Timer, at inIndexPath: IndexPath) {
        inCell.configure(with: inTimer, indexPath: inIndexPath, myController: self)
        inCell.isAccessibilityElement = true
        inCell.accessibilityLabel = String(format: "SLUG-ACC-COLLECTION-TIMER-FORMAT-LABEL".localizedVariant, inIndexPath.item + 1, inIndexPath.section + 1)
        inCell.accessibilityTraits = inTimer.isSelected ? [.button, .selected] : .button
        var actions = self.groupAccessibilityActions(for: inTimer)
        if let group = inTimer.group {
            for action in GroupAction.allCases where action == .duplicate || self.timerModel.count > 1 {
                actions.append(UIAccessibilityCustomAction(name: action.title) { [weak self, weak group] _ in
                    guard let group else { return false }
                    return self?.performGroupAction(action, on: group) ?? false
                })
            }
        }
        inCell.accessibilityCustomActions = actions
    }

    /// Refreshes the selection in place so the drag can capture the existing views.
    private func selectTimerForDrag(at inIndexPath: IndexPath, in inCollectionView: UICollectionView) {
        let previous = self.timerModel.selectedTimer?.indexPath
        guard previous != inIndexPath else { return }
        self.timerModel.selectTimer(inIndexPath)
        let changesGroup = previous?.section != inIndexPath.section
        for indexPath in [previous, inIndexPath].compactMap({ $0 }) {
            if let timer = self.timerModel.getTimer(at: indexPath),
               let cell = inCollectionView.cellForItem(at: indexPath) as? RiValT_TimerArray_IconCell {
                self.configureTimerCell(cell, with: timer, at: indexPath)
            }
            let group = self.timerModel[indexPath.section]
            if changesGroup && !group.isFull {
                let addPath = IndexPath(item: group.count, section: indexPath.section)
                (inCollectionView.cellForItem(at: addPath) as? RiValT_TimerArray_AddCell)?.configure(indexPath: addPath, myController: self)
            }
        }
        self.updateGroupSummary()
        self.updateToolbar()
        self.setUpNavBarItems()
        inCollectionView.collectionViewLayout.invalidateLayout()
        inCollectionView.layoutIfNeeded()
    }

    /* ############################################################## */
    /**
     This updates the collection view snapshot. Reloading also refreshes cells whose timer contents or selection changed.
     */
    func updateSnapshot(reloadingData: Bool = false) {
        self.closeGroupSwipe()
        var snapshot = NSDiffableDataSourceSnapshot<Int, RiValT_TimerArray_Placeholder>()
        for (sectionIndex, group) in self.timerModel.enumerated() {
            snapshot.appendSections([sectionIndex])
            snapshot.appendItems(group.allTimers.map { RiValT_TimerArray_Placeholder(timer: $0) }, toSection: sectionIndex)
            if !group.isFull {
                snapshot.appendItems([RiValT_TimerArray_Placeholder()], toSection: sectionIndex)
            }
        }
        
        let lastSection = timerModel.count
        snapshot.appendSections([lastSection])
        snapshot.appendItems([RiValT_TimerArray_Placeholder()], toSection: lastSection)

        if reloadingData {
            self.dataSource?.applySnapshotUsingReloadData(snapshot)
        } else {
            self.dataSource?.apply(snapshot, animatingDifferences: false)
        }
        self.updateGroupSummary()
        self.updateToolbar()
        self.setUpNavBarItems()
    }

    /// Shows the group duration and, for groups with multiple timers, the Combine Timers status.
    func updateGroupSummary() {
        guard let timer = self.timerModel.selectedTimer, let group = timer.group, let groupIndex = group.index else {
            self.groupSummaryLabel?.text = nil
            return
        }

        let total = TimerCountdown(timer, combineTimers: true).totalDuration
        let duration = Duration.seconds(total).formatted(.units(allowed: [.hours, .minutes, .seconds], width: .narrow))
        var summary = String.localizedStringWithFormat("SLUG-GROUP-EDITOR-SUMMARY".localizedVariant, groupIndex + 1, duration)
        if group.count > 1 {
            let status = RiValT_Settings().combineTimers ? "SLUG-GROUP-EDITOR-COMBINE-ON" : "SLUG-GROUP-EDITOR-COMBINE-OFF"
            summary += "\n" + status.localizedVariant
        }
        if self.groupSummaryLabel?.text != summary {
            self.groupSummaryLabel?.text = summary
        }
    }
    
    /* ############################################################## */
    /**
     This updates the items in the toolbar.
     */
    func updateToolbar() {
        self.toolbarDeleteButton?.isEnabled = 1 < self.timerModel.allTimers.count
        self.toolbarDeleteButton?.accessibilityCustomActions = self.timerModel.count > 1 ? [self._deleteGroupAction] : nil
        self.toolbarPlayButton?.isEnabled = false
        self.toolbarEditButton?.isEnabled = !RiValT_Settings().oneTapEditing
        guard let timer = self.timerModel.selectedTimer else { return }
        self.toolbarPlayButton?.isEnabled = 0 < timer.startingTimeInSeconds
        self.toolbarPlayButton?.image = UIImage(systemName: 0 < timer.startingTimeInSeconds ? "play.fill" : "play.slash")
    }
}

/* ###################################################################################################################################### */
// MARK: Callbacks
/* ###################################################################################################################################### */
extension RiValT_GroupEditor_ViewController {
    /** The selected group's trailing slot and the bottom add-group slot can show a plus button. */
    func canAddTimer(at indexPath: IndexPath) -> Bool {
        if indexPath.section == self.timerModel.count {
            return indexPath.item == 0
        }
        guard let group = self.timerModel.selectedGroup else { return false }
        return group.index == indexPath.section && indexPath.item == group.count && !group.isFull
    }

    /** Only a button that was visible when the user tapped can create a timer. */
    func addTimer(from cell: RiValT_TimerArray_AddCell) {
        guard self._groupDrag == nil, let collectionView,
              let indexPath = collectionView.indexPath(for: cell), self.canAddTimer(at: indexPath)
        else { return }

        self.timerModel.createNewTimer(at: indexPath).isSelected = true
        self._lastScrollPos = nil
        self.impactHaptic(1.0)
        self.updateSettings()
        self.updateSnapshot(reloadingData: true)
        collectionView.scrollToItem(at: IndexPath(item: 0, section: self.timerModel.count), at: .top, animated: true)
        self.goEditYourself(optionalTitle: "SLUG-NEW-TIMER".localizedVariant)
    }

    /* ############################################################## */
    /**
     Called when the toolbar delete timer button is hit.
     
     - parameter: ignored.
     */
    @IBAction func toolbarDeleteButtonHit(_: Any) {
        /// Removes the confirmed preset and updates the editor and Watch selection when another timer is selected.
        func _executeDelete() {
            guard let timer = self.timerModel.selectedTimer,
                  let indexPath = timer.indexPath,
                  1 < self.timerModel.allTimers.count
            else { return }
            
            self.timerModel.removeTimer(from: indexPath)

            if let timer = self.timerModel.selectedTimer,
               let indexPath = timer.indexPath,
               let collectionView = self.collectionView {
                self.selectTimer(at: indexPath, in: collectionView, allowsEditing: false)
                self.watchDelegate?.publishSnapshot()
            }
        }
        
        let messageText = "SLUG-DELETE-CONFIRM-MESSAGE".localizedVariant
        
        let alertController = UIAlertController(title: "SLUG-DELETE-CONFIRM-HEADER".localizedVariant, message: messageText, preferredStyle: .alert)
        
        // This simply displays the main message as left-aligned.
        let paragraphStyle = NSMutableParagraphStyle()
        paragraphStyle.alignment = NSTextAlignment.left

        let attributedMessageText = NSMutableAttributedString(
            string: messageText,
            attributes: [
                NSAttributedString.Key.paragraphStyle: paragraphStyle,
                NSAttributedString.Key.font: UIFont.preferredFont(forTextStyle: UIFont.TextStyle.body),
                NSAttributedString.Key.foregroundColor: UIColor.label
            ]
        )
        
        alertController.setValue(attributedMessageText, forKey: "attributedMessage")
        
        let okAction = UIAlertAction(title: "SLUG-DELETE-BUTTON-TEXT".localizedVariant, style: .destructive) { _ in _executeDelete() }
        
        okAction.setAccessibility(label: "SLUG-ACC-DELETE-TIMER-CONFIRM-LABEL", hint: "SLUG-ACC-DELETE-TIMER-CONFIRM-HINT")
        alertController.addAction(okAction)

        let cancelAction = UIAlertAction(title: "SLUG-CANCEL-BUTTON-TEXT".localizedVariant, style: .cancel, handler: nil)

        cancelAction.setAccessibility(label: "SLUG-ACC-DELETE-TIMER-CANCEL-LABEL", hint: "SLUG-ACC-DELETE-TIMER-CANCEL-HINT")
        alertController.addAction(cancelAction)

        self.impactHaptic(1.0)

        alertController.localizeStuff()
        
        present(alertController, animated: true, completion: nil)
    }

    @objc private func trashLongPressed(_ press: UILongPressGestureRecognizer) {
        if press.state == .began {
            self.confirmGroupDeletion()
        }
    }

    /// A swipe or VoiceOver row action targets that row without changing the selection.
    @discardableResult
    private func confirmGroupDeletion(of target: TimerGroup? = nil) -> Bool {
        self.closeGroupSwipe()
        guard self.presentedViewController == nil, !self.isReorderingTimers, self.timerModel.count > 1,
              let group = target ?? self.timerModel.selectedGroup, group.model === self.timerModel, let index = group.index else { return false }

        let title = String.localizedStringWithFormat("SLUG-DELETE-GROUP-CONFIRM-HEADER".localizedVariant, index + 1)
        let alert = UIAlertController(title: title, message: "SLUG-DELETE-GROUP-CONFIRM-MESSAGE".localizedVariant, preferredStyle: .alert)
        alert.addAction(UIAlertAction(title: "SLUG-CANCEL-BUTTON-TEXT".localizedVariant, style: .cancel))
        alert.addAction(UIAlertAction(title: "SLUG-DELETE-GROUP-BUTTON-TEXT".localizedVariant, style: .destructive) { [weak self] _ in
            guard let self, group.index == index else { return }
            let wasSelected = group.isSelected
            let removed = target == nil ? self.timerModel.removeSelectedGroup(group) : self.timerModel.removeGroup(group)
            guard removed else { return }
            self.updateSettings()
            self.updateSnapshot(reloadingData: true)
            if wasSelected, let indexPath = self.timerModel.selectedTimer?.indexPath {
                self.collectionView?.scrollToItem(at: indexPath, at: [], animated: false)
            }
        })
        self.impactHaptic(1.0)
        self.present(alert, animated: true)
        return true
    }
    
    /* ############################################################## */
    /**
     Called when the "Play" button is hit.
     
     - parameter: ignored (and can be omitted).
     */
    @IBAction func toolbarPlayButtonHit(_: UIBarButtonItem! = nil) {
        guard let timer = self.timerModel.selectedTimer, timer.startingTimeInSeconds > 0 else { return }
        self.impactHaptic()
        self.performSegue(withIdentifier: RiValT_RunningTimer_ContainerViewController.segueID, sender: timer)
    }
    
    /* ############################################################## */
    /**
     Called when the Watch wants us to play.
     */
    func remotePlay() {
        self.forceStart = true
        self.performSegue(withIdentifier: RiValT_RunningTimer_ContainerViewController.segueID, sender: self.timerModel.selectedTimer)
    }

    /* ############################################################## */
    /**
     Called when the "Edit" button is hit.
     
     - parameter: ignored.
     */
    @IBAction func toolbarEditButtonHit(_: Any! = nil) {
        self.impactHaptic()
        self.goEditYourself()
    }
    
    /* ############################################################## */
    /**
     Called to segue to the editor screen.
     */
    func goEditYourself(optionalTitle inTitle: String? = nil) {
        self.performSegue(withIdentifier: Self._timerEditSegueID, sender: inTitle)
    }

    /// Presents a Group Editor popover with its pointer anchored to the originating bar button.
    private func presentPopover(_ controller: RiValT_GroupEditor_Popover, from item: UIBarButtonItem) {
        controller.modalPresentationStyle = .popover
        guard let popover = controller.popoverPresentationController else { return }
        popover.delegate = self
        let bar = navigationController?.navigationBar
        guard let sourceView = bar ?? view else { return }
        bar?.layoutIfNeeded()
        // A view-and-rect anchor keeps the outlined pointer below the button on iOS 26 and later.
        popover.sourceView = sourceView
        if let frame = item.frame(in: sourceView), !frame.isEmpty {
            popover.sourceRect = frame
        } else if let screen = sourceView.window?.windowScene?.screen, !item.accessibilityFrame.isEmpty {
            popover.sourceRect = sourceView.convert(item.accessibilityFrame, from: screen.coordinateSpace)
        } else {
            let margins = sourceView.layoutMarginsGuide.layoutFrame
            let isLeading = navigationItem.leftBarButtonItems?.contains(where: { $0 === item }) == true
            let isLeft = isLeading == (sourceView.effectiveUserInterfaceLayoutDirection == .leftToRight)
            let anchorY = bar?.bounds.maxY ?? sourceView.safeAreaLayoutGuide.layoutFrame.minY
            popover.sourceRect = CGRect(x: isLeft ? margins.minX : margins.maxX, y: anchorY, width: 1, height: 1)
        }
        popover.permittedArrowDirections = .up
        popover.backgroundColor = RiValT_GroupEditor_PopoverBackgroundView.fillColor
        popover.popoverBackgroundViewClass = RiValT_GroupEditor_PopoverBackgroundView.self
        // Catalyst hosts the popover in a separate window, outside the main window's drop target.
        if let scene = sourceView.window?.windowScene?.delegate as? RiValT_SceneDelegate {
            controller.view.addInteraction(UIDropInteraction(delegate: scene))
        }
        self.present(controller, animated: true)
    }

    /* ############################################################## */
    /**
     The sound settings button was hit.
     
     - parameter: ignored.
     */
    @IBAction func soundSettingsButtonHit(_ inBarButtonItem: UIBarButtonItem) {
        self.impactHaptic()
        guard let controller = self.storyboard?.instantiateViewController(withIdentifier: RiValT_SoundSettings_ViewController.storyboardID) as? RiValT_SoundSettings_ViewController else { return }
        controller.group = self.timerModel.selectedTimer?.group
        self.presentPopover(controller, from: inBarButtonItem)
    }

    /* ############################################################## */
    /**
     The dsiplay settings button was hit.
     
     - parameter: ignored.
     */
    @IBAction func displaySettingsButtonHit(_ inBarButtonItem: UIBarButtonItem) {
        self.impactHaptic()
        guard let controller = self.storyboard?.instantiateViewController(withIdentifier: RiValT_DisplaySettings_ViewController.storyboardID) as? RiValT_DisplaySettings_ViewController else { return }
        controller.group = self.timerModel.selectedTimer?.group
        self.presentPopover(controller, from: inBarButtonItem)
    }

    /* ############################################################## */
    /**
     The main settings button was hit.
     
     - parameter: ignored.
     */
    @IBAction func settingsButtonHit(_ inBarButtonItem: UIBarButtonItem) {
        self.impactHaptic()
        guard let controller = self.storyboard?.instantiateViewController(withIdentifier: RiValT_Settings_ViewController.storyboardID) as? RiValT_Settings_ViewController else { return }
        controller.myOwner = self
        self.presentPopover(controller, from: inBarButtonItem)
    }
    
    /* ############################################################## */
    /**
     Selects the tapped timer or group. In the already selected group, also invokes Play.
     
     - parameter inTapGesture: The tap that caused the call.
     */
    @objc func groupDoubleTapped(_ inTapGesture: UITapGestureRecognizer) {
        guard self._groupDrag == nil, let collectionView = self.collectionView else { return }
        let location = inTapGesture.location(in: collectionView)
        guard let section = (0..<self.timerModel.count).first(where: { groupFrame(at: $0)?.contains(location) == true }) else { return }
        let tappedItem = collectionView.indexPathForItem(at: location)

        guard self.timerModel[section].isSelected else {
            self.selectTimer(at: tappedItem ?? IndexPath(item: 0, section: section), in: collectionView, allowsEditing: false)
            self.watchDelegate?.publishSnapshot()
            return
        }

        if let indexPath = tappedItem,
           let timer = self.timerModel.getTimer(at: indexPath), !timer.isSelected {
            self.selectTimer(at: indexPath, in: collectionView, allowsEditing: false)
        }
        self.toolbarPlayButtonHit()
    }

    /// Selects the first preset and starts the group if that preset has a nonzero duration.
    ///
    /// - Returns: Whether the running timer screen was opened.
    @discardableResult
    private func startGroupFromFirstTimer(_ group: TimerGroup) -> Bool {
        guard self._groupDrag == nil, group.isSelected, let timer = group.first, let collectionView else { return false }
        self._lastScrollPos = collectionView.contentOffset
        timer.isSelected = true
        self.updateSettings()
        self.updateSnapshot()
        collectionView.reloadData()
        self.watchDelegate?.publishSnapshot()
        guard 0 < timer.startingTimeInSeconds else { return false }
        self.impactHaptic()
        self.forceStart = true
        self.performSegue(withIdentifier: RiValT_RunningTimer_ContainerViewController.segueID, sender: timer)
        return true
    }

    /// Offers group start and reorder commands on the selected timer.
    private func groupAccessibilityActions(for timer: Timer) -> [UIAccessibilityCustomAction] {
        guard timer.isSelected, let group = timer.group, let index = group.index else { return [] }
        var actions: [UIAccessibilityCustomAction] = []
        if let first = group.first, first.startingTimeInSeconds > 0 {
            actions.append(UIAccessibilityCustomAction(name: "SLUG-ACC-GROUP-START-ACTION".localizedVariant) { [weak self, weak group] _ in
                guard let group else { return false }
                return self?.startGroupFromFirstTimer(group) ?? false
            })
        }
        for (offset, name) in [(-1, "SLUG-ACC-GROUP-MOVE-UP-ACTION"), (1, "SLUG-ACC-GROUP-MOVE-DOWN-ACTION")] where (0..<timerModel.count).contains(index + offset) {
            actions.append(UIAccessibilityCustomAction(name: name.localizedVariant) { [weak self, weak group] _ in
                guard let self, let group, group.isSelected, let source = group.index else { return false }
                let destination = source + offset
                guard (0..<self.timerModel.count).contains(destination),
                      self.timerModel.moveGroup(from: source, before: offset > 0 ? destination + 1 : destination) else { return false }
                self.updateSnapshot(reloadingData: true)
                self.watchDelegate?.updateSettings()
                if let path = self.timerModel.selectedTimer?.indexPath, let collectionView = self.collectionView {
                    collectionView.scrollToItem(at: path, at: .centeredVertically, animated: false)
                    collectionView.layoutIfNeeded()
                    UIAccessibility.post(notification: .layoutChanged, argument: collectionView.cellForItem(at: path))
                }
                return true
            })
        }
        return actions
    }

    /* ############################################################## */
    /** Selects the first timer from the row background. */
    @objc func groupBackgroundTapped(_ inTapGesture: UITapGestureRecognizer) {
        guard let backgroundView = inTapGesture.view as? SectionBackgroundView,
              let collectionView = self.collectionView,
              let group = backgroundView.myGroup,
              let firstTimer = group.first, !firstTimer.isSelected,
              let indexPath = firstTimer.indexPath else { return }

        if group.isSelected {
            let lastTimerIndexPath = IndexPath(item: group.count - 1, section: indexPath.section)
            guard let lastTimerFrame = collectionView.layoutAttributesForItem(at: lastTimerIndexPath)?.frame,
                  inTapGesture.location(in: collectionView).x > lastTimerFrame.maxX else { return }
        }

        self.selectTimer(at: indexPath, in: collectionView, allowsEditing: false)
    }
}

/* ###################################################################################################################################### */
// MARK: Importing and exporting a single group
/* ###################################################################################################################################### */
extension RiValT_GroupEditor_ViewController {
    private typealias GroupFile = RiValT_TimerBackup.GroupFile

    /// Keeps Settings at the leading edge and offers both file actions beside it.
    private func configureGroupFileButton() {
        let configuration = UIImage.SymbolConfiguration(scale: .large).applying(UIImage.SymbolConfiguration(weight: .light))
        let image = UIImage(systemName: "arrow.up.arrow.down.square", withConfiguration: configuration)
        let button = UIBarButtonItem(image: image, style: .plain, target: self, action: #selector(groupFileButtonHit))
        button.tintColor = .accent
        button.accessibilityLabel = "SLUG-ACC-GROUP-FILES-LABEL".localizedVariant
        button.accessibilityHint = "SLUG-ACC-GROUP-FILES-HINT".localizedVariant
        navigationItem.leftBarButtonItems = [settingsBarButtonItem, button].compactMap { $0 }
    }

    @objc private func groupFileButtonHit(_ item: UIBarButtonItem) {
        impactHaptic()
        let controller = RiValT_GroupFile_Popover()
        controller.addAction(title: "SLUG-GROUP-EXPORT".localizedVariant, symbol: "square.and.arrow.up") { [weak self] in
            self?.exportSelectedGroup()
        }
        controller.addAction(title: "SLUG-GROUP-IMPORT".localizedVariant, symbol: "square.and.arrow.down") { [weak self] in
            self?.chooseGroupFile()
        }
        presentPopover(controller, from: item)
    }

    private func groupFilename(at index: Int, draggedAt date: Date? = nil) -> String {
        var name = String.localizedStringWithFormat("SLUG-GROUP-FILENAME".localizedVariant, index + 1)
        if let date {
            // Files can reject a second drop with the same name. Dragging skips the editable Save dialog.
            let format = Date.ISO8601FormatStyle(timeZone: .current).year().month().day()
                .time(includingFractionalSeconds: false).dateTimeSeparator(.space)
            let stamp = date.formatted(format)
            name += " " + stamp.replacingOccurrences(of: ":", with: ".")
        }
        return "\(name).\(GroupFile.fileExtension)"
    }

    private func exportSelectedGroup() {
        guard let group = timerModel.selectedGroup, let index = group.index else { return }
        do {
            try groupFilePicker.export(GroupFile(group).encoded(), as: groupFilename(at: index), from: self)
        } catch {
            showTimerFileMessage("SLUG-GROUP-EXPORT-FAILED".localizedVariant)
        }
    }

    private func chooseGroupFile() {
        groupFilePicker.chooseFile(.group, from: self)
    }

    /// Shows the newly selected timer after a group import or a full restore.
    func revealImportedTimer() {
        // A file can launch RVT before the first collection view layout. Let the normal
        // layout pass scroll once the new section and its items actually exist.
        _lastScrollPos = nil
        updateSnapshot(reloadingData: true)
        view.setNeedsLayout()
    }
}

/* ###################################################################################################################################### */
// MARK: Group swipe actions
/* ###################################################################################################################################### */
extension RiValT_GroupEditor_ViewController {
    private enum GroupAction: CaseIterable {
        case duplicate, delete

        var sign: CGFloat { self == .duplicate ? 1 : -1 }
        var color: UIColor { self == .duplicate ? .systemBlue : .systemRed }
        var symbol: String { self == .duplicate ? "plus.square.on.square" : "trash.fill" }
        var title: String {
            (self == .duplicate ? "SLUG-DUPLICATE-GROUP-BUTTON-TEXT" : "SLUG-DELETE-GROUP-BUTTON-TEXT").localizedVariant
        }
    }

    /// A button tap, a full swipe and a VoiceOver action all target the same group.
    @discardableResult
    private func performGroupAction(_ action: GroupAction, on group: TimerGroup) -> Bool {
        switch action {
        case .delete:
            return confirmGroupDeletion(of: group)
        case .duplicate:
            closeGroupSwipe()
            guard presentedViewController == nil, !isReorderingTimers, timerModel.duplicateGroup(group) else { return false }
            impactHaptic()
            updateSettings()
            updateSnapshot(reloadingData: true)
            if let path = timerModel.selectedTimer?.indexPath, let collectionView {
                collectionView.scrollToItem(at: path, at: [], animated: false)
                collectionView.layoutIfNeeded()
                UIAccessibility.post(notification: .layoutChanged, argument: collectionView.cellForItem(at: path))
            }
            return true
        }
    }

    /// Each row spans several collection cells and a decoration, so the action belongs to the section.
    private struct GroupSwipe {
        static let actionWidth = RiValT_BaseCollectionCell.itemSize.widthDimension.dimension
        let action: GroupAction
        let group: TimerGroup
        let section: Int
        let row: CGRect
        let overlay: UIControl
        let button: UIButton
        var distance: CGFloat = 0
        var reveal: CGFloat { min(distance, Self.actionWidth) }

        /// Make room for the action before sliding the timers away on a full swipe.
        func apply(to items: [any NSCollectionLayoutVisibleItem]) {
            let selected = group.isSelected
            let availableWidth = row.width - reveal - (selected ? SectionBackgroundView.endcapWidth : 0)
            let columns = group.count + (selected && !group.isFull ? 1 : 0)
            let scale = min(1, availableWidth / (CGFloat(columns) * Self.actionWidth))
            let leading = action == .duplicate ? reveal : 0
            let slide = action.sign * (distance - reveal)
            for item in items {
                if item.representedElementCategory == .cell {
                    let offset = leading + item.center.x * (scale - 1) + slide
                    item.transform = CGAffineTransform(translationX: offset, y: 0).scaledBy(x: scale, y: scale)
                } else {
                    item.transform = CGAffineTransform(translationX: slide, y: 0)
                }
            }
        }
    }

    /// Catalyst can report movement before the first trackpad velocity sample.
    private var swipeDirection: CGPoint {
        let velocity = _groupPan.velocity(in: collectionView)
        return velocity == .zero ? _groupPan.translation(in: collectionView) : velocity
    }

    @objc private func swipeGroup(_ pan: UIPanGestureRecognizer) {
        guard let collectionView else { return }
        if pan.state == .began {
            // UIKit resets translation when the pan wins. Keep the initial travel on short timer tiles.
            let point = pan.location(in: collectionView)
            let start = pan.numberOfTouches > 0 ? _swipeStart : point
            guard collectionView.bounds.inset(by: collectionView.adjustedContentInset).contains(start),
                  let section = (0..<timerModel.count).first(where: {
                      guard let row = groupFrame(at: $0) else { return false }
                      return start.y >= row.minY && start.y < row.maxY
                  }), let row = groupFrame(at: section) else {
                closeGroupSwipe()
                return
            }
            if _groupSwipe?.section != section {
                closeGroupSwipe()
                let action: GroupAction = swipeDirection.x > 0 ? .duplicate : .delete
                guard action == .duplicate || timerModel.count > 1 else { return }
                showGroupSwipe(action, for: section, row: row, in: collectionView)
            }
            // Reversing a swipe on an open row closes it without triggering the opposite action.
            guard let swipe = _groupSwipe else { return }
            let travel = pan.numberOfTouches > 0 ? point.x - start.x : pan.translation(in: collectionView).x
            pan.setTranslation(CGPoint(x: travel + swipe.action.sign * swipe.distance, y: 0), in: collectionView)
        }
        guard let swipe = _groupSwipe else { return }
        let distance = min(collectionView.bounds.width, max(0, swipe.action.sign * pan.translation(in: collectionView).x))
        switch pan.state {
        case .began, .changed:
            layoutGroupSwipe(distance)
        case .ended:
            let velocity = swipe.action.sign * pan.velocity(in: collectionView).x
            // Require deliberate travel even for a fast flick. A flick back cancels.
            let threshold = velocity > 300 ? GroupSwipe.actionWidth / 3 : GroupSwipe.actionWidth / 2
            if distance < threshold || velocity < -300 {
                closeGroupSwipe(animated: true)
            } else if distance >= min(collectionView.bounds.width * 0.6, 260) {
                performGroupAction(swipe.action, on: swipe.group)
            } else {
                UIView.animate(withDuration: 0.2) { self.layoutGroupSwipe(GroupSwipe.actionWidth) }
            }
        default:
            closeGroupSwipe()
        }
    }

    private func showGroupSwipe(_ action: GroupAction, for section: Int, row: CGRect, in collectionView: UICollectionView) {
        // Catch taps outside the action so closing a row can't also edit or start a timer.
        let overlay = UIControl(frame: collectionView.bounds)
        overlay.addAction(UIAction { [weak self] _ in self?.closeGroupSwipe(animated: true) }, for: .touchUpInside)
        let group = timerModel[section]
        let rowFrame = overlay.convert(row, from: collectionView)
        if !group.isSelected {
            let highlight = UIView(frame: rowFrame)
            highlight.isUserInteractionEnabled = false
            highlight.backgroundColor = action.color.withAlphaComponent(0.12)
            highlight.layer.cornerRadius = SectionBackgroundView.rowCornerRadius
            overlay.addSubview(highlight)
        }
        var configuration = UIButton.Configuration.filled()
        configuration.image = UIImage(systemName: action.symbol)
        configuration.baseBackgroundColor = action.color
        configuration.baseForegroundColor = .white
        configuration.cornerStyle = .fixed
        configuration.background.cornerRadius = SectionBackgroundView.rowCornerRadius
        let button = UIButton(configuration: configuration, primaryAction: UIAction { [weak self, weak group] _ in
            guard let group else { return }
            self?.performGroupAction(action, on: group)
        })
        button.accessibilityLabel = action.title
        overlay.addSubview(button)
        collectionView.addSubview(overlay)
        rowDoubleTapRecognizer?.isEnabled = false
        _groupSwipe = GroupSwipe(action: action, group: group, section: section, row: rowFrame, overlay: overlay, button: button)
    }

    private func layoutGroupSwipe(_ distance: CGFloat) {
        _groupSwipe?.distance = distance
        guard let swipe = _groupSwipe, let collectionView else { return }
        let width = max(distance, GroupSwipe.actionWidth)
        let x = swipe.action == .duplicate ? distance - width : swipe.overlay.bounds.maxX - distance
        swipe.button.frame = CGRect(x: x, y: swipe.row.minY, width: width, height: swipe.row.height).insetBy(dx: 3, dy: 2)
        collectionView.collectionViewLayout.invalidateLayout()
        collectionView.layoutIfNeeded()
    }

    private func closeGroupSwipe(animated: Bool = false) {
        guard let swipe = _groupSwipe else { return }
        UIView.animate(withDuration: animated ? 0.2 : 0) {
            self.layoutGroupSwipe(0)
        } completion: { _ in
            swipe.overlay.removeFromSuperview()
        }
        _groupSwipe = nil
        rowDoubleTapRecognizer?.isEnabled = true
    }
}

extension RiValT_GroupEditor_ViewController: UIGestureRecognizerDelegate {
    func gestureRecognizerShouldBegin(_ gestureRecognizer: UIGestureRecognizer) -> Bool {
        guard gestureRecognizer === _groupPan else { return true }
        guard let collectionView, !isReorderingTimers, !collectionView.hasActiveDrag,
              presentedViewController == nil else { return false }
        let direction = swipeDirection
        return abs(direction.x) > abs(direction.y) && (direction.x > 0 || timerModel.count > 1 || _groupSwipe != nil)
    }

    /// Consume holds even in the last group so releasing cannot trigger a single-timer deletion prompt.
    func gestureRecognizer(_ gestureRecognizer: UIGestureRecognizer, shouldReceive touch: UITouch) -> Bool {
        if gestureRecognizer === self._groupPan {
            guard touch.type != .indirectPointer else { return false }
            self._dragFeedback.prepareLift()
            self._swipeStart = touch.location(in: collectionView)
            return true
        }
        guard gestureRecognizer === _trashLongPress, let toolbar, let item = toolbarDeleteButton, item.isEnabled else { return false }
        return item.frame(in: toolbar)?.contains(touch.location(in: toolbar)) == true
    }
}

/* ###################################################################################################################################### */
// MARK: Moving a whole group
/* ###################################################################################################################################### */
extension RiValT_GroupEditor_ViewController: UIDragInteractionDelegate {
    /// Returns the layout rectangle of the group decoration at a section index.
    private func groupFrame(at section: Int) -> CGRect? {
        self.collectionView?.collectionViewLayout.layoutAttributesForDecorationView(
            ofKind: SectionBackgroundView.reuseIdentifier, at: IndexPath(item: 0, section: section)
        )?.frame
    }

    /// The space beside a group's timers is draggable even if this is the only group.
    func dragInteraction(_ interaction: UIDragInteraction, itemsForBeginning session: UIDragSession) -> [UIDragItem] {
        guard _groupSwipe == nil, let collectionView, let model = timerModel, !isReorderingTimers, !collectionView.hasActiveDrag else { return [] }
        let point = session.location(in: collectionView)
        if let path = collectionView.indexPathForItem(at: point), model.isValid(indexPath: path) { return [] }
        guard collectionView.bounds.inset(by: collectionView.adjustedContentInset).contains(point),
              let source = (0..<model.count).first(where: { groupFrame(at: $0)?.contains(point) == true }),
              let row = groupFrame(at: source), row.height > 0 else { return [] }

        // Give feedback at pickup, before sessionWillBegin waits for the row to move.
        _dragFeedback.lift()
        let group = model[source]
        if !group.isSelected {
            selectTimerForDrag(at: IndexPath(item: 0, section: source), in: collectionView)
        }
        let frame = CGRect(x: collectionView.bounds.minX, y: row.minY, width: collectionView.bounds.width, height: row.height)
        session.localContext = GroupDrag(group: group, source: source, frame: frame, grabOffsetY: frame.midY - point.y)
        let provider = GroupFile(group).itemProvider(named: groupFilename(at: source, draggedAt: .now))
        return [UIDragItem(itemProvider: provider)]
    }

    /// Lift the selected row as a single image with the original grab point.
    func dragInteraction(_ interaction: UIDragInteraction, previewForLifting item: UIDragItem, session: UIDragSession) -> UITargetedDragPreview? {
        guard let drag = session.localContext as? GroupDrag, let collectionView else { return nil }
        let frame = drag.frame
        let image = UIGraphicsImageRenderer(size: frame.size).image { context in
            context.cgContext.translateBy(x: -frame.minX, y: -frame.minY)
            collectionView.layer.render(in: context.cgContext)
        }
        let preview = UIImageView(image: image)
        let parameters = UIDragPreviewParameters()
        parameters.backgroundColor = .clear
        parameters.visiblePath = UIBezierPath(roundedRect: preview.bounds, cornerRadius: SectionBackgroundView.rowCornerRadius)
        let target = UIDragPreviewTarget(container: collectionView, center: CGPoint(x: frame.midX, y: frame.midY))
        return UITargetedDragPreview(view: preview, parameters: parameters, target: target)
    }

    func dragInteraction(_ interaction: UIDragInteraction, prefersFullSizePreviewsFor session: UIDragSession) -> Bool { true }

    func dragInteraction(_ interaction: UIDragInteraction, sessionWillBegin session: UIDragSession) {
        guard let drag = session.localContext as? GroupDrag else { return }
        _groupDrag = drag
    }

    /// Only the collection view's local drop handler commits a move. Copies and cancellations keep the source.
    func dragInteraction(_ interaction: UIDragInteraction, session: UIDragSession, didEndWith operation: UIDropOperation) {
        finishGroupDrag(commit: false)
    }

    /// Shift intervening rows when the preview crosses a row boundary. The Add Group row is excluded.
    private func updateGroupDragPosition(at point: CGPoint?) {
        guard let drag = _groupDrag, let collectionView else { return }
        let destination = point.map { location in
            let offset = (location.y + drag.grabOffsetY - drag.frame.midY) / drag.frame.height
            return min(timerModel.count - 1, max(0, drag.source + Int(offset.rounded())))
        }
        guard destination != drag.destination else { return }
        _groupDrag?.destination = destination
        collectionView.collectionViewLayout.invalidateLayout()
        if destination != nil, drag.destination != nil { selectionHaptic() }
    }

    private func finishGroupDrag(commit: Bool) {
        guard let drag = _groupDrag else { return }
        _groupDrag = nil
        if commit, let destination = drag.destination, drag.group.index == drag.source {
            let boundary = destination > drag.source ? destination + 1 : destination
            if timerModel.moveGroup(from: drag.source, before: boundary) {
                updateSnapshot()
            }
        }
        updateSettings()
        createLayout()
        collectionView?.reloadData()
        view.setNeedsLayout()
        _dragFeedback.end()
    }
}

/* ###################################################################################################################################### */
// MARK: UICollectionViewDragDelegate Conformance
/* ###################################################################################################################################### */
extension RiValT_GroupEditor_ViewController: UICollectionViewDragDelegate {
    /// Hides the cell after UIKit has captured and lifted its preview.
    func collectionView(_ inCollectionView: UICollectionView, dragSessionWillBegin inSession: UIDragSession) {
        guard self._timerDragSession === inSession,
              let source = inSession.localContext as? TimerDragSource else { return }
        self._liftedTimerIndexPath = source.indexPath
    }

    /// Clears the timer drop preview and provides feedback when the drag session ends.
    func collectionView(_ inCollectionView: UICollectionView, dragSessionDidEnd inSession: UIDragSession) {
        guard self._timerDragSession === inSession else { return }
        self._liftedTimerIndexPath = nil
        self.setInsertionPreview(nil)
        self.updateDropPosition(nil)
        self._timerDragSession = nil
        self._lastDropPosition = nil
        if !inCollectionView.hasActiveDrop {
            self.updateSnapshot(reloadingData: true)
            self.view.setNeedsLayout()
        }
        self.updateSettings()
        self._dragFeedback.end()
    }

    /* ############################################################## */
    /**
     Called when a drag starts.
     
     This allows us to configure the "drag preview."
     
     - parameter inCollectionView: The collection view.
     - parameter inIndexPath: The index path of the item being dragged.
     
     - returns: The drag parameters, or nil, if the item can't be dragged.
     */
    func collectionView(_ inCollectionView: UICollectionView,
                        dragPreviewParametersForItemAt inIndexPath: IndexPath) -> UIDragPreviewParameters? {
        if let cell = inCollectionView.cellForItem(at: inIndexPath) {
            let parameters = UIDragPreviewParameters()
            parameters.backgroundColor = .clear
            parameters.visiblePath = UIBezierPath(roundedRect: cell.bounds, cornerRadius: cell.contentView.cornerRadius)
            parameters.shadowPath = UIBezierPath(roundedRect: cell.bounds, cornerRadius: cell.contentView.cornerRadius)
            return parameters
        }
        
        return nil
    }

    /* ############################################################## */
    /**
     Called when a drag starts.
     
     If the item can't be dragged (the "add" items, or the timer, if there is only one), then an empty array is returned.

     - parameter inCollectionView: The collection view.
     - parameter inSession: The session for the drag.
     - parameter inIndexPath: The index path of the item being dragged.
     
     - returns: The wrapper item for the drag.
     */
    func collectionView(_ inCollectionView: UICollectionView,
                        itemsForBeginning inSession: UIDragSession,
                        at inIndexPath: IndexPath
    ) -> [UIDragItem] {
        let firstColumn = IndexPath(item: 0, section: inIndexPath.section)
        guard self._groupSwipe == nil, self._groupDrag == nil, self._timerDragSession == nil, 1 < self.timerModel.allTimers.count,
              let timer = self.timerModel.getTimer(at: inIndexPath),
              let firstColumnCenter = inCollectionView.layoutAttributesForItem(at: firstColumn)?.center.x
        else { return [] }
        self._dragFeedback.lift()
        let columnWidth = RiValT_BaseCollectionCell.itemSize.widthDimension.dimension
        let spacing = inCollectionView.effectiveUserInterfaceLayoutDirection == .rightToLeft ? -columnWidth : columnWidth
        self._timerDragSession = inSession
        self._lastDropPosition = .timer(inIndexPath)
        inSession.localContext = TimerDragSource(indexPath: inIndexPath, firstColumnCenter: firstColumnCenter, columnSpacing: spacing)
        self.selectTimerForDrag(at: inIndexPath, in: inCollectionView)
        let provider = NSItemProvider(object: timer.id.uuidString as NSString)
        let dragItem = UIDragItem(itemProvider: provider)
        dragItem.localObject = timer

        return [dragItem]
    }
}

/* ###################################################################################################################################### */
// MARK: UICollectionViewDropDelegate Conformance
/* ###################################################################################################################################### */
extension RiValT_GroupEditor_ViewController: UICollectionViewDropDelegate {
    /// Only local timer and group drags can change the matrix. External files go through the window's importer.
    func collectionView(_ inCollectionView: UICollectionView, canHandle inSession: UIDropSession) -> Bool {
        guard let dragSession = inSession.localDragSession else { return false }
        return _timerDragSession === dragSession || dragSession.localContext is GroupDrag
    }

    /// Clears the proposed insertion when a timer leaves the drop area.
    func collectionView(_ inCollectionView: UICollectionView, dropSessionDidExit inSession: UIDropSession) {
        if inSession.localDragSession?.localContext is GroupDrag {
            updateGroupDragPosition(at: nil)
            return
        }
        self.setInsertionPreview(nil)
        self.updateDropPosition(nil)
    }

    /// Refreshes the cells when the timer drop animation ends.
    func collectionView(_ inCollectionView: UICollectionView, dropSessionDidEnd inSession: UIDropSession) {
        guard !(inSession.localDragSession?.localContext is GroupDrag) else { return }
        // Refresh selection once UIKit has finished animating the drop.
        if self._timerDragSession == nil {
            self.updateSnapshot(reloadingData: true)
            self.view.setNeedsLayout()
        }
    }

    /* ############################################################## */
    /**
     Called to vet the current drag state.
     
     - parameter inCollectionView: The collection view.
     - parameter inSession: The session for the drag.
     
     - returns: the disposition proposal for the drag.
     */
    func collectionView(_ inCollectionView: UICollectionView,
                        dropSessionDidUpdate inSession: UIDropSession,
                        withDestinationIndexPath _: IndexPath?
    ) -> UICollectionViewDropProposal {
        if inSession.localDragSession?.localContext is GroupDrag, _groupDrag != nil {
            updateGroupDragPosition(at: inSession.location(in: inCollectionView))
            return UICollectionViewDropProposal(operation: .move, intent: .unspecified)
        }
        guard let source = inSession.localDragSession?.localContext as? TimerDragSource,
              let timer = inSession.items.first?.localObject as? Timer,
              self.timerModel.getTimer(at: source.indexPath) === timer
        else {
            self.setInsertionPreview(nil)
            self.updateDropPosition(nil)
            return UICollectionViewDropProposal(operation: .cancel)
        }
        let location = inSession.location(in: inCollectionView)
        let insertion = self.insertionSection(at: location, source: source.indexPath)
        let position = insertion.map(DropPosition.newGroup) ?? self.timerDropPosition(at: location, from: source)
        self.updateDropPosition(position)
        // A native insertion gap changes UIKit's own hit target. The editor lays out the preview for this position.
        return UICollectionViewDropProposal(operation: position == nil ? .cancel : .move, intent: .unspecified)
    }

    /* ############################################################## */
    /**
     Called when the drag ends, with a plop.
     
     - parameter inCollectionView: The collection view.
     - parameter inCoordinator: The drop coordinator.
     */
    func collectionView(_ inCollectionView: UICollectionView,
                        performDropWith inCoordinator: UICollectionViewDropCoordinator
    ) {
        if inCoordinator.session.localDragSession?.localContext is GroupDrag {
            guard let drag = _groupDrag, let destination = drag.destination, let item = inCoordinator.items.first else { return }
            let center = CGPoint(x: drag.frame.midX, y: drag.frame.midY + CGFloat(destination - drag.source) * drag.frame.height)
            inCoordinator.drop(item.dragItem, to: UIDragPreviewTarget(container: inCollectionView, center: center))
            finishGroupDrag(commit: true)
            return
        }
        guard let position = self._dropPosition,
              let source = (inCoordinator.session.localDragSession?.localContext as? TimerDragSource)?.indexPath,
              let item = inCoordinator.items.first, let timer = item.dragItem.localObject as? Timer,
              self.timerModel.getTimer(at: source) === timer
        else { return }

        self._insertionPreviewTask?.cancel()
        self._insertionPreviewTask = nil
        self._dropPosition = nil
        self.setInsertionPreview(nil)
        inCollectionView.collectionViewLayout.invalidateLayout()
        switch position {
        case .newGroup(let section):
            guard (1..<self.timerModel.count).contains(section) else { return }
            self.timerModel.moveTimerToNewGroup(from: source, before: section)
        case .timer(let destination):
            guard source != destination, self.timerModel.canInsertTimer(at: destination, from: source) else { return }
            self.timerModel.moveTimer(from: source, to: destination)
        }
        // The source path may now belong to another timer in the new snapshot.
        self._liftedTimerIndexPath = nil
        self.updateSnapshot()
        if let destination = timer.indexPath {
            inCollectionView.layoutIfNeeded()
            inCoordinator.drop(item.dragItem, toItemAt: destination)
        }
    }
}

/* ###################################################################################################################################### */
// MARK: UICollectionViewDelegate Conformance
/* ###################################################################################################################################### */
extension RiValT_GroupEditor_ViewController: UICollectionViewDelegate {
    /* ############################################################## */
    /**
     Called when an item in the collection view is tapped.
     
     - parameter inCollectionView: The collection view.
     - parameter inIndexPath: The index path of the item being tapped.
     */
    func collectionView(_ inCollectionView: UICollectionView,
                        didSelectItemAt inIndexPath: IndexPath
    ) {
        self.selectTimer(at: inIndexPath, in: inCollectionView, allowsEditing: true)
    }

    /// Whether the local user is moving a timer or group in the editor.
    var isReorderingTimers: Bool { _groupDrag != nil || _timerDragSession != nil || collectionView?.hasActiveDrop == true }

    /// Selects the Watch's group through the same path as a tap on a row background.
    func selectGroup(firstTimer: Timer) -> Bool {
        guard !isReorderingTimers, let collectionView, let path = firstTimer.indexPath else { return false }
        collectionView.scrollToItem(at: path, at: [], animated: false)
        selectTimer(at: path, in: collectionView, allowsEditing: false)
        return firstTimer.isSelected
    }

    /// Applies a timer selection and optionally opens the editor for a direct timer tap.
    private func selectTimer(at inIndexPath: IndexPath, in inCollectionView: UICollectionView, allowsEditing: Bool) {
        guard self._groupDrag == nil, (0..<self.timerModel.count).contains(inIndexPath.section) else { return }
        let group = self.timerModel[inIndexPath.section]
        let groupWasSelected = group.isSelected
        let timerAtIndexPath = self.timerModel.getTimer(at: inIndexPath)
        // The hidden add slot in an unselected row acts as part of the row background.
        guard let timer = timerAtIndexPath ?? (groupWasSelected ? nil : group.first) else { return }

        if !groupWasSelected {
            // Discard any tap already in progress. Starting this row takes two fresh taps.
            self.rowDoubleTapRecognizer?.isEnabled = false
            self.rowDoubleTapRecognizer?.isEnabled = true
        }
        timer.isSelected = true

        self._lastScrollPos = inCollectionView.contentOffset
        self.impactHaptic()
        self.updateSettings()
        self.updateSnapshot(reloadingData: true)

        if allowsEditing, timerAtIndexPath != nil, RiValT_Settings().oneTapEditing {
            self.goEditYourself()
        }
    }
    
    /* ############################################################## */
    /**
     Called when the collection view has been rebuilt, and we need to check the scroll position.
     
     We use this to reset the offset.
     
     - parameter inCollectionView: The collection view.
     - parameter inOffset: The current offset.
     */
    func collectionView(_ inCollectionView: UICollectionView, targetContentOffsetForProposedContentOffset inOffset: CGPoint) -> CGPoint {
        guard let lastScrollPos = self._lastScrollPos else { return inOffset }
        inCollectionView.setContentOffset(lastScrollPos, animated: false)
        return lastScrollPos
    }
}

/* ###################################################################################################################################### */
// MARK: UIScrollViewDelegate Conformance
/* ###################################################################################################################################### */
/**
 The reason for this extension, is simply to prevent the collection view from scrolling horizontally.
 
 We define the area to be wider than the display, in order to prevent vertical "reflowing," when we get to 3 items, and another item is dragged in,
 but we don't want the user to be able to scroll out of the display.
 */
extension RiValT_GroupEditor_ViewController: UIScrollViewDelegate {
    /* ############################################################## */
    /**
     Called when a scroll begins.
     
     - parameter inScrollView: The collection view (as a scroll view).
     */
    func scrollViewWillBeginDragging(_ inScrollView: UIScrollView) {
        self.closeGroupSwipe()
        self._initialContentOffset = inScrollView.contentOffset
    }
    
    /* ############################################################## */
    /**
     Called when a scroll actually happens.
     
     - parameter inScrollView: The collection view (as a scroll view).
     */
    func scrollViewDidScroll(_ inScrollView: UIScrollView) {
        inScrollView.contentOffset.x = self._initialContentOffset.x
        self._lastScrollPos = inScrollView.contentOffset
        self.updateScrollEdgeBlurVisibility()
    }
}
