/*
 © Copyright 2018-2026, The Great Rift Valley Software Company. All rights reserved.

 This code is proprietary code, and is not licensed for reuse.
 It is NOT to be reused or combined into any application,
 unless done so, specifically under written license from The Great Rift Valley Software Company.

 The Great Rift Valley Software Company: https://riftvalleysoftware.com
 */

import UIKit
import UniformTypeIdentifiers
import RVS_Generic_Swift_Toolbox

extension UIViewController {
    /// The running display and the editors share a navigation stack and the same timer model.
    private var importEditor: RiValT_GroupEditor_ViewController? {
        navigationController?.viewControllers.first as? RiValT_GroupEditor_ViewController
    }

    /// Presents a localized transfer status or error with a single dismissal action.
    func showTimerFileMessage(_ title: String) {
        let alert = UIAlertController(title: title, message: nil, preferredStyle: .alert)
        alert.addAction(UIAlertAction(title: "SLUG-OK-BUTTON-TEXT".localizedVariant, style: .default))
        present(alert, animated: true)
    }

    /// The picker and system file-open events share the same validation and confirmation UI.
    func presentTimerFile(_ file: RiValT_TimerFile) {
        switch file {
        case .group(.success(let group)):
            confirmGroupImport(group)
        case .backup(.success(let backup)):
            confirmRestore(backup)
        case .group(.failure(RiValT_TimerBackup.BackupError.unsupportedVersion)):
            showTimerFileMessage("SLUG-GROUP-UNSUPPORTED".localizedVariant)
        case .backup(.failure(RiValT_TimerBackup.BackupError.unsupportedVersion)):
            showTimerFileMessage("SLUG-BACKUP-UNSUPPORTED".localizedVariant)
        case .group(.failure):
            showTimerFileMessage("SLUG-GROUP-INVALID".localizedVariant)
        case .backup(.failure):
            showTimerFileMessage("SLUG-BACKUP-INVALID".localizedVariant)
        }
    }

    /// Only leave an editor or stop a running display once the user commits a valid import.
    private func revealImportedTimers() -> UIViewController {
        guard let editor = importEditor else { return self }
        RiValT_Settings.ephemeralFirstTime = false
        navigationController?.popToRootViewController(animated: false)
        editor.revealImportedTimer()
        editor.watchDelegate?.publishSnapshot()
        return editor
    }

    /// Previews the presets in order and names the group that would be overwritten.
    private func confirmGroupImport(_ file: RiValT_TimerBackup.GroupFile) {
        let durations = file.durations.map { Duration.seconds($0).formatted(.units(allowed: [.hours, .minutes, .seconds], width: .narrow)) }
        let alert = UIAlertController(title: "SLUG-GROUP-IMPORT-TITLE".localizedVariant, message: durations.joined(separator: " → "), preferredStyle: .alert)
        alert.addAction(UIAlertAction(title: "SLUG-GROUP-APPEND".localizedVariant, style: .default) { [weak self] _ in
            self?.importGroup(file, replacing: nil)
        })
        if let group = importEditor?.timerModel.selectedGroup, let index = group.index {
            let replace = String.localizedStringWithFormat("SLUG-GROUP-REPLACE".localizedVariant, index + 1)
            alert.addAction(UIAlertAction(title: replace, style: .destructive) { [weak self] _ in
                self?.importGroup(file, replacing: group)
            })
        }
        alert.addAction(UIAlertAction(title: "SLUG-CANCEL-BUTTON-TEXT".localizedVariant, style: .cancel))
        present(alert, animated: true)
    }

    private func importGroup(_ file: RiValT_TimerBackup.GroupFile, replacing group: TimerGroup?) {
        guard let timerModel = importEditor?.timerModel else { return }
        do {
            try timerModel.importGroup(file, replacing: group) { records in
                let settings = RiValT_Settings()
                settings.timerModel = records
                if let error = settings.lastError { throw error }
            }
            _ = revealImportedTimers()
        } catch {
            showTimerFileMessage("SLUG-GROUP-IMPORT-FAILED".localizedVariant)
        }
    }

    /// Shows how many presets and groups will replace the current setup and asks for confirmation.
    private func confirmRestore(_ backup: RiValT_TimerBackup) {
        var message = String(format: "SLUG-BACKUP-RESTORE-CONFIRMATION".localizedVariant, locale: .current,
                             backup.timerCount, backup.groupCount)
        if let current = RiValT_Settings.watchRemoteEnabled, let enabled = backup.preferences.watchRemoteEnabled, current != enabled {
            let key = enabled ? "SLUG-BACKUP-REMOTE-ON" : "SLUG-BACKUP-REMOTE-OFF"
            message += "\n\n" + key.localizedVariant
        }
        let alert = UIAlertController(title: "SLUG-BACKUP-RESTORE-TITLE".localizedVariant, message: message, preferredStyle: .alert)
        alert.addAction(UIAlertAction(title: "SLUG-CANCEL-BUTTON-TEXT".localizedVariant, style: .cancel))
        alert.addAction(UIAlertAction(title: "SLUG-BACKUP-RESTORE-ACTION".localizedVariant, style: .destructive) { [weak self] _ in
            self?.restoreTimerBackup(backup)
        })
        present(alert, animated: true)
    }

    /// Applies the confirmed backup, refreshes Watch state, and reports the result.
    private func restoreTimerBackup(_ backup: RiValT_TimerBackup) {
        guard let timerModel = importEditor?.timerModel else { return }
        do {
            try RiValT_Settings().restoreTimerBackup(backup, into: timerModel)
            let presenter: UIViewController
            if self is RiValT_About_ViewController {
                importEditor?.watchDelegate?.publishSnapshot()
                presenter = self
            } else {
                presenter = revealImportedTimers()
            }
            presenter.showTimerFileMessage("SLUG-BACKUP-RESTORED".localizedVariant)
        } catch {
            showTimerFileMessage("SLUG-BACKUP-RESTORE-FAILED".localizedVariant)
        }
    }
}

/// Presents the system file picker for both whole backups and individual timer groups.
@MainActor
final class RiValT_TimerFilePicker: NSObject, UIDocumentPickerDelegate, UIAdaptivePresentationControllerDelegate {
    private var exportDirectory: URL?
    private var onImport: ((URL) -> Void)?

    /// Keeps the source file available until the picker has copied it or the user cancels.
    func export(_ data: Data, as filename: String, from presenter: UIViewController) throws {
        let directory = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString, isDirectory: true)
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: false)
        exportDirectory = directory
        do {
            let file = directory.appendingPathComponent(filename)
            try data.write(to: file, options: .atomic)
            show(UIDocumentPickerViewController(forExporting: [file], asCopy: true), from: presenter)
        } catch {
            reset()
            throw error
        }
    }

    /// Requests a local copy, then uses the same import path as Files and Finder.
    func chooseFile(_ kind: RiValT_TimerFile.Kind, from presenter: UIViewController) {
        let scene = presenter.viewIfLoaded?.window?.windowScene?.delegate as? RiValT_SceneDelegate
        onImport = { [weak scene] file in
            scene?.openTimerFile(file, kind: kind, isPickerCopy: true)
        }
        let type = UTType(exportedAs: kind.typeIdentifier, conformingTo: .data)
        show(UIDocumentPickerViewController(forOpeningContentTypes: [type], asCopy: true), from: presenter)
    }

    private func show(_ picker: UIDocumentPickerViewController, from presenter: UIViewController) {
        picker.delegate = self
        picker.presentationController?.delegate = self
        presenter.present(picker, animated: true)
    }

    private func reset() {
        if let exportDirectory {
            try? FileManager.default.removeItem(at: exportDirectory)
            self.exportDirectory = nil
        }
        onImport = nil
    }

    func documentPickerWasCancelled(_ controller: UIDocumentPickerViewController) {
        reset()
    }

    func presentationControllerDidDismiss(_ presentationController: UIPresentationController) {
        reset()
    }

    /// Waits for the picker to close so the caller can present a confirmation or error.
    func documentPicker(_ controller: UIDocumentPickerViewController, didPickDocumentsAt urls: [URL]) {
        let completion = onImport
        reset()
        guard let completion, let file = urls.first else { return }
        if controller.isBeingDismissed, let transition = controller.transitionCoordinator {
            transition.animate(alongsideTransition: nil) { _ in completion(file) }
        } else if controller.presentingViewController != nil {
            controller.dismiss(animated: true) { completion(file) }
        } else {
            completion(file)
        }
    }
}
