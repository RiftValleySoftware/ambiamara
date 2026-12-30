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
// MARK: - The Main View Controller for the "About" screen -
/* ###################################################################################################################################### */
/**
 This is the main view controller for the "About This App" screen (accessed from the global settings popover).
 */
class RiValT_About_ViewController: RiValT_Base_ViewController {
    /* ################################################################## */
    /**
     The app icon is displayed here.
     */
    @IBOutlet weak var appIconImageView: UIImageView?
    
    /* ################################################################## */
    /**
     This is the main about text.
     */
    @IBOutlet weak var aboutText: UITextView?

    /* ################################################################## */
    /**
     Shows the two RVT guide links above the description so they stay easy to find on a small screen.
     */
    @IBOutlet private weak var guideLinks: UIStackView?

    /// The stack that holds the privacy link, divider, backup help text, and actions.
    @IBOutlet private weak var backupActions: UIStackView?

    /// The two backup buttons, arranged to fit their localized titles.
    private weak var backupButtons: UIStackView?

    private let filePicker = RiValT_TimerFilePicker()
}

/* ###################################################################################################################################### */
// MARK: Base Class Overrides
/* ###################################################################################################################################### */
extension RiValT_About_ViewController {
    /* ############################################################## */
    /**
     Called when the view hierarchy has loaded.
     */
    override func viewDidLoad() {
        super.viewDidLoad()
        configureAboutText()
        if let image = Bundle.main.appIcon {
            appIconImageView?.image = image
        } else {
            appIconImageView?.isHidden = true
        }
        navigationItem.title = String(format: "SLUG-NAME-VERSION-FORMAT".localizedVariant, Bundle.main.appDisplayName, Bundle.main.appVersionString, Bundle.main.appVersionBuildString)
        let settingsButton = UIBarButtonItem(image: UIImage(systemName: "gear"),
                                             style: .plain,
                                             target: self,
                                             action: #selector(openSettings))
        settingsButton.tintColor = .accent
        settingsButton.accessibilityLabel = "SLUG-ACC-ABOUT-SETTINGS-LABEL".localizedVariant
        settingsButton.accessibilityHint = "SLUG-ACC-ABOUT-SETTINGS-HINT".localizedVariant
        navigationItem.rightBarButtonItem = settingsButton
        configureAboutActions()
        registerForTraitChanges([UITraitPreferredContentSizeCategory.self]) { (controller: RiValT_About_ViewController, _) in
            controller.view.setNeedsLayout()
        }
    }

    /* ################################################################## */
    /**
     Shares a row between the guide links in regular-width layouts. Compact layouts and accessibility
     text sizes give each link its own row so the localized labels can grow independently.
     */
    override func viewDidLayoutSubviews() {
        super.viewDidLayoutSubviews()
        if let guideLinks {
            // The scroll view can still have its previous width during rotation.
            let sideBySide = traitCollection.horizontalSizeClass == .regular && !traitCollection.preferredContentSizeCategory.isAccessibilityCategory
            let axis: NSLayoutConstraint.Axis = sideBySide ? .horizontal : .vertical
            if guideLinks.axis != axis {
                guideLinks.axis = axis
                guideLinks.distribution = sideBySide ? .fillEqually : .fill
            }
        }
        updateBackupButtonLayout()
    }

    /// Rechecks the row after UIKit finishes applying the initial text size to the buttons.
    override func viewDidAppear(_ animated: Bool) {
        super.viewDidAppear(animated)
        updateBackupButtonLayout()
    }

    /// Formats the About text and appends an accessible link to the RVT website.
    private func configureAboutText() {
        guard let aboutText else { return }
        let font = aboutText.font ?? .preferredFont(forTextStyle: .body)
        let text = NSMutableAttributedString(string: aboutText.text + "\n\n", attributes: [.font: font, .foregroundColor: UIColor.label])
        let website = NSAttributedString(string: "SLUG-ABOUT-WEBSITE-LINK".localizedVariant,
                                         attributes: [.font: font, .link: "https://riftvalleysoftware.com/the-rift-valley-timer/"])
        text.append(website)
        aboutText.attributedText = text
        aboutText.accessibilityValue = text.string
    }

    /// Opens the system Settings page for RVT.
    @objc private func openSettings() {
        guard let url = URL(string: UIApplication.openSettingsURLString) else { return }
        UIApplication.shared.open(url)
    }
}

extension RiValT_About_ViewController {
    /* ################################################################## */
    /**
     Adds a full-width link to a public RVT guide. The subtitle explains what the page offers before the browser opens.

     - parameters:
       - title: The localized link name shown on the button and announced by VoiceOver.
       - subtitle: A localized description of the destination.
       - symbol: The SF Symbol that identifies the resource.
       - color: The system tint corresponding to the link on the RVT website.
       - destination: The permanent web address of the index, independent of its current entries.
     */
    private func addGuideLink(_ title: String,
                              subtitle: String,
                              symbol: String,
                              color: UIColor,
                              destination: String) {
        guard let url = URL(string: destination) else { return }

        var configuration = UIButton.Configuration.tinted()
        configuration.baseBackgroundColor = color
        configuration.baseForegroundColor = .label
        configuration.cornerStyle = .medium
        configuration.image = UIImage(systemName: symbol)
        // Keep the icon compact so the text has room to grow at accessibility sizes.
        configuration.preferredSymbolConfigurationForImage = UIImage.SymbolConfiguration(pointSize: 20)
        configuration.imagePadding = 12
        configuration.title = title
        configuration.subtitle = subtitle
        configuration.titleAlignment = .leading
        configuration.titleLineBreakMode = .byWordWrapping
        configuration.subtitleLineBreakMode = .byWordWrapping

        let link = UIButton(configuration: configuration, primaryAction: UIAction { _ in
            UIApplication.shared.open(url)
        })
        link.contentHorizontalAlignment = .leading
        link.accessibilityTraits = .link
        link.accessibilityLabel = title
        link.accessibilityHint = subtitle
        link.heightAnchor.constraint(greaterThanOrEqualToConstant: 44).isActive = true
        guideLinks?.addArrangedSubview(link)
    }

    /* ################################################################## */
    /**
     Places the guide links above the About text and the privacy and backup actions below it.
     */
    private func configureAboutActions() {
        addGuideLink("SLUG-ABOUT-RECIPES".localizedVariant,
                     subtitle: "SLUG-ABOUT-RECIPES-DETAIL".localizedVariant,
                     symbol: "book",
                     color: .systemBlue,
                     destination: "https://riftvalleysoftware.com/rvt-recipes/")
        addGuideLink("SLUG-ABOUT-PRESETS".localizedVariant,
                     subtitle: "SLUG-ABOUT-PRESETS-DETAIL".localizedVariant,
                     symbol: "tray.and.arrow.down",
                     color: .systemMint,
                     destination: "https://riftvalleysoftware.com/rvt-presets/")

        guard let backupActions else { return }

        if let policyURL = URL(string: "https://riftvalleysoftware.com/privacy-policies/standalone-app-privacy-policy/") {
            var configuration = UIButton.Configuration.plain()
            configuration.title = "SLUG-ABOUT-PRIVACY-POLICY".localizedVariant
            configuration.titleLineBreakMode = .byWordWrapping
            configuration.contentInsets.leading = aboutText?.textContainer.lineFragmentPadding ?? 0
            let privacyLink = UIButton(configuration: configuration, primaryAction: UIAction { _ in
                UIApplication.shared.open(policyURL)
            })
            privacyLink.contentHorizontalAlignment = .leading
            privacyLink.accessibilityTraits = .link
            privacyLink.heightAnchor.constraint(greaterThanOrEqualToConstant: 44).isActive = true
            backupActions.addArrangedSubview(privacyLink)
        }

        let divider = UIView()
        divider.backgroundColor = .separator
        divider.heightAnchor.constraint(equalToConstant: 1).isActive = true

        let hint = UILabel()
        hint.text = "SLUG-BACKUP-FILES-HINT".localizedVariant
        hint.font = .preferredFont(forTextStyle: .footnote)
        hint.adjustsFontForContentSizeCategory = true
        hint.textColor = .label
        hint.textAlignment = .center
        hint.numberOfLines = 0

        let restore = backupButton("SLUG-BACKUP-RESTORE".localizedVariant,
                                   symbol: "square.and.arrow.down",
                                   accessibilityHint: "SLUG-ACC-BACKUP-RESTORE-HINT".localizedVariant) { [weak self] _ in
            self?.chooseTimerBackup()
        }
        let export = backupButton("SLUG-BACKUP-EXPORT".localizedVariant,
                                  symbol: "square.and.arrow.up",
                                  accessibilityHint: "SLUG-ACC-BACKUP-EXPORT-HINT".localizedVariant) { [weak self] _ in
            self?.exportTimerBackup()
        }
        let buttons = UIStackView(arrangedSubviews: [restore, export])
        buttons.axis = .horizontal
        buttons.distribution = .fillEqually
        buttons.spacing = 8

        backupActions.addArrangedSubview(divider)
        backupActions.addArrangedSubview(hint)
        backupActions.addArrangedSubview(buttons)
        backupButtons = buttons
    }

    /// Gives the actions full width when two columns cannot fit the localized titles.
    private func updateBackupButtonLayout() {
        guard let backupButtons, backupButtons.bounds.width > 0 else { return }

        let columnWidth = (backupButtons.bounds.width - backupButtons.spacing) / 2
        let buttonTraits = backupButtons.traitCollection
        let titleFont = UIFont.preferredFont(forTextStyle: .body, compatibleWith: buttonTraits)
        let titleScale: CGFloat = buttonTraits.preferredContentSizeCategory <= .large ? 0.7 : 1
        let fitsInRow = backupButtons.arrangedSubviews.allSatisfy { view in
            guard let button = view as? UIButton, let label = button.titleLabel,
                  let title = button.configuration?.title else { return false }
            // The label can still have its default font during the first layout pass.
            let titleWidth = (title as NSString).size(withAttributes: [.font: titleFont]).width
            let otherWidth = max(0, button.intrinsicContentSize.width - label.intrinsicContentSize.width)
            return ceil(otherWidth + titleWidth * titleScale) <= columnWidth
        }
        let axis: NSLayoutConstraint.Axis = fitsInRow ? .horizontal : .vertical
        if backupButtons.axis != axis {
            backupButtons.axis = axis
        }
    }

    /// Creates a single-line backup button with a matching accessible name and a localized hint.
    private func backupButton(_ title: String,
                              symbol: String,
                              accessibilityHint: String,
                              handler: @escaping UIActionHandler) -> UIButton {
        var configuration = UIButton.Configuration.gray()
        configuration.baseForegroundColor = .accent
        configuration.title = title
        configuration.titleLineBreakMode = .byTruncatingTail
        configuration.titleAlignment = .center
        configuration.image = UIImage(systemName: symbol)
        configuration.imagePadding = 4
        configuration.contentInsets.leading = 4
        configuration.contentInsets.trailing = 4
        let button = UIButton(configuration: configuration, primaryAction: UIAction(handler: handler))
        button.titleLabel?.numberOfLines = 1
        button.titleLabel?.adjustsFontSizeToFitWidth = true
        button.titleLabel?.minimumScaleFactor = 0.35
        button.accessibilityLabel = title
        button.accessibilityHint = accessibilityHint
        button.heightAnchor.constraint(greaterThanOrEqualToConstant: 44).isActive = true
        return button
    }

    /// Writes a dated backup to a temporary folder and offers it to the document picker.
    private func exportTimerBackup() {
        do {
            let backup = try RiValT_Settings().timerBackup(for: timerModel)
            let day = backup.exportedAt.formatted(Date.ISO8601FormatStyle(timeZone: .current).year().month().day().dateSeparator(.dash))
            let filename = String(format: "SLUG-BACKUP-FILENAME".localizedVariant, day)
            try filePicker.export(backup.encoded(), as: "\(filename).\(RiValT_TimerBackup.fileExtension)", from: self)
        } catch {
            showTimerFileMessage("SLUG-BACKUP-EXPORT-FAILED".localizedVariant)
        }
    }

    /// Presents a document picker restricted to timer backup files.
    private func chooseTimerBackup() {
        filePicker.chooseFile(.backup, from: self)
    }
}
