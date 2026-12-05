import AppKit
import SillyTrayCore
@preconcurrency import QuickLookUI

@MainActor
final class AppDelegate: NSObject, NSApplicationDelegate {
    private let settings = AppSettings()
    private var statusItem: NSStatusItem!
    private var popover: NSPopover!
    private var popoverViewController: PopoverViewController!
    private var folderWatcher: FolderWatcher?
    private var eventMonitor: Any?
    private var resignActiveObserver: NSObjectProtocol?

    func applicationDidFinishLaunching(_ notification: Notification) {
        setupStatusItem()
        setupPopover()
        setupFolderWatcher()
        setupObservers()
    }

    func applicationWillTerminate(_ notification: Notification) {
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
