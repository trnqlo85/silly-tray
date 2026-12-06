import AppKit
import SillyTrayCore
@preconcurrency import QuickLookUI

@MainActor
final class AppDelegate: NSObject, NSApplicationDelegate, NSWindowDelegate {
    private let settings = AppSettings()
    private let updateChecker = GitHubUpdateChecker(owner: "trnqlo85", repo: "silly-tray")
    private let hotKeyManager = GlobalHotKeyManager()

    private var statusItem: NSStatusItem!
    private var popover: NSPopover!
    private var floatingContainerVC: FloatingTrayContainerViewController!
    private var floatingPanel: FloatingTrayPanel!
    private var popoverViewController: PopoverViewController!
    private var folderWatcher: FolderWatcher?
    private var freshFileTracker = FreshFileTracker()
    private var hasFreshFiles = false
    private var activePresentation: WindowMode?
    private var eventMonitor: Any?
    private var resignActiveObserver: NSObjectProtocol?
    private var updateCheckTask: Task<Void, Never>?
    private var isCheckingForUpdates = false

    private var currentAppVersion: String {
        Bundle.main.object(forInfoDictionaryKey: "CFBundleShortVersionString") as? String ?? "1.2.0"
    }

    private var isTrayVisible: Bool {
        switch activePresentation {
        case .popover:
            popover.isShown
        case .floating:
            floatingPanel?.isVisible ?? false
        case nil:
            false
        }
    }

    func applicationDidFinishLaunching(_ notification: Notification) {
        freshFileTracker.seed(with: currentWatchedFileURLs())
        setupStatusItem()
        setupPresentations()
        setupFolderWatcher()
        setupObservers()
        setupHotKey()
        scheduleAutomaticUpdateCheck()
    }

    func applicationWillTerminate(_ notification: Notification) {
        updateCheckTask?.cancel()
        updateCheckTask = nil
        hotKeyManager.stop()
        stopEventMonitor()
        if let resignActiveObserver {
            NotificationCenter.default.removeObserver(resignActiveObserver)
            self.resignActiveObserver = nil
        }
        folderWatcher?.stop()
    }

    func applicationShouldHandleReopen(_ sender: NSApplication, hasVisibleWindows flag: Bool) -> Bool {
        if isTrayVisible {
            NSApp.activate(ignoringOtherApps: true)
            popoverViewController.view.window?.makeKeyAndOrderFront(nil)
            popoverViewController.prepareForOpen()
        } else {
            openTray(triggeredByStatusButton: false)
        }
        return true
    }

    // MARK: - Setup

    private func setupStatusItem() {
        statusItem = NSStatusBar.system.statusItem(withLength: NSStatusItem.squareLength)
        guard let button = statusItem.button else { return }

        button.target = self
        button.action = #selector(toggleTrayFromStatusBar(_:))
        refreshStatusItemIcon()
        refreshStatusItemTooltip()
    }

    private func refreshStatusItemIcon() {
        guard let button = statusItem?.button else { return }
        button.image = StatusBarIconRenderer.makeIcon(
            colored: settings.useColoredMenuBarIcon,
            hasFreshFile: hasFreshFiles
        )
    }

    private func refreshStatusItemTooltip() {
        guard let button = statusItem?.button else { return }
        let l10n = L10n(language: settings.language)
        let shortcutText = settings.isGlobalShortcutEnabled ? settings.globalShortcut.displayString : nil
        button.toolTip = l10n.statusItemTooltip(shortcut: shortcutText)
    }

    private func setupPresentations() {
        popoverViewController = PopoverViewController(settings: settings)
        popoverViewController.onRequestCloseTray = { [weak self] force in
            self?.closeTray(force: force)
        }
        popoverViewController.onRequestPopOut = { [weak self] in
            self?.popOutFromPopover()
        }
        popoverViewController.onRequestDockToMenuBar = { [weak self] in
            self?.dockToMenuBar()
        }
        popoverViewController.onWindowModeChanged = { [weak self] mode in
            guard let self else { return }
            switch mode {
            case .popover:
                if self.activePresentation == .floating {
                    self.dockToMenuBar()
                }
            case .floating:
                if self.activePresentation == .popover {
                    self.popOutFromPopover()
                } else if !self.isTrayVisible {
                    self.showFloatingPanel()
                }
            }
        }
        popoverViewController.onFloatingPinnedChanged = { [weak self] _ in
            guard let self, self.activePresentation == .floating else { return }
            self.popoverViewController.setPresentationState(
                isFloating: true,
                isPinned: self.settings.isFloatingPinned
            )
        }
        popoverViewController.onPreferredSizeChanged = { [weak self] newSize in
            guard let self else { return }
            self.popover.contentSize = newSize
            if self.activePresentation == .floating {
                self.resizeFloatingPanel(to: newSize)
            }
        }
        popoverViewController.onShortcutSettingsChanged = { [weak self] in
            self?.syncGlobalShortcut(alertOnFailure: true)
        }
        popoverViewController.onRequestCustomizeShortcut = { [weak self] in
            self?.presentCustomizeShortcutDialog()
        }
        popoverViewController.onMenuBarIconStyleChanged = { [weak self] in
            self?.refreshStatusItemIcon()
        }
        popoverViewController.onLanguageChanged = { [weak self] in
            self?.refreshStatusItemTooltip()
        }
        popoverViewController.onRequestQuit = {
            NSApp.terminate(nil)
        }
        popoverViewController.onRequestCheckForUpdates = { [weak self] in
            self?.checkForUpdatesManually()
        }
        popoverViewController.onRequestShowAvailableUpdate = { [weak self] release in
            self?.presentUpdateAvailableAlert(for: release)
        }

        popover = NSPopover()
        popover.behavior = .applicationDefined
        popover.animates = true
        popover.contentViewController = popoverViewController

        floatingContainerVC = FloatingTrayContainerViewController()
        floatingPanel = FloatingTrayPanel(
            contentRect: NSRect(origin: .zero, size: popoverViewController.preferredContentSize)
        )
        floatingPanel.contentViewController = floatingContainerVC
        floatingPanel.delegate = self
    }

    private func setupFolderWatcher() {
        let urls = FolderTab.allCases.compactMap(\.directoryURL)
        folderWatcher = FolderWatcher(urls: urls) { [weak self] in
            guard let self else { return }
            let added = self.freshFileTracker.detectAddedFiles(currentURLs: self.currentWatchedFileURLs())
            if self.isTrayVisible {
                self.popoverViewController.refresh(keepSelection: true)
            } else if !added.isEmpty {
                self.hasFreshFiles = true
                self.refreshStatusItemIcon()
            }
        }
    }

    private func currentWatchedFileURLs() -> Set<URL> {
        var urls = Set<URL>()
        for dir in FolderTab.allCases.compactMap(\.directoryURL) {
            if let contents = try? FileManager.default.contentsOfDirectory(
                at: dir,
                includingPropertiesForKeys: nil,
                options: [.skipsHiddenFiles]
            ) {
                urls.formUnion(contents)
            }
        }
        return urls
    }

    private func setupObservers() {
        resignActiveObserver = NotificationCenter.default.addObserver(
            forName: NSApplication.didResignActiveNotification,
            object: nil,
            queue: .main
        ) { [weak self] _ in
            MainActor.assumeIsolated {
                self?.handleDidResignActive()
            }
        }
    }

    private func setupHotKey() {
        hotKeyManager.onHotKeyPressed = { [weak self] in
            self?.toggleTrayFromHotKey()
        }
        syncGlobalShortcut(alertOnFailure: false)
    }

    // MARK: - Tray Presentation

    @objc private func toggleTrayFromStatusBar(_ sender: AnyObject?) {
        if isTrayVisible {
            closeTray(force: true)
        } else {
            openTray(triggeredByStatusButton: true)
        }
    }

    private func toggleTrayFromHotKey() {
        if isTrayVisible {
            closeTray(force: true)
        } else {
            openTray(triggeredByStatusButton: false)
        }
    }

    private func openTray(triggeredByStatusButton: Bool) {
        if hasFreshFiles {
            hasFreshFiles = false
            refreshStatusItemIcon()
        }

        let targetMode: WindowMode
        if settings.windowMode == .floating {
            targetMode = .floating
        } else if !triggeredByStatusButton && !isStatusItemCurrentlyVisible() {
            // Notch-safe / menu bar manager fallback when status icon is hidden.
            targetMode = .floating
        } else {
            targetMode = .popover
        }

        switch targetMode {
        case .popover:
            showPopover()
        case .floating:
            showFloatingPanel()
        }
    }

    private func isStatusItemCurrentlyVisible() -> Bool {
        guard let button = statusItem.button,
              let buttonWindow = button.window
        else {
            return false
        }

        let buttonRectInWindow = button.convert(button.bounds, to: nil)
        let buttonFrameOnScreen = buttonWindow.convertToScreen(buttonRectInWindow)
        let isOccluded = !buttonWindow.occlusionState.contains(.visible)
        let screen = buttonWindow.screen ?? NSScreen.main

        return StatusItemVisibility.isVisible(
            buttonFrameOnScreen: buttonFrameOnScreen,
            isWindowVisible: buttonWindow.isVisible,
            isOccluded: isOccluded,
            screenFrame: screen?.frame,
            auxiliaryTopLeftArea: screen?.auxiliaryTopLeftArea,
            auxiliaryTopRightArea: screen?.auxiliaryTopRightArea
        )
    }

    private func showPopover() {
        guard let button = statusItem.button else { return }

        if floatingPanel.isVisible {
            floatingPanel.orderOut(nil)
        }
        floatingContainerVC.detachContent(popoverViewController)

        popover.contentViewController = popoverViewController
        popover.contentSize = popoverViewController.preferredContentSize
        popoverViewController.setPresentationState(isFloating: false, isPinned: settings.isFloatingPinned)

        NSApp.activate(ignoringOtherApps: true)
        popover.show(relativeTo: button.bounds, of: button, preferredEdge: .minY)
        popoverViewController.view.window?.level = .floating
        activePresentation = .popover
        popoverViewController.prepareForOpen()
        startEventMonitor()
    }

    private func showFloatingPanel(initialOriginOverride: CGPoint? = nil) {
        if popover.isShown {
            popover.performClose(nil)
        }
        popover.contentViewController = nil

        floatingContainerVC.attachContent(popoverViewController)
        popoverViewController.setPresentationState(isFloating: true, isPinned: settings.isFloatingPinned)

        let panelSize = popoverViewController.preferredContentSize
        let visibleFrames = NSScreen.screens.map(\.visibleFrame)
        let preferredFrame = (statusItem.button?.window?.screen ?? NSScreen.main)?.visibleFrame
        let resolvedOrigin = FloatingWindowPositioner.resolvedOrigin(
            savedOrigin: initialOriginOverride ?? settings.floatingOrigin,
            panelSize: panelSize,
            visibleFrames: visibleFrames,
            preferredScreenFrame: preferredFrame
        )

        floatingPanel.setFrame(NSRect(origin: resolvedOrigin, size: panelSize), display: true)
        NSApp.activate(ignoringOtherApps: true)
        floatingPanel.makeKeyAndOrderFront(nil)
        activePresentation = .floating
        popoverViewController.prepareForOpen()
        startEventMonitor()
    }

    private func popOutFromPopover() {
        let initialOrigin = settings.floatingOrigin ?? popoverViewController.view.window?.frame.origin
        closeTray(force: true)
        settings.windowMode = .floating
        showFloatingPanel(initialOriginOverride: initialOrigin)
    }

    private func dockToMenuBar() {
        closeTray(force: true)
        settings.windowMode = .popover
        if isStatusItemCurrentlyVisible() {
            showPopover()
        }
    }

    private func closeTray(force: Bool = true) {
        if !force && activePresentation == .floating && settings.isFloatingPinned {
            return
        }

        popoverViewController.closeQuickLookIfVisible()
        if popover.isShown {
            popover.performClose(nil)
        }
        if floatingPanel.isVisible {
            floatingPanel.orderOut(nil)
        }
        activePresentation = nil
        stopEventMonitor()
    }

    private func resizeFloatingPanel(to newSize: NSSize) {
        guard floatingPanel.isVisible else { return }
        let oldFrame = floatingPanel.frame
        let candidateOrigin = CGPoint(
            x: oldFrame.origin.x,
            y: oldFrame.origin.y - (newSize.height - oldFrame.height)
        )
        let visibleFrames = NSScreen.screens.map(\.visibleFrame)
        let preferredFrame = (floatingPanel.screen ?? NSScreen.main)?.visibleFrame
        let clampedOrigin = FloatingWindowPositioner.resolvedOrigin(
            savedOrigin: candidateOrigin,
            panelSize: newSize,
            visibleFrames: visibleFrames,
            preferredScreenFrame: preferredFrame
        )
        floatingPanel.setFrame(NSRect(origin: clampedOrigin, size: newSize), display: true, animate: true)
        settings.floatingOrigin = clampedOrigin
    }

    func windowDidMove(_ notification: Notification) {
        guard let movedWindow = notification.object as? NSWindow,
              movedWindow === floatingPanel,
              floatingPanel.isVisible,
              activePresentation == .floating
        else {
            return
        }
        settings.floatingOrigin = floatingPanel.frame.origin
    }

    private func handleDidResignActive() {
        guard isTrayVisible else { return }
        if activePresentation == .floating && settings.isFloatingPinned {
            return
        }
        if isQuickLookVisible() || popoverViewController.isDragging {
            return
        }
        closeTray(force: true)
    }

    private func startEventMonitor() {
        stopEventMonitor()
        eventMonitor = NSEvent.addGlobalMonitorForEvents(matching: [.leftMouseDown, .rightMouseDown]) { [weak self] _ in
            MainActor.assumeIsolated {
                guard let self, self.isTrayVisible else { return }
                if self.activePresentation == .floating {
                    if self.settings.isFloatingPinned {
                        return
                    }
                    if self.floatingPanel.frame.contains(NSEvent.mouseLocation) {
                        return
                    }
                }
                if self.isQuickLookVisible() || self.popoverViewController.isDragging {
                    return
                }
                self.closeTray(force: true)
            }
        }
    }

    private func stopEventMonitor() {
        if let eventMonitor {
            NSEvent.removeMonitor(eventMonitor)
            self.eventMonitor = nil
        }
    }

    private func isQuickLookVisible() -> Bool {
        QLPreviewPanel.sharedPreviewPanelExists() && QLPreviewPanel.shared().isVisible
    }

    // MARK: - Global Shortcut

    private func syncGlobalShortcut(alertOnFailure: Bool) {
        if !settings.isGlobalShortcutEnabled {
            hotKeyManager.unregister()
            refreshStatusItemTooltip()
            return
        }

        let shortcut = settings.globalShortcut
        let registered = hotKeyManager.register(shortcut)
        refreshStatusItemTooltip()

        if !registered && alertOnFailure {
            presentShortcutUnavailableAlert(for: shortcut)
        }
    }

    private func presentCustomizeShortcutDialog() {
        if activePresentation == .popover {
            closeTray(force: true)
        }

        let previous = settings.globalShortcut
        guard let newShortcut = ShortcutRecorderDialog.runModal(
            language: settings.language,
            currentShortcut: previous
        ) else {
            return
        }

        if hotKeyManager.register(newShortcut) {
            settings.globalShortcut = newShortcut
            settings.isGlobalShortcutEnabled = true
            refreshStatusItemTooltip()
        } else {
            _ = hotKeyManager.register(previous)
            presentShortcutUnavailableAlert(for: newShortcut)
        }
    }

    private func presentShortcutUnavailableAlert(for shortcut: GlobalShortcut) {
        NSApp.activate(ignoringOtherApps: true)
        let l10n = L10n(language: settings.language)
        let alert = NSAlert()
        alert.alertStyle = .warning
        alert.messageText = l10n.shortcutUnavailableTitle
        alert.informativeText = l10n.shortcutUnavailableMessage(shortcut.displayString)
        alert.addButton(withTitle: l10n.okButton)
        alert.runModal()
    }

    // MARK: - Updates

    private func scheduleAutomaticUpdateCheck() {
        guard settings.autoCheckForUpdates else { return }
        if let lastCheck = settings.lastUpdateCheckDate,
           Date().timeIntervalSince(lastCheck) < 86_400
        {
            return
        }

        let version = currentAppVersion
        updateCheckTask = Task { [weak self] in
            try? await Task.sleep(for: .seconds(3))
            guard !Task.isCancelled, let self else { return }

            do {
                let result = try await self.updateChecker.checkForUpdate(currentVersion: version)
                guard !Task.isCancelled else { return }
                self.settings.lastUpdateCheckDate = Date()
                if case let .updateAvailable(release) = result {
                    self.popoverViewController.setAvailableUpdate(release)
                }
            } catch {
                // Background update check fails silently when offline or rate-limited.
            }
        }
    }

    private func checkForUpdatesManually() {
        guard !isCheckingForUpdates else { return }
        isCheckingForUpdates = true

        let version = currentAppVersion
        Task { [weak self] in
            guard let self else { return }
            defer { self.isCheckingForUpdates = false }

            do {
                let result = try await self.updateChecker.checkForUpdate(currentVersion: version)
                self.settings.lastUpdateCheckDate = Date()

                switch result {
                case let .updateAvailable(release):
                    self.settings.dismissedUpdateVersion = nil
                    self.popoverViewController.setAvailableUpdate(release)
                    self.presentUpdateAvailableAlert(for: release)

                case .upToDate:
                    self.popoverViewController.setAvailableUpdate(nil)
                    self.closeTray(force: true)
                    NSApp.activate(ignoringOtherApps: true)
                    let l10n = L10n(language: self.settings.language)
                    let alert = NSAlert()
                    alert.alertStyle = .informational
                    alert.messageText = l10n.updateAlertUpToDateTitle
                    alert.informativeText = l10n.updateAlertUpToDateMessage(version)
                    alert.addButton(withTitle: l10n.okButton)
                    alert.runModal()
                }
            } catch {
                self.closeTray(force: true)
                NSApp.activate(ignoringOtherApps: true)
                let l10n = L10n(language: self.settings.language)
                let alert = NSAlert()
                alert.alertStyle = .warning
                alert.messageText = l10n.updateAlertFailedTitle
                alert.informativeText = l10n.updateAlertFailedMessage
                alert.addButton(withTitle: l10n.okButton)
                alert.runModal()
            }
        }
    }

    private func presentUpdateAvailableAlert(for release: GitHubRelease) {
        closeTray(force: true)
        NSApp.activate(ignoringOtherApps: true)

        let l10n = L10n(language: settings.language)
        let alert = NSAlert()
        alert.alertStyle = .informational
        alert.messageText = l10n.updateAlertNewVersionTitle(release.version.description)
        alert.informativeText = l10n.updateAlertNewVersionMessage(
            current: currentAppVersion,
            latest: release.version.description
        )
        alert.addButton(withTitle: l10n.updateAlertDownloadButton)
        alert.addButton(withTitle: l10n.updateAlertReleaseNotesButton)
        alert.addButton(withTitle: l10n.updateAlertLaterButton)

        let response = alert.runModal()
        switch response {
        case .alertFirstButtonReturn:
            NSWorkspace.shared.open(release.downloadURL ?? release.releaseURL)
        case .alertSecondButtonReturn:
            NSWorkspace.shared.open(release.releaseURL)
        default:
            break
        }
    }

    // MARK: - Responder chain fallback for Quick Look

    nonisolated override func acceptsPreviewPanelControl(_ panel: QLPreviewPanel!) -> Bool {
        MainActor.assumeIsolated {
            isTrayVisible
        }
    }

    nonisolated override func beginPreviewPanelControl(_ panel: QLPreviewPanel!) {
        MainActor.assumeIsolated {
            popoverViewController.beginPreviewPanelControl(panel)
        }
    }

    nonisolated override func endPreviewPanelControl(_ panel: QLPreviewPanel!) {
        MainActor.assumeIsolated {
            popoverViewController.endPreviewPanelControl(panel)
        }
    }
}
