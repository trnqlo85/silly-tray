import AppKit
import SillyTrayCore
@preconcurrency import QuickLookUI
import ServiceManagement

@MainActor
final class PopoverViewController: NSViewController {
    private static let popoverWidth: CGFloat = 360

    private let settings: AppSettings
    private let thumbnailService = ThumbnailService()

    private let brandBar = SteppedBrandBarView()
    private let segmentedControl = NSSegmentedControl()
    private let settingsButton = NSButton()
    private let scrollView = NSScrollView()
    private let tableView = FileTableView()
    private let emptyContainer = NSView()
    private let emptyIconView = NSImageView()
    private let emptyTitleLabel = NSTextField(labelWithString: "")
    private let emptySubtitleLabel = NSTextField(wrappingLabelWithString: "")
    private let emptyPrimaryButton = NSButton(title: "", target: nil, action: nil)
    private let emptySecondaryButton = NSButton(title: "Retry", target: nil, action: nil)
    private let footerLabel = NSTextField(labelWithString: "")
    private let openFolderButton = NSButton(title: "Open Folder", target: nil, action: nil)

    private var items: [FileItem] = []
    private var totalCount: Int = 0
    private var isPermissionDenied: Bool = false
    private var errorMessage: String?

    private(set) var isDragging: Bool = false
    var onRequestClosePopover: (() -> Void)?
    var onRequestQuit: (() -> Void)?

    init(settings: AppSettings) {
        self.settings = settings
        super.init(nibName: nil, bundle: nil)
    }

    required init?(coder: NSCoder) {
        fatalError("init(coder:) has not been implemented")
    }

    override func loadView() {
        let root = NSView(
            frame: NSRect(
                x: 0,
                y: 0,
                width: Self.popoverWidth,
                height: settings.displayMode.preferredPopoverHeight
            )
        )
        root.translatesAutoresizingMaskIntoConstraints = false
        self.view = root
        setupLayout()
        updatePreferredSize()
    }

    override func viewDidLoad() {
        super.viewDidLoad()
        refresh(keepSelection: false)
    }

    // MARK: - Public lifecycle

    func prepareForOpen() {
        refresh(keepSelection: true)
        if tableView.selectedRow < 0, !items.isEmpty {
            tableView.selectRowIndexes(IndexSet(integer: 0), byExtendingSelection: false)
        }
        view.window?.makeFirstResponder(tableView)
    }

    func refresh(keepSelection: Bool) {
        let previousURLs = keepSelection ? Set(selectedItems().map(\.url)) : []

        let tab = settings.selectedTab
        let mode = settings.displayMode

        segmentedControl.selectedSegment = tab == .downloads ? 0 : 1

        if let folderURL = tab.directoryURL {
            let result = FileItemLoader.loadItems(in: folderURL, mode: mode)
            items = result.items
            totalCount = result.totalCount
            isPermissionDenied = result.isPermissionDenied
            errorMessage = result.errorMessage
        } else {
            items = []
            totalCount = 0
            isPermissionDenied = false
            errorMessage = "Could not locate the \(tab.title) folder."
        }

        tableView.reloadData()

        if !previousURLs.isEmpty {
            let matchedIndexes = IndexSet(
                items.enumerated().compactMap { index, item in
                    previousURLs.contains(item.url) ? index : nil
                }
            )
            if !matchedIndexes.isEmpty {
                tableView.selectRowIndexes(matchedIndexes, byExtendingSelection: false)
            } else if !items.isEmpty {
                tableView.selectRowIndexes(IndexSet(integer: 0), byExtendingSelection: false)
            }
        } else if !items.isEmpty {
            tableView.selectRowIndexes(IndexSet(integer: 0), byExtendingSelection: false)
        }

        updateEmptyState()
        updateFooter()
        syncQuickLookIfVisible()
    }

    func closeQuickLookIfVisible() {
        if QLPreviewPanel.sharedPreviewPanelExists(), QLPreviewPanel.shared().isVisible {
            QLPreviewPanel.shared().orderOut(nil)
        }
    }

    // MARK: - Layout

    private func setupLayout() {
        // Top Bar
        segmentedControl.translatesAutoresizingMaskIntoConstraints = false
        segmentedControl.segmentCount = 2
        segmentedControl.segmentStyle = .rounded
        segmentedControl.trackingMode = .selectOne
        segmentedControl.target = self
        segmentedControl.action = #selector(tabChanged(_:))

        for (index, tab) in FolderTab.allCases.enumerated() {
            segmentedControl.setLabel(tab.title, forSegment: index)
            if let img = NSImage(systemSymbolName: tab.symbolName, accessibilityDescription: tab.title) {
                segmentedControl.setImage(img, forSegment: index)
            }
            segmentedControl.setWidth(120, forSegment: index)
        }
        segmentedControl.selectedSegment = settings.selectedTab == .downloads ? 0 : 1

        settingsButton.translatesAutoresizingMaskIntoConstraints = false
        settingsButton.bezelStyle = .texturedRounded
        settingsButton.isBordered = false
        settingsButton.image = NSImage(
            systemSymbolName: "gearshape",
            accessibilityDescription: "Settings"
        )
        settingsButton.imagePosition = .imageOnly
        settingsButton.toolTip = "Display Settings"
        settingsButton.target = self
        settingsButton.action = #selector(openSettingsMenu(_:))

        let topBar = NSView()
        topBar.translatesAutoresizingMaskIntoConstraints = false
        topBar.addSubview(segmentedControl)
        topBar.addSubview(settingsButton)

        let topSeparator = makeSeparator()
        let bottomSeparator = makeSeparator()

        // Table View
        let column = NSTableColumn(identifier: NSUserInterfaceItemIdentifier("FileColumn"))
        column.resizingMask = .autoresizingMask

        tableView.addTableColumn(column)
        tableView.headerView = nil
        tableView.style = .plain
        tableView.usesAlternatingRowBackgroundColors = false
        tableView.rowHeight = FileRowView.rowHeight
        tableView.intercellSpacing = NSSize(width: 0, height: 2)
        tableView.backgroundColor = .clear
        tableView.selectionHighlightStyle = .regular
        tableView.allowsMultipleSelection = true
        tableView.allowsEmptySelection = true
        tableView.delegate = self
        tableView.dataSource = self
        tableView.target = self
        tableView.doubleAction = #selector(tableDoubleClicked(_:))
        tableView.setDraggingSourceOperationMask([.move, .copy, .link, .delete], forLocal: false)
        tableView.setDraggingSourceOperationMask([], forLocal: true)

        tableView.onToggleQuickLook = { [weak self] in
            self?.toggleQuickLook()
        }
        tableView.onOpenSelected = { [weak self] in
            self?.openSelected()
        }
        tableView.onEscape = { [weak self] in
            self?.handleEscape()
        }
        tableView.onSwitchTab = { [weak self] tab in
            self?.switchTab(to: tab)
        }
        tableView.onCopySelected = { [weak self] in
            self?.copySelected()
        }
        tableView.onTrashSelected = { [weak self] in
            self?.trashSelected()
        }
        tableView.onContextMenuForRow = { [weak self] row in
            self?.buildContextMenu(for: row)
        }

        scrollView.translatesAutoresizingMaskIntoConstraints = false
        scrollView.documentView = tableView
        scrollView.hasVerticalScroller = true
        scrollView.hasHorizontalScroller = false
        scrollView.autohidesScrollers = true
        scrollView.drawsBackground = false
        scrollView.borderType = .noBorder

        // Empty / Permission Overlay
        emptyContainer.translatesAutoresizingMaskIntoConstraints = false
        emptyContainer.isHidden = true

        emptyIconView.translatesAutoresizingMaskIntoConstraints = false
        emptyIconView.contentTintColor = .tertiaryLabelColor
        emptyIconView.symbolConfiguration = NSImage.SymbolConfiguration(pointSize: 28, weight: .regular)

        emptyTitleLabel.translatesAutoresizingMaskIntoConstraints = false
        emptyTitleLabel.font = .systemFont(ofSize: 13, weight: .semibold)
        emptyTitleLabel.textColor = .labelColor
        emptyTitleLabel.alignment = .center

        emptySubtitleLabel.translatesAutoresizingMaskIntoConstraints = false
        emptySubtitleLabel.font = .systemFont(ofSize: 12, weight: .regular)
        emptySubtitleLabel.textColor = .secondaryLabelColor
        emptySubtitleLabel.alignment = .center
        emptySubtitleLabel.maximumNumberOfLines = 3

        emptyPrimaryButton.translatesAutoresizingMaskIntoConstraints = false
        emptyPrimaryButton.bezelStyle = .rounded
        emptyPrimaryButton.target = self
        emptyPrimaryButton.action = #selector(openFilesPrivacySettings(_:))

        emptySecondaryButton.translatesAutoresizingMaskIntoConstraints = false
        emptySecondaryButton.bezelStyle = .rounded
        emptySecondaryButton.target = self
        emptySecondaryButton.action = #selector(retryLoad(_:))

        let emptyButtonStack = NSStackView(views: [emptyPrimaryButton, emptySecondaryButton])
        emptyButtonStack.translatesAutoresizingMaskIntoConstraints = false
        emptyButtonStack.orientation = .horizontal
        emptyButtonStack.spacing = 8

        let emptyStack = NSStackView(views: [
            emptyIconView,
            emptyTitleLabel,
            emptySubtitleLabel,
            emptyButtonStack
        ])
        emptyStack.translatesAutoresizingMaskIntoConstraints = false
        emptyStack.orientation = .vertical
        emptyStack.alignment = .centerX
        emptyStack.spacing = 8

        emptyContainer.addSubview(emptyStack)

        // Footer Bar
        footerLabel.translatesAutoresizingMaskIntoConstraints = false
        footerLabel.font = .systemFont(ofSize: 11, weight: .regular)
        footerLabel.textColor = .secondaryLabelColor
        footerLabel.lineBreakMode = .byTruncatingTail

        openFolderButton.translatesAutoresizingMaskIntoConstraints = false
        openFolderButton.bezelStyle = .inline
        openFolderButton.isBordered = false
        openFolderButton.font = .systemFont(ofSize: 11, weight: .medium)
        openFolderButton.contentTintColor = NSColor(name: nil) { appearance in
            let isDark = appearance.bestMatch(from: [.darkAqua, .aqua]) == .darkAqua
            return isDark
                ? NSColor(srgbRed: 0x7A / 255.0, green: 0xAC / 255.0, blue: 0xB2 / 255.0, alpha: 1)
                : NSColor(srgbRed: 0x24 / 255.0, green: 0x70 / 255.0, blue: 0x9D / 255.0, alpha: 1)
        }
        openFolderButton.target = self
        openFolderButton.action = #selector(openActiveFolderInFinder(_:))

        let footerBar = NSView()
        footerBar.translatesAutoresizingMaskIntoConstraints = false
        footerBar.addSubview(footerLabel)
        footerBar.addSubview(openFolderButton)

        brandBar.translatesAutoresizingMaskIntoConstraints = false

        view.addSubview(brandBar)
        view.addSubview(topBar)
        view.addSubview(topSeparator)
        view.addSubview(scrollView)
        view.addSubview(emptyContainer)
        view.addSubview(bottomSeparator)
        view.addSubview(footerBar)

        NSLayoutConstraint.activate([
            brandBar.topAnchor.constraint(equalTo: view.topAnchor),
            brandBar.leadingAnchor.constraint(equalTo: view.leadingAnchor),
            brandBar.trailingAnchor.constraint(equalTo: view.trailingAnchor),
            brandBar.heightAnchor.constraint(equalToConstant: 3),

            topBar.topAnchor.constraint(equalTo: brandBar.bottomAnchor, constant: 9),
            topBar.leadingAnchor.constraint(equalTo: view.leadingAnchor, constant: 12),
            topBar.trailingAnchor.constraint(equalTo: view.trailingAnchor, constant: -12),
            topBar.heightAnchor.constraint(equalToConstant: 28),

            segmentedControl.centerXAnchor.constraint(equalTo: topBar.centerXAnchor),
            segmentedControl.centerYAnchor.constraint(equalTo: topBar.centerYAnchor),

            settingsButton.trailingAnchor.constraint(equalTo: topBar.trailingAnchor),
            settingsButton.centerYAnchor.constraint(equalTo: topBar.centerYAnchor),
            settingsButton.widthAnchor.constraint(equalToConstant: 26),
            settingsButton.heightAnchor.constraint(equalToConstant: 26),

            topSeparator.topAnchor.constraint(equalTo: topBar.bottomAnchor, constant: 10),
            topSeparator.leadingAnchor.constraint(equalTo: view.leadingAnchor),
            topSeparator.trailingAnchor.constraint(equalTo: view.trailingAnchor),

            scrollView.topAnchor.constraint(equalTo: topSeparator.bottomAnchor),
            scrollView.leadingAnchor.constraint(equalTo: view.leadingAnchor),
            scrollView.trailingAnchor.constraint(equalTo: view.trailingAnchor),
            scrollView.bottomAnchor.constraint(equalTo: bottomSeparator.topAnchor),

            emptyContainer.topAnchor.constraint(equalTo: topSeparator.bottomAnchor),
            emptyContainer.leadingAnchor.constraint(equalTo: view.leadingAnchor),
            emptyContainer.trailingAnchor.constraint(equalTo: view.trailingAnchor),
            emptyContainer.bottomAnchor.constraint(equalTo: bottomSeparator.topAnchor),

            emptyStack.centerXAnchor.constraint(equalTo: emptyContainer.centerXAnchor),
            emptyStack.centerYAnchor.constraint(equalTo: emptyContainer.centerYAnchor),
            emptyStack.leadingAnchor.constraint(greaterThanOrEqualTo: emptyContainer.leadingAnchor, constant: 24),
            emptyStack.trailingAnchor.constraint(lessThanOrEqualTo: emptyContainer.trailingAnchor, constant: -24),

            bottomSeparator.leadingAnchor.constraint(equalTo: view.leadingAnchor),
            bottomSeparator.trailingAnchor.constraint(equalTo: view.trailingAnchor),
            bottomSeparator.bottomAnchor.constraint(equalTo: footerBar.topAnchor),

            footerBar.leadingAnchor.constraint(equalTo: view.leadingAnchor, constant: 12),
            footerBar.trailingAnchor.constraint(equalTo: view.trailingAnchor, constant: -12),
            footerBar.bottomAnchor.constraint(equalTo: view.bottomAnchor),
            footerBar.heightAnchor.constraint(equalToConstant: 30),

            footerLabel.leadingAnchor.constraint(equalTo: footerBar.leadingAnchor),
            footerLabel.centerYAnchor.constraint(equalTo: footerBar.centerYAnchor),
            footerLabel.trailingAnchor.constraint(lessThanOrEqualTo: openFolderButton.leadingAnchor, constant: -8),

            openFolderButton.trailingAnchor.constraint(equalTo: footerBar.trailingAnchor),
            openFolderButton.centerYAnchor.constraint(equalTo: footerBar.centerYAnchor)
        ])
    }

    private func makeSeparator() -> NSBox {
        let box = NSBox()
        box.translatesAutoresizingMaskIntoConstraints = false
        box.boxType = .separator
        return box
    }

    private func updatePreferredSize() {
        preferredContentSize = NSSize(
            width: Self.popoverWidth,
            height: settings.displayMode.preferredPopoverHeight
        )
    }

    private func updateEmptyState() {
        if isPermissionDenied {
            scrollView.isHidden = true
            emptyContainer.isHidden = false
            emptyIconView.image = NSImage(
                systemSymbolName: "lock.shield",
                accessibilityDescription: "Permission Required"
            )
            emptyTitleLabel.stringValue = "Folder Access Needed"
            emptySubtitleLabel.stringValue =
                "Allow Silly Tray to access your \(settings.selectedTab.title) folder in System Settings."
            emptyPrimaryButton.title = "Open Privacy Settings"
            emptyPrimaryButton.isHidden = false
            emptySecondaryButton.isHidden = false
            return
        }

        if let errorMessage, items.isEmpty {
            scrollView.isHidden = true
            emptyContainer.isHidden = false
            emptyIconView.image = NSImage(
                systemSymbolName: "exclamationmark.triangle",
                accessibilityDescription: "Error"
            )
            emptyTitleLabel.stringValue = "Could Not Read Folder"
            emptySubtitleLabel.stringValue = errorMessage
            emptyPrimaryButton.isHidden = true
            emptySecondaryButton.isHidden = false
            return
        }

        if items.isEmpty {
            scrollView.isHidden = true
            emptyContainer.isHidden = false
            emptyIconView.image = NSImage(
                systemSymbolName: "tray",
                accessibilityDescription: "Empty"
            )
            let tab = settings.selectedTab
            emptyTitleLabel.stringValue = tab == .downloads ? "No files in Downloads" : "No files on Desktop"
            emptySubtitleLabel.stringValue = "New downloads or screenshots will appear here automatically."
            emptyPrimaryButton.isHidden = true
            emptySecondaryButton.isHidden = true
            return
        }

        scrollView.isHidden = false
        emptyContainer.isHidden = true
    }

    private func updateFooter() {
        if isPermissionDenied {
            footerLabel.stringValue = "Permission required"
            return
        }
        if items.isEmpty {
            footerLabel.stringValue = "0 items"
            return
        }
        let selectedCount = tableView.selectedRowIndexes.count
        if selectedCount > 1 {
            footerLabel.stringValue = "\(selectedCount) selected · ⌘⌫ to trash"
            return
        }
        if totalCount > items.count {
            footerLabel.stringValue = "Showing \(items.count) of \(totalCount) · Space to preview"
        } else {
            let noun = items.count == 1 ? "item" : "items"
            footerLabel.stringValue = "\(items.count) \(noun) · Space to preview"
        }
    }

    // MARK: - Actions

    @objc private func tabChanged(_ sender: NSSegmentedControl) {
        let tab: FolderTab = sender.selectedSegment == 1 ? .desktop : .downloads
        switchTab(to: tab)
    }

    private func switchTab(to tab: FolderTab) {
        guard settings.selectedTab != tab else { return }
        settings.selectedTab = tab
        closeQuickLookIfVisible()
        refresh(keepSelection: false)
        view.window?.makeFirstResponder(tableView)
    }

    @objc private func openSettingsMenu(_ sender: NSButton) {
        let menu = NSMenu()

        let header = NSMenuItem(title: "Items to Show", action: nil, keyEquivalent: "")
        header.isEnabled = false
        menu.addItem(header)

        for mode in DisplayMode.allCases {
            let item = NSMenuItem(
                title: mode.title,
                action: #selector(selectDisplayMode(_:)),
                keyEquivalent: ""
            )
            item.target = self
            item.representedObject = mode.rawValue
            item.state = settings.displayMode == mode ? .on : .off
            menu.addItem(item)
        }

        menu.addItem(.separator())

        let openFinderItem = NSMenuItem(
            title: "Open \(settings.selectedTab.title) in Finder",
            action: #selector(openActiveFolderInFinder(_:)),
            keyEquivalent: ""
        )
        openFinderItem.target = self
        menu.addItem(openFinderItem)

        let launchItem = NSMenuItem(
            title: "Launch at Login",
            action: #selector(toggleLaunchAtLogin(_:)),
            keyEquivalent: ""
        )
        launchItem.target = self
        if Bundle.main.bundleURL.pathExtension == "app" {
            launchItem.state = SMAppService.mainApp.status == .enabled ? .on : .off
        } else {
            launchItem.isEnabled = false
        }
        menu.addItem(launchItem)

        menu.addItem(.separator())

        let quitItem = NSMenuItem(
            title: "Quit Silly Tray",
            action: #selector(quitApp(_:)),
            keyEquivalent: "q"
        )
        quitItem.target = self
        menu.addItem(quitItem)

        let origin = NSPoint(x: 0, y: sender.bounds.height + 4)
        menu.popUp(positioning: nil, at: origin, in: sender)
    }

    @objc private func selectDisplayMode(_ sender: NSMenuItem) {
        guard let raw = sender.representedObject as? String,
              let mode = DisplayMode(rawValue: raw)
        else { return }

        settings.displayMode = mode
        updatePreferredSize()
        refresh(keepSelection: true)
    }

    @objc private func toggleLaunchAtLogin(_ sender: NSMenuItem) {
        guard Bundle.main.bundleURL.pathExtension == "app" else { return }
        do {
            if SMAppService.mainApp.status == .enabled {
                try SMAppService.mainApp.unregister()
            } else {
                try SMAppService.mainApp.register()
            }
        } catch {
            NSSound.beep()
        }
    }

    @objc private func openActiveFolderInFinder(_ sender: Any?) {
        guard let folderURL = settings.selectedTab.directoryURL else { return }
        NSWorkspace.shared.open(folderURL)
        onRequestClosePopover?()
    }

    @objc private func openFilesPrivacySettings(_ sender: Any?) {
        if let url = URL(
            string: "x-apple.systempreferences:com.apple.preference.security?Privacy_FilesAndFolders"
        ) {
            NSWorkspace.shared.open(url)
        }
    }

    @objc private func retryLoad(_ sender: Any?) {
        refresh(keepSelection: false)
    }

    @objc private func quitApp(_ sender: Any?) {
        onRequestQuit?()
    }

    @objc private func tableDoubleClicked(_ sender: Any?) {
        openSelected()
    }

    // MARK: - File Actions

    private func selectedItems() -> [FileItem] {
        tableView.selectedRowIndexes.compactMap { row in
            guard row >= 0, row < items.count else { return nil }
            return items[row]
        }
    }

    private func selectedItem() -> FileItem? {
        selectedItems().first
    }

    private func openSelected() {
        let targets = selectedItems()
        guard !targets.isEmpty else { return }
        closeQuickLookIfVisible()
        for item in targets {
            NSWorkspace.shared.open(item.url)
        }
        onRequestClosePopover?()
    }

    private func handleEscape() {
        if QLPreviewPanel.sharedPreviewPanelExists(), QLPreviewPanel.shared().isVisible {
            QLPreviewPanel.shared().orderOut(nil)
            view.window?.makeFirstResponder(tableView)
        } else {
            onRequestClosePopover?()
        }
    }

    private func copySelected() {
        let targets = selectedItems()
        guard !targets.isEmpty else { return }
        let pasteboard = NSPasteboard.general
        pasteboard.clearContents()
        pasteboard.writeObjects(targets.map { $0.url as NSURL })
    }

    private func trashSelected() {
        let targets = selectedItems()
        guard !targets.isEmpty else { return }

        let firstSelectedRow = tableView.selectedRowIndexes.min() ?? 0
        let urls = targets.map(\.url)

        NSWorkspace.shared.recycle(urls) { [weak self] _, error in
            let hadError = error != nil
            Task { @MainActor [weak self] in
                guard let self else { return }
                if hadError {
                    NSSound.beep()
                }
                self.refresh(keepSelection: false)
                if !self.items.isEmpty {
                    let nextRow = min(firstSelectedRow, self.items.count - 1)
                    self.tableView.selectRowIndexes(IndexSet(integer: nextRow), byExtendingSelection: false)
                    self.tableView.scrollRowToVisible(nextRow)
                    self.syncQuickLookIfVisible()
                }
            }
        }
    }

    private func buildContextMenu(for row: Int) -> NSMenu? {
        guard row >= 0, row < items.count else { return nil }
        let count = selectedItems().count

        let menu = NSMenu()

        let quickLookItem = NSMenuItem(
            title: count > 1 ? "Quick Look (\(count) items)" : "Quick Look",
            action: #selector(contextQuickLook(_:)),
            keyEquivalent: " "
        )
        quickLookItem.keyEquivalentModifierMask = []
        quickLookItem.target = self
        menu.addItem(quickLookItem)

        let openItem = NSMenuItem(
            title: count > 1 ? "Open (\(count) items)" : "Open",
            action: #selector(contextOpen(_:)),
            keyEquivalent: "\r"
        )
        openItem.keyEquivalentModifierMask = []
        openItem.target = self
        menu.addItem(openItem)

        let revealItem = NSMenuItem(
            title: "Reveal in Finder",
            action: #selector(contextRevealInFinder(_:)),
            keyEquivalent: ""
        )
        revealItem.target = self
        menu.addItem(revealItem)

        let copyItem = NSMenuItem(
            title: count > 1 ? "Copy \(count) Files" : "Copy File",
            action: #selector(contextCopy(_:)),
            keyEquivalent: "c"
        )
        copyItem.target = self
        menu.addItem(copyItem)

        menu.addItem(.separator())

        let trashItem = NSMenuItem(
            title: count > 1 ? "Move \(count) Items to Trash" : "Move to Trash",
            action: #selector(contextMoveToTrash(_:)),
            keyEquivalent: "\u{08}"
        )
        trashItem.keyEquivalentModifierMask = [.command]
        trashItem.target = self
        menu.addItem(trashItem)

        return menu
    }

    @objc private func contextQuickLook(_ sender: Any?) {
        toggleQuickLook()
    }

    @objc private func contextOpen(_ sender: Any?) {
        openSelected()
    }

    @objc private func contextRevealInFinder(_ sender: Any?) {
        let urls = selectedItems().map(\.url)
        guard !urls.isEmpty else { return }
        closeQuickLookIfVisible()
        NSWorkspace.shared.activateFileViewerSelecting(urls)
        onRequestClosePopover?()
    }

    @objc private func contextCopy(_ sender: Any?) {
        copySelected()
    }

    @objc private func contextMoveToTrash(_ sender: Any?) {
        trashSelected()
    }

    // MARK: - Quick Look

    private var currentPreviewItems: [FileItem] {
        let selected = selectedItems()
        return selected.count > 1 ? selected : items
    }

    private func preferredPreviewIndex(for previewItems: [FileItem]) -> Int {
        guard !previewItems.isEmpty else { return 0 }
        if tableView.selectedRowIndexes.count > 1 {
            return 0
        }
        return max(0, min(tableView.selectedRow, previewItems.count - 1))
    }

    private func ensureQuickLookAbovePopover(_ panel: QLPreviewPanel) {
        if let popoverWindow = view.window, popoverWindow.level.rawValue > NSWindow.Level.floating.rawValue {
            popoverWindow.level = .floating
        }
        let popoverLevel = view.window?.level.rawValue ?? NSWindow.Level.floating.rawValue
        let targetLevel = max(popoverLevel + 1, NSWindow.Level.modalPanel.rawValue)
        panel.level = NSWindow.Level(rawValue: targetLevel)
    }

    func toggleQuickLook() {
        guard !items.isEmpty else { return }

        if tableView.selectedRow < 0 {
            tableView.selectRowIndexes(IndexSet(integer: 0), byExtendingSelection: false)
        }
        let previewItems = currentPreviewItems
        guard !previewItems.isEmpty else { return }

        if QLPreviewPanel.sharedPreviewPanelExists(), QLPreviewPanel.shared().isVisible {
            QLPreviewPanel.shared().orderOut(nil)
            view.window?.makeFirstResponder(tableView)
            return
        }

        guard let panel = QLPreviewPanel.shared() else { return }
        panel.updateController()
        panel.dataSource = self
        panel.delegate = self
        panel.currentPreviewItemIndex = preferredPreviewIndex(for: previewItems)
        panel.reloadData()
        ensureQuickLookAbovePopover(panel)
        panel.makeKeyAndOrderFront(nil)
        ensureQuickLookAbovePopover(panel)
        Task { @MainActor [weak self] in
            guard let self,
                  QLPreviewPanel.sharedPreviewPanelExists(),
                  let sharedPanel = QLPreviewPanel.shared(),
                  sharedPanel.isVisible
            else { return }
            self.ensureQuickLookAbovePopover(sharedPanel)
        }
    }

    private func syncQuickLookIfVisible() {
        guard QLPreviewPanel.sharedPreviewPanelExists(),
              QLPreviewPanel.shared().isVisible
        else { return }

        let panel = QLPreviewPanel.shared()!
        let previewItems = currentPreviewItems
        if previewItems.isEmpty {
            panel.orderOut(nil)
            return
        }

        panel.currentPreviewItemIndex = preferredPreviewIndex(for: previewItems)
        panel.reloadData()
        ensureQuickLookAbovePopover(panel)
    }

    nonisolated override func acceptsPreviewPanelControl(_ panel: QLPreviewPanel!) -> Bool {
        true
    }

    nonisolated override func beginPreviewPanelControl(_ panel: QLPreviewPanel!) {
        MainActor.assumeIsolated {
            panel.dataSource = self
            panel.delegate = self
            let previewItems = currentPreviewItems
            if !previewItems.isEmpty {
                panel.currentPreviewItemIndex = preferredPreviewIndex(for: previewItems)
            }
            ensureQuickLookAbovePopover(panel)
        }
    }

    nonisolated override func endPreviewPanelControl(_ panel: QLPreviewPanel!) {
        MainActor.assumeIsolated {
            panel.dataSource = nil
            panel.delegate = nil
        }
    }
}

// MARK: - NSTableViewDataSource & NSTableViewDelegate

extension PopoverViewController: NSTableViewDataSource, NSTableViewDelegate {
    func numberOfRows(in tableView: NSTableView) -> Int {
        items.count
    }

    func tableView(_ tableView: NSTableView, viewFor tableColumn: NSTableColumn?, row: Int) -> NSView? {
        guard row >= 0, row < items.count else { return nil }
        let item = items[row]

        let cell: FileRowView
        if let reused = tableView.makeView(withIdentifier: FileRowView.reuseIdentifier, owner: self) as? FileRowView {
            cell = reused
        } else {
            cell = FileRowView()
            cell.identifier = FileRowView.reuseIdentifier
        }

        let placeholder = thumbnailService.placeholderIcon(for: item.url)
        cell.configure(with: item, placeholderIcon: placeholder)

        if let cached = thumbnailService.cachedThumbnail(for: item) {
            cell.setIcon(cached, isThumbnail: true)
        } else {
            let scale = view.window?.backingScaleFactor ?? NSScreen.main?.backingScaleFactor ?? 2.0
            let targetURL = item.url
            Task { [weak self, weak cell] in
                guard let self else { return }
                let thumb = await self.thumbnailService.thumbnail(
                    for: item,
                    size: CGSize(width: 36, height: 36),
                    scale: scale
                )
                guard let thumb, let cell, cell.representedURL == targetURL else { return }
                cell.setIcon(thumb, isThumbnail: true)
            }
        }

        return cell
    }

    func tableViewSelectionDidChange(_ notification: Notification) {
        updateFooter()
        syncQuickLookIfVisible()
    }

    func tableView(_ tableView: NSTableView, pasteboardWriterForRow row: Int) -> (any NSPasteboardWriting)? {
        guard row >= 0, row < items.count else { return nil }
        return items[row].url as NSURL
    }

    func tableView(
        _ tableView: NSTableView,
        draggingSession session: NSDraggingSession,
        willBeginAt screenPoint: NSPoint,
        forRowIndexes rowIndexes: IndexSet
    ) {
        isDragging = true
    }

    func tableView(
        _ tableView: NSTableView,
        draggingSession session: NSDraggingSession,
        endedAt screenPoint: NSPoint,
        operation: NSDragOperation
    ) {
        isDragging = false
        if operation == .move || operation == .delete {
            refresh(keepSelection: false)
        }
    }
}

// MARK: - QLPreviewPanelDataSource & QLPreviewPanelDelegate

extension PopoverViewController: QLPreviewPanelDataSource, QLPreviewPanelDelegate {
    nonisolated func numberOfPreviewItems(in panel: QLPreviewPanel!) -> Int {
        MainActor.assumeIsolated {
            currentPreviewItems.count
        }
    }

    nonisolated func previewPanel(_ panel: QLPreviewPanel!, previewItemAt index: Int) -> (any QLPreviewItem)! {
        MainActor.assumeIsolated {
            let previewItems = currentPreviewItems
            guard index >= 0, index < previewItems.count else { return nil }
            return previewItems[index].url as NSURL
        }
    }

    nonisolated func previewPanel(_ panel: QLPreviewPanel!, handle event: NSEvent!) -> Bool {
        guard let event, event.type == .keyDown else { return false }
        let keyCode = event.keyCode
        let modifiers = event.modifierFlags.intersection([.command, .shift, .option, .control])

        return MainActor.assumeIsolated {
            if keyCode == 51 || keyCode == 117 {
                if modifiers == .command || modifiers == .shift {
                    trashSelected()
                    return true
                }
            }

            switch keyCode {
            case 125: // Down arrow
                if tableView.selectedRowIndexes.count > 1 {
                    let previewCount = currentPreviewItems.count
                    if previewCount > 0 {
                        panel.currentPreviewItemIndex = min(previewCount - 1, panel.currentPreviewItemIndex + 1)
                        panel.reloadData()
                    }
                } else {
                    moveSelection(delta: 1, panel: panel)
                }
                return true
            case 126: // Up arrow
                if tableView.selectedRowIndexes.count > 1 {
                    if !currentPreviewItems.isEmpty {
                        panel.currentPreviewItemIndex = max(0, panel.currentPreviewItemIndex - 1)
                        panel.reloadData()
                    }
                } else {
                    moveSelection(delta: -1, panel: panel)
                }
                return true
            case 49, 53: // Space / Escape
                panel.orderOut(nil)
                view.window?.makeFirstResponder(tableView)
                return true
            default:
                return false
            }
        }
    }

    private func moveSelection(delta: Int, panel: QLPreviewPanel) {
        guard !items.isEmpty else { return }
        let current = tableView.selectedRow >= 0 ? tableView.selectedRow : 0
        let next = max(0, min(items.count - 1, current + delta))
        tableView.selectRowIndexes(IndexSet(integer: next), byExtendingSelection: false)
        tableView.scrollRowToVisible(next)
        panel.currentPreviewItemIndex = next
        panel.reloadData()
    }

    nonisolated func previewPanel(_ panel: QLPreviewPanel!, sourceFrameOnScreenFor item: (any QLPreviewItem)!) -> NSRect {
        let itemURL = item?.previewItemURL
        return MainActor.assumeIsolated {
            guard let itemURL,
                  let row = items.firstIndex(where: { $0.url == itemURL }),
                  let rowView = tableView.view(atColumn: 0, row: row, makeIfNecessary: false) as? FileRowView,
                  let window = rowView.window
            else {
                return .zero
            }

            let rectInWindow = rowView.convert(rowView.thumbnailRectInSelf(), to: nil)
            return window.convertToScreen(rectInWindow)
        }
    }
}
