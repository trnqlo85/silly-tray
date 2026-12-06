import AppKit
import SillyTrayCore
@preconcurrency import QuickLookUI

@MainActor
final class AppDelegate: NSObject, NSApplicationDelegate {
    private let settings = AppSettings()
    private let updateChecker = GitHubUpdateChecker(owner: "trnqlo85", repo: "silly-tray")
    private var statusItem: NSStatusItem!
    private var popover: NSPopover!
    private var popoverViewController: PopoverViewController!
    private var folderWatcher: FolderWatcher?
    private var eventMonitor: Any?
    private var resignActiveObserver: NSObjectProtocol?
    private var updateCheckTask: Task<Void, Never>?
    private var isCheckingForUpdates = false

    private var currentAppVersion: String {
        Bundle.main.object(forInfoDictionaryKey: "CFBundleShortVersionString") as? String ?? "1.1.0"
    }

    func applicationDidFinishLaunching(_ notification: Notification) {
        setupStatusItem()
        setupPopover()
        setupFolderWatcher()
        setupObservers()
        scheduleAutomaticUpdateCheck()
    }

    func applicationWillTerminate(_ notification: Notification) {
        updateCheckTask?.cancel()
        updateCheckTask = nil
        stopEventMonitor()
        if let resignActiveObserver {
            NotificationCenter.default.removeObserver(resignActiveObserver)
            self.resignActiveObserver = nil
        }
        folderWatcher?.stop()
    }

    private func setupStatusItem() {
        statusItem = NSStatusBar.system.statusItem(withLength: NSStatusItem.squareLength)
        guard let button = statusItem.button else { return }

        let image = NSImage(
            systemSymbolName: "tray.and.arrow.down",
            accessibilityDescription: "Silly Tray"
        )
        image?.isTemplate = true
        button.image = image
        button.toolTip = "Silly Tray"
        button.target = self
        button.action = #selector(togglePopover(_:))
    }

    private func setupPopover() {
        popoverViewController = PopoverViewController(settings: settings)
        popoverViewController.onRequestClosePopover = { [weak self] in
            self?.closePopover()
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
    }

    private func setupFolderWatcher() {
        let urls = FolderTab.allCases.compactMap(\.directoryURL)
        folderWatcher = FolderWatcher(urls: urls) { [weak self] in
            guard let self, self.popover.isShown else { return }
            self.popoverViewController.refresh(keepSelection: true)
        }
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

    @objc private func togglePopover(_ sender: AnyObject?) {
        if popover.isShown {
            closePopover()
        } else {
            openPopover()
        }
    }

    private func openPopover() {
        guard let button = statusItem.button else { return }

        NSApp.activate(ignoringOtherApps: true)
        popover.show(relativeTo: button.bounds, of: button, preferredEdge: .minY)
        popoverViewController.view.window?.level = .floating
        popoverViewController.prepareForOpen()
        startEventMonitor()
    }

    private func closePopover() {
        popoverViewController.closeQuickLookIfVisible()
        if popover.isShown {
            popover.performClose(nil)
        }
        stopEventMonitor()
    }

    private func handleDidResignActive() {
        guard popover.isShown else { return }
        if isQuickLookVisible() || popoverViewController.isDragging {
            return
        }
        closePopover()
    }

    private func startEventMonitor() {
        stopEventMonitor()
        eventMonitor = NSEvent.addGlobalMonitorForEvents(matching: [.leftMouseDown, .rightMouseDown]) { [weak self] _ in
            MainActor.assumeIsolated {
                guard let self, self.popover.isShown else { return }
                if self.isQuickLookVisible() || self.popoverViewController.isDragging {
                    return
                }
                self.closePopover()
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
                    self.closePopover()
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
                self.closePopover()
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
        closePopover()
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
            popover.isShown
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
