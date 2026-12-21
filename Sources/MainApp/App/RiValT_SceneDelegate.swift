/*
 © Copyright 2018-2026, The Great Rift Valley Software Company. All rights reserved.
 
 This code is proprietary code, and is not licensed for reuse.
 It is NOT to be reused or combined into any application,
 unless done so, specifically under written license from The Great Rift Valley Software Company.
 
 The Great Rift Valley Software Company: https://riftvalleysoftware.com
 */

import UIKit

/* ###################################################################################################################################### */
// MARK: - Main Scene Delegate Class -
/* ###################################################################################################################################### */
/**
 This is the scene delegate for the main app.
 */
class RiValT_SceneDelegate: UIResponder, UIWindowSceneDelegate {
    /* ################################################################## */
    /**
     Accessor for this instance
     */
    static var sceneDelegateInstance: RiValT_SceneDelegate?
    
    /* ################################################################## */
    /**
     The required window property.
     */
    var window: UIWindow?

    /// Multiple files can arrive together from Finder. Each needs its own confirmation.
    private enum OpenRequest {
        case document(URL, RiValT_TimerFile.Kind, isPickerCopy: Bool)
        case dropped(RiValT_TimerFile)

        func read() async -> RiValT_TimerFile {
            switch self {
            case .dropped(let file):
                return file
            case .document(let url, let kind, let isPickerCopy):
                return await Task.detached(priority: .userInitiated) {
                    let file = kind.read(from: url)
                    // A URL supplied by Files or Finder always belongs to the user.
                    if isPickerCopy, !url.hasDirectoryPath {
                        let temporary = FileManager.default.temporaryDirectory.resolvingSymlinksInPath()
                        if url.resolvingSymlinksInPath().pathComponents.starts(with: temporary.pathComponents) {
                            try? FileManager.default.removeItem(at: url)
                        }
                    }
                    return file
                }.value
            }
        }
    }

    private var pendingFiles: [OpenRequest] = []
    private var importTask: Task<Void, Never>?

    /* ################################################################## */
    /**
     - parameter inScene: The scene we're connecting.
     - parameter willConnectTo: The session we're connecting to (ignored).
     - parameter options: Includes any documents that launched RVT.
     */
    func scene(_ inScene: UIScene, willConnectTo: UISceneSession, options: UIScene.ConnectionOptions) {
        Self.sceneDelegateInstance = self
        // Keep the same target as the navigation stack changes, including the full-screen timer and alarm.
        window?.addInteraction(UIDropInteraction(delegate: self))
        handleURLs(options.urlContexts)
    }
    
    /* ################################################################## */
    /// The remote can accept controls again when the timer's scene becomes active.
    func sceneDidBecomeActive(_ inScene: UIScene) {
        RiValT_BluetoothRemote.shared.timerSceneDidBecomeActive(inScene)
        RiValT_AppDelegate.appDelegateInstance?.watchDelegate.publishCurrentSnapshot()
        presentPendingFiles()
    }

    func sceneDidDisconnect(_ scene: UIScene) {
        RiValT_BluetoothRemote.shared.timerSceneDidDisconnect(scene)
        importTask?.cancel()
        importTask = nil
        pendingFiles.removeAll()
    }

    /* ################################################################## */
    /**
     Called when the app has been backgrounded.
     
     - parameter inScene: The scene that's entering the background (ignored).
     */
    func sceneDidEnterBackground(_ inScene: UIScene) {
        RiValT_Settings.ephemeralFirstTime = true
        RiValT_AppDelegate.appDelegateInstance?.watchDelegate.publishCurrentSnapshot()
    }

    /* ################################################################## */
    /**
     Handles files and custom URLs sent to an existing window.
     
     - parameter inScene: The scene that's entering the background (ignored).
     - parameter inURLContexts: The URL context.
     */
    func scene(_ inScene: UIScene, openURLContexts inURLContexts: Set<UIOpenURLContext>) {
        handleURLs(inURLContexts)
    }

    private func handleURLs(_ contexts: Set<UIOpenURLContext>) {
        for context in contexts {
            let url = context.url
            if let kind = RiValT_TimerFile.Kind(url: url) {
                openTimerFile(url, kind: kind)
            } else if url.scheme == "rivalt" {
                RiValT_AppDelegate.appDelegateInstance?.updateSettings()
            }
        }
    }

    func openTimerFile(_ url: URL, kind: RiValT_TimerFile.Kind, isPickerCopy: Bool = false) {
        enqueue(.document(url, kind, isPickerCopy: isPickerCopy))
    }

    private func enqueue(_ request: OpenRequest) {
        // A file launch takes precedence over automatically editing a lone timer.
        RiValT_Settings.ephemeralFirstTime = false
        pendingFiles.append(request)
        presentPendingFiles()
    }

    /// Files or Finder can retain focus during a drop onto a visible window.
    private var canPresentFile: Bool {
        guard let scene = window?.windowScene else { return false }
        if scene.activationState == .foregroundActive { return true }
        if case .dropped = pendingFiles.first { return scene.activationState == .foregroundInactive }
        return false
    }

    /// Coordinate provider reads off the main thread. Never dismiss a running timer or
    /// replace an existing confirmation just because a file was opened.
    private func presentPendingFiles() {
        guard !pendingFiles.isEmpty, importTask == nil, canPresentFile else { return }
        importTask = Task { [weak self] in
            while let request = self?.pendingFiles.first {
                let file = await request.read()
                while !Task.isCancelled, let self {
                    if let presenter = self.filePresenter {
                        self.pendingFiles.removeFirst()
                        presenter.presentTimerFile(file)
                        break
                    }
                    // Wait for navigation, an earlier alert, or a document sheet to finish.
                    try? await Task.sleep(for: .milliseconds(200))
                }
                if Task.isCancelled { return }
            }
            self?.importTask = nil
        }
    }

    private var filePresenter: UIViewController? {
        guard canPresentFile,
              let navigation = window?.rootViewController as? UINavigationController,
              navigation.transitionCoordinator == nil else { return nil }
        // Leave any alert above Settings in place until the user answers it.
        if let popover = navigation.presentedViewController as? RiValT_GroupEditor_Popover,
           popover.presentedViewController == nil, !popover.isBeingDismissed {
            popover.dismiss(animated: true)
            return nil
        }
        guard navigation.presentedViewController == nil, let top = navigation.topViewController,
              top.viewIfLoaded?.window != nil, top.presentedViewController == nil else { return nil }
        return top
    }

    /* ################################################################## */
    /**
     Called when the app is coming to the fore.
     
     - parameter inScene: The scene that's entering the foreground (ignored).
     */
    func sceneWillEnterForeground(_ inScene: UIScene) {
        RiValT_AppDelegate.appDelegateInstance?.updateSettings()
        RiValT_AppDelegate.appDelegateInstance?.groupEditorController?.checkForFastForward()
    }
}

// MARK: - Document drops

extension RiValT_SceneDelegate: UIDropInteractionDelegate {
    /// Keep local timer drags under the Group Editor's collection view delegate.
    func dropInteraction(_ interaction: UIDropInteraction, canHandle session: UIDropSession) -> Bool {
        session.localDragSession == nil && session.items.contains { RiValT_TimerFile.Drop($0.itemProvider) != nil }
    }

    func dropInteraction(_ interaction: UIDropInteraction, sessionDidUpdate session: UIDropSession) -> UIDropProposal {
        UIDropProposal(operation: .copy)
    }

    func dropInteraction(_ interaction: UIDropInteraction, performDrop session: UIDropSession) {
        for item in session.items {
            RiValT_TimerFile.Drop(item.itemProvider)?.load { [weak self] file in
                guard let file else { return }
                Task { @MainActor in self?.enqueue(.dropped(file)) }
            }
        }
    }
}
