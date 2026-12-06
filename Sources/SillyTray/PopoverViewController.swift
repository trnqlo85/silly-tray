import AppKit
import SillyTrayCore
@preconcurrency import QuickLookUI
import ServiceManagement

@MainActor
final class PopoverViewController: NSViewController {
    private static let popoverWidth: CGFloat = 412
    private static let updateBannerHeight: CGFloat = 32

    private let settings: AppSettings
    private let thumbnailService = ThumbnailService()

    private let brandBar = SteppedBrandBarView()
    private let pinButton = NSButton()
    private let segmentedControl = NSSegmentedControl()
    private let windowModeButton = NSButton()
    private let settingsButton = NSButton()
    private let updateBannerView = NSView()
    private let updateBannerLabel = NSTextField(labelWithString: "")
    private let updateBannerActionButton = NSButton(title: "", target: nil, action: nil)
    private let updateBannerDismissButton = NSButton()
    private let updateBannerSeparator = NSBox()
    private var updateBannerHeightConstraint: NSLayoutConstraint?
    private let scrollView = NonDraggableScrollView()
    private let tableView = FileTableView()
    private let emptyContainer = NSView()
    private let emptyIconView = NSImageView()
    private let emptyTitleLabel = NSTextField(labelWithString: "")
    private let emptySubtitleLabel = NSTextField(wrappingLabelWithString: "")
    private let emptyPrimaryButton = NSButton(title: "", target: nil, action: nil)
    private let emptySecondaryButton = NSButton(title: "", target: nil, action: nil)
    private let footerLabel = NSTextField(labelWithString: "")
    private let openFolderButton = NSButton(title: "", target: nil, action: nil)

    private var items: [FileItem] = []
    private var totalCount: Int = 0
    private var isPermissionDenied: Bool = false
    private var errorMessage: String?
    private var availableUpdate: GitHubRelease?
    private var isFloatingPresentation = false

    private var l10n: L10n {
        L10n(language: settings.language)
    }

    private(set) var isDragging: Bool = false
    var onRequestCloseTray: ((_ force: Bool) -> Void)?
    var onRequestPopOut: (() -> Void)?
    var onRequestDockToMenuBar: (() -> Void)?
    var onWindowModeChanged: ((WindowMode) -> Void)?
    var onFloatingPinnedChanged: ((Bool) -> Void)?
    var onPreferredSizeChanged: ((NSSize) -> Void)?
    var onShortcutSettingsChanged: (() -> Void)?
    var onRequestCustomizeShortcut: (() -> Void)?
    var onMenuBarIconStyleChanged: (() -> Void)?
    var onLanguageChanged: (() -> Void)?
    var onRequestQuit: (() -> Void)?
    var onRequestCheckForUpdates: (() -> Void)?
    var onRequestShowAvailableUpdate: ((GitHubRelease) -> Void)?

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
            errorMessage = l10n.couldNotLocateFolder(l10n.tabTitle(tab))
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

    func setAvailableUpdate(_ release: GitHubRelease?) {
        availableUpdate = release
        if isViewLoaded {
            updateBannerState()
        }
    }

    func setPresentationState(isFloating: Bool, isPinned: Bool) {
        isFloatingPresentation = isFloating
        pinButton.isHidden = !isFloating
        updateHeaderButtons(isPinned: isPinned)
    }

    private func updateHeaderButtons(isPinned: Bool? = nil) {
        let strings = l10n
        let pinned = isPinned ?? settings.isFloatingPinned

        let pinSymbol = pinned ? "pin.fill" : "pin"
        let pinTooltip = pinned ? strings.unpinWindowTooltip : strings.pinWindowTooltip
        pinButton.image = NSImage(systemSymbolName: pinSymbol, accessibilityDescription: pinTooltip)
        pinButton.toolTip = pinTooltip
        pinButton.contentTintColor = pinned
            ? NSColor(name: nil) { appearance in
                let isDark = appearance.bestMatch(from: [.darkAqua, .aqua]) == .darkAqua
                return isDark
                    ? NSColor(srgbRed: 0x7A / 255.0, green: 0xAC / 255.0, blue: 0xB2 / 255.0, alpha: 1)
                    : NSColor(srgbRed: 0x24 / 255.0, green: 0x70 / 255.0, blue: 0x9D / 255.0, alpha: 1)
            }
            : .secondaryLabelColor

        let modeSymbol = isFloatingPresentation
            ? "menubar.arrow.up.rectangle"
            : "menubar.arrow.down.rectangle"
        let modeTooltip = isFloatingPresentation
            ? strings.dockToMenuBarTooltip
            : strings.popOutTooltip
        windowModeButton.image = NSImage(systemSymbolName: modeSymbol, accessibilityDescription: modeTooltip)
        windowModeButton.toolTip = modeTooltip
    }

    func applyLocalizedStrings() {
        let strings = l10n

        for (index, tab) in FolderTab.allCases.enumerated() {
            let title = strings.tabTitle(tab)
            segmentedControl.setLabel(title, forSegment: index)
            if let img = NSImage(systemSymbolName: tab.symbolName, accessibilityDescription: title) {
                segmentedControl.setImage(img, forSegment: index)
            }
        }

        settingsButton.image = NSImage(
            systemSymbolName: "gearshape",
            accessibilityDescription: strings.settingsTooltip
        )
        settingsButton.toolTip = strings.settingsTooltip
        updateHeaderButtons()
        openFolderButton.title = strings.openFolderButton
        emptySecondaryButton.title = strings.retry

        updateBannerState()
        updateEmptyState()
        updateFooter()
        tableView.reloadData()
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
            let title = l10n.tabTitle(tab)
            segmentedControl.setLabel(title, forSegment: index)
            if let img = NSImage(systemSymbolName: tab.symbolName, accessibilityDescription: title) {
                segmentedControl.setImage(img, forSegment: index)
            }
            segmentedControl.setWidth(132, forSegment: index)
        }
        segmentedControl.selectedSegment = settings.selectedTab == .downloads ? 0 : 1

        pinButton.translatesAutoresizingMaskIntoConstraints = false
        pinButton.bezelStyle = .texturedRounded
        pinButton.isBordered = false
        pinButton.imagePosition = .imageOnly
        pinButton.isHidden = !isFloatingPresentation
        pinButton.target = self
        pinButton.action = #selector(togglePinButton(_:))

        windowModeButton.translatesAutoresizingMaskIntoConstraints = false
        windowModeButton.bezelStyle = .texturedRounded
        windowModeButton.isBordered = false
        windowModeButton.imagePosition = .imageOnly
        windowModeButton.contentTintColor = .secondaryLabelColor
        windowModeButton.target = self
        windowModeButton.action = #selector(toggleWindowModeButton(_:))

        settingsButton.translatesAutoresizingMaskIntoConstraints = false
        settingsButton.bezelStyle = .texturedRounded
        settingsButton.isBordered = false
        settingsButton.image = NSImage(
            systemSymbolName: "gearshape",
            accessibilityDescription: l10n.settingsTooltip
        )
        settingsButton.imagePosition = .imageOnly
        settingsButton.toolTip = l10n.settingsTooltip
        settingsButton.target = self
        settingsButton.action = #selector(openSettingsMenu(_:))

        let topBar = NSView()
        topBar.translatesAutoresizingMaskIntoConstraints = false
        topBar.addSubview(pinButton)
        topBar.addSubview(segmentedControl)
        topBar.addSubview(windowModeButton)
        topBar.addSubview(settingsButton)

        let topSeparator = makeSeparator()
        let bottomSeparator = makeSeparator()

        // Inline Update Banner
        updateBannerView.translatesAutoresizingMaskIntoConstraints = false
        updateBannerView.wantsLayer = true
        updateBannerView.layer?.backgroundColor = NSColor(name: nil) { appearance in
            let isDark = appearance.bestMatch(from: [.darkAqua, .aqua]) == .darkAqua
            return isDark
                ? NSColor(srgbRed: 0x7A / 255.0, green: 0xAC / 255.0, blue: 0xB2 / 255.0, alpha: 0.16)
                : NSColor(srgbRed: 0x24 / 255.0, green: 0x70 / 255.0, blue: 0x9D / 255.0, alpha: 0.12)
        }.cgColor
        updateBannerView.isHidden = true

        updateBannerLabel.translatesAutoresizingMaskIntoConstraints = false
        updateBannerLabel.font = .systemFont(ofSize: 11, weight: .medium)
        updateBannerLabel.textColor = .labelColor
        updateBannerLabel.lineBreakMode = .byTruncatingTail
        updateBannerLabel.setContentCompressionResistancePriority(.defaultLow, for: .horizontal)

        updateBannerActionButton.translatesAutoresizingMaskIntoConstraints = false
        updateBannerActionButton.bezelStyle = .inline
        updateBannerActionButton.isBordered = false
        updateBannerActionButton.font = .systemFont(ofSize: 11, weight: .semibold)
        updateBannerActionButton.contentTintColor = NSColor(name: nil) { appearance in
            let isDark = appearance.bestMatch(from: [.darkAqua, .aqua]) == .darkAqua
            return isDark
                ? NSColor(srgbRed: 0x7A / 255.0, green: 0xAC / 255.0, blue: 0xB2 / 255.0, alpha: 1)
                : NSColor(srgbRed: 0x24 / 255.0, green: 0x70 / 255.0, blue: 0x9D / 255.0, alpha: 1)
        }
        updateBannerActionButton.setContentCompressionResistancePriority(.required, for: .horizontal)
        updateBannerActionButton.target = self
        updateBannerActionButton.action = #selector(openUpdateBanner(_:))

        updateBannerDismissButton.translatesAutoresizingMaskIntoConstraints = false
        updateBannerDismissButton.bezelStyle = .inline
        updateBannerDismissButton.isBordered = false
        updateBannerDismissButton.image = NSImage(
            systemSymbolName: "xmark",
            accessibilityDescription: l10n.updateBannerDismissTooltip
        )
        updateBannerDismissButton.symbolConfiguration = NSImage.SymbolConfiguration(pointSize: 10, weight: .semibold)
        updateBannerDismissButton.contentTintColor = .secondaryLabelColor
        updateBannerDismissButton.toolTip = l10n.updateBannerDismissTooltip
        updateBannerDismissButton.target = self
        updateBannerDismissButton.action = #selector(dismissUpdateBanner(_:))

        updateBannerSeparator.translatesAutoresizingMaskIntoConstraints = false
        updateBannerSeparator.boxType = .separator

        updateBannerView.addSubview(updateBannerLabel)
        updateBannerView.addSubview(updateBannerActionButton)
        updateBannerView.addSubview(updateBannerDismissButton)
        updateBannerView.addSubview(updateBannerSeparator)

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
        openFolderButton.setContentCompressionResistancePriority(.required, for: .horizontal)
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
        view.addSubview(updateBannerView)
        view.addSubview(scrollView)
        view.addSubview(emptyContainer)
        view.addSubview(bottomSeparator)
        view.addSubview(footerBar)

        let bannerHeight = updateBannerView.heightAnchor.constraint(equalToConstant: 0)
        updateBannerHeightConstraint = bannerHeight

        NSLayoutConstraint.activate([
            brandBar.topAnchor.constraint(equalTo: view.topAnchor),
            brandBar.leadingAnchor.constraint(equalTo: view.leadingAnchor),
            brandBar.trailingAnchor.constraint(equalTo: view.trailingAnchor),
            brandBar.heightAnchor.constraint(equalToConstant: 3),

            topBar.topAnchor.constraint(equalTo: brandBar.bottomAnchor, constant: 9),
            topBar.leadingAnchor.constraint(equalTo: view.leadingAnchor, constant: 12),
            topBar.trailingAnchor.constraint(equalTo: view.trailingAnchor, constant: -12),
            topBar.heightAnchor.constraint(equalToConstant: 28),

            pinButton.leadingAnchor.constraint(equalTo: topBar.leadingAnchor),
            pinButton.centerYAnchor.constraint(equalTo: topBar.centerYAnchor),
            pinButton.widthAnchor.constraint(equalToConstant: 26),
            pinButton.heightAnchor.constraint(equalToConstant: 26),

            segmentedControl.centerXAnchor.constraint(equalTo: topBar.centerXAnchor),
            segmentedControl.centerYAnchor.constraint(equalTo: topBar.centerYAnchor),

            windowModeButton.trailingAnchor.constraint(equalTo: settingsButton.leadingAnchor, constant: -4),
            windowModeButton.centerYAnchor.constraint(equalTo: topBar.centerYAnchor),
            windowModeButton.widthAnchor.constraint(equalToConstant: 26),
            windowModeButton.heightAnchor.constraint(equalToConstant: 26),

            settingsButton.trailingAnchor.constraint(equalTo: topBar.trailingAnchor),
            settingsButton.centerYAnchor.constraint(equalTo: topBar.centerYAnchor),
            settingsButton.widthAnchor.constraint(equalToConstant: 26),
            settingsButton.heightAnchor.constraint(equalToConstant: 26),

            topSeparator.topAnchor.constraint(equalTo: topBar.bottomAnchor, constant: 10),
            topSeparator.leadingAnchor.constraint(equalTo: view.leadingAnchor),
            topSeparator.trailingAnchor.constraint(equalTo: view.trailingAnchor),

            updateBannerView.topAnchor.constraint(equalTo: topSeparator.bottomAnchor),
            updateBannerView.leadingAnchor.constraint(equalTo: view.leadingAnchor),
            updateBannerView.trailingAnchor.constraint(equalTo: view.trailingAnchor),
            bannerHeight,

            updateBannerLabel.leadingAnchor.constraint(equalTo: updateBannerView.leadingAnchor, constant: 12),
            updateBannerLabel.centerYAnchor.constraint(equalTo: updateBannerView.centerYAnchor),
            updateBannerLabel.trailingAnchor.constraint(lessThanOrEqualTo: updateBannerActionButton.leadingAnchor, constant: -8),

            updateBannerActionButton.trailingAnchor.constraint(equalTo: updateBannerDismissButton.leadingAnchor, constant: -6),
            updateBannerActionButton.centerYAnchor.constraint(equalTo: updateBannerView.centerYAnchor),

            updateBannerDismissButton.trailingAnchor.constraint(equalTo: updateBannerView.trailingAnchor, constant: -10),
            updateBannerDismissButton.centerYAnchor.constraint(equalTo: updateBannerView.centerYAnchor),
            updateBannerDismissButton.widthAnchor.constraint(equalToConstant: 18),
            updateBannerDismissButton.heightAnchor.constraint(equalToConstant: 18),

            updateBannerSeparator.leadingAnchor.constraint(equalTo: updateBannerView.leadingAnchor),
            updateBannerSeparator.trailingAnchor.constraint(equalTo: updateBannerView.trailingAnchor),
            updateBannerSeparator.bottomAnchor.constraint(equalTo: updateBannerView.bottomAnchor),

            scrollView.topAnchor.constraint(equalTo: updateBannerView.bottomAnchor),
            scrollView.leadingAnchor.constraint(equalTo: view.leadingAnchor),
            scrollView.trailingAnchor.constraint(equalTo: view.trailingAnchor),
            scrollView.bottomAnchor.constraint(equalTo: bottomSeparator.topAnchor),

            emptyContainer.topAnchor.constraint(equalTo: updateBannerView.bottomAnchor),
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

        applyLocalizedStrings()
    }

    private func updateBannerState() {
        let strings = l10n
        if let release = availableUpdate,
           settings.dismissedUpdateVersion != release.version.description
        {
            updateBannerLabel.stringValue = strings.updateBannerTitle(release.version.description)
            updateBannerActionButton.title = strings.updateBannerAction
            updateBannerDismissButton.toolTip = strings.updateBannerDismissTooltip
            updateBannerDismissButton.image = NSImage(
                systemSymbolName: "xmark",
                accessibilityDescription: strings.updateBannerDismissTooltip
            )
            updateBannerView.isHidden = false
            updateBannerHeightConstraint?.constant = Self.updateBannerHeight
        } else {
            updateBannerView.isHidden = true
            updateBannerHeightConstraint?.constant = 0
        }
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
        let strings = l10n
        if isPermissionDenied {
            scrollView.isHidden = true
            emptyContainer.isHidden = false
            emptyIconView.image = NSImage(
                systemSymbolName: "lock.shield",
                accessibilityDescription: strings.permissionRequiredAccessibility
            )
            emptyTitleLabel.stringValue = strings.folderAccessNeededTitle
            emptySubtitleLabel.stringValue = strings.folderAccessNeededSubtitle(
                strings.tabTitle(settings.selectedTab)
            )
            emptyPrimaryButton.title = strings.openPrivacySettings
            emptyPrimaryButton.isHidden = false
            emptySecondaryButton.isHidden = false
            return
        }

        if let errorMessage, items.isEmpty {
            scrollView.isHidden = true
            emptyContainer.isHidden = false
            emptyIconView.image = NSImage(
                systemSymbolName: "exclamationmark.triangle",
                accessibilityDescription: strings.errorAccessibility
            )
            emptyTitleLabel.stringValue = strings.couldNotReadFolderTitle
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
                accessibilityDescription: strings.emptyAccessibility
            )
            let tab = settings.selectedTab
            emptyTitleLabel.stringValue = tab == .downloads
                ? strings.noFilesInDownloads
                : strings.noFilesOnDesktop
            emptySubtitleLabel.stringValue = strings.emptySubtitle
            emptyPrimaryButton.isHidden = true
            emptySecondaryButton.isHidden = true
            return
        }

        scrollView.isHidden = false
        emptyContainer.isHidden = true
    }

    private func updateFooter() {
        let strings = l10n
        if isPermissionDenied {
            footerLabel.stringValue = strings.permissionRequiredFooter
            return
        }
        if items.isEmpty {
            footerLabel.stringValue = strings.zeroItemsFooter
            return
        }
        let selectedCount = tableView.selectedRowIndexes.count
        if selectedCount > 1 {
            footerLabel.stringValue = strings.selectedFooter(selectedCount)
            return
        }
        if totalCount > items.count {
            footerLabel.stringValue = strings.showingOfTotalFooter(shown: items.count, total: totalCount)
        } else {
            footerLabel.stringValue = strings.itemCountFooter(items.count)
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
        let strings = l10n
        let menu = NSMenu()

        let header = NSMenuItem(title: strings.itemsToShow, action: nil, keyEquivalent: "")
        header.isEnabled = false
        menu.addItem(header)

        for mode in DisplayMode.allCases {
            let item = NSMenuItem(
                title: strings.displayModeTitle(mode),
                action: #selector(selectDisplayMode(_:)),
                keyEquivalent: ""
            )
            item.target = self
            item.representedObject = mode.rawValue
            item.state = settings.displayMode == mode ? .on : .off
            menu.addItem(item)
        }

        menu.addItem(.separator())

        let windowStyleItem = NSMenuItem(title: strings.windowStyleMenuTitle, action: nil, keyEquivalent: "")
        let windowStyleSubmenu = NSMenu()

        let popoverModeItem = NSMenuItem(
            title: strings.windowStylePopover,
            action: #selector(selectWindowMode(_:)),
            keyEquivalent: ""
        )
        popoverModeItem.target = self
        popoverModeItem.representedObject = WindowMode.popover.rawValue
        popoverModeItem.state = settings.windowMode == .popover ? .on : .off
        windowStyleSubmenu.addItem(popoverModeItem)

        let floatingModeItem = NSMenuItem(
            title: strings.windowStyleFloating,
            action: #selector(selectWindowMode(_:)),
            keyEquivalent: ""
        )
        floatingModeItem.target = self
        floatingModeItem.representedObject = WindowMode.floating.rawValue
        floatingModeItem.state = settings.windowMode == .floating ? .on : .off
        windowStyleSubmenu.addItem(floatingModeItem)

        windowStyleSubmenu.addItem(.separator())

        let pinFloatingItem = NSMenuItem(
            title: strings.pinFloatingWindow,
            action: #selector(togglePinFloatingWindow(_:)),
            keyEquivalent: ""
        )
        pinFloatingItem.target = self
        pinFloatingItem.state = settings.isFloatingPinned ? .on : .off
        windowStyleSubmenu.addItem(pinFloatingItem)

        windowStyleItem.submenu = windowStyleSubmenu
        menu.addItem(windowStyleItem)

        let shortcutItem = NSMenuItem(title: strings.keyboardShortcutMenuTitle, action: nil, keyEquivalent: "")
        let shortcutSubmenu = NSMenu()

        let enableShortcutItem = NSMenuItem(
            title: strings.enableGlobalShortcut,
            action: #selector(toggleGlobalShortcutEnabled(_:)),
            keyEquivalent: ""
        )
        enableShortcutItem.target = self
        enableShortcutItem.state = settings.isGlobalShortcutEnabled ? .on : .off
        shortcutSubmenu.addItem(enableShortcutItem)
        shortcutSubmenu.addItem(.separator())

        let currentShortcut = settings.globalShortcut
        for (index, preset) in GlobalShortcut.presets.enumerated() {
            let item = NSMenuItem(
                title: strings.shortcutPresetTitle(preset.displayString, isDefault: preset == .defaultShortcut),
                action: #selector(selectShortcutPreset(_:)),
                keyEquivalent: ""
            )
            item.target = self
            item.tag = index
            item.isEnabled = settings.isGlobalShortcutEnabled
            item.state = currentShortcut == preset ? .on : .off
            shortcutSubmenu.addItem(item)
        }

        shortcutSubmenu.addItem(.separator())

        let isCustomShortcut = !GlobalShortcut.presets.contains(currentShortcut)
        let customizeTitle = isCustomShortcut
            ? "\(strings.customizeShortcutMenuItem) (\(currentShortcut.displayString))"
            : strings.customizeShortcutMenuItem
        let customizeItem = NSMenuItem(
            title: customizeTitle,
            action: #selector(customizeGlobalShortcut(_:)),
            keyEquivalent: ""
        )
        customizeItem.target = self
        customizeItem.isEnabled = settings.isGlobalShortcutEnabled
        customizeItem.state = isCustomShortcut ? .on : .off
        shortcutSubmenu.addItem(customizeItem)

        let resetShortcutItem = NSMenuItem(
            title: strings.resetShortcutToDefault,
            action: #selector(resetGlobalShortcut(_:)),
            keyEquivalent: ""
        )
        resetShortcutItem.target = self
        resetShortcutItem.isEnabled = currentShortcut != .defaultShortcut
        shortcutSubmenu.addItem(resetShortcutItem)

        shortcutItem.submenu = shortcutSubmenu
        menu.addItem(shortcutItem)

        let coloredIconItem = NSMenuItem(
            title: strings.coloredMenuBarIcon,
            action: #selector(toggleColoredMenuBarIcon(_:)),
            keyEquivalent: ""
        )
        coloredIconItem.target = self
        coloredIconItem.state = settings.useColoredMenuBarIcon ? .on : .off
        menu.addItem(coloredIconItem)

        menu.addItem(.separator())

        let languageItem = NSMenuItem(title: strings.languageMenuTitle, action: nil, keyEquivalent: "")
        let languageSubmenu = NSMenu()

        let systemLangItem = NSMenuItem(
            title: strings.systemDefaultLanguage,
            action: #selector(selectLanguage(_:)),
            keyEquivalent: ""
        )
        systemLangItem.target = self
        systemLangItem.representedObject = AppLanguage.system.rawValue
        systemLangItem.state = settings.language == .system ? .on : .off
        languageSubmenu.addItem(systemLangItem)
        languageSubmenu.addItem(.separator())

        for lang in AppLanguage.supportedLanguages {
            let item = NSMenuItem(
                title: lang.nativeName,
                action: #selector(selectLanguage(_:)),
                keyEquivalent: ""
            )
            item.target = self
            item.representedObject = lang.rawValue
            item.state = settings.language == lang ? .on : .off
            languageSubmenu.addItem(item)
        }
        languageItem.submenu = languageSubmenu
        menu.addItem(languageItem)

        let openFinderItem = NSMenuItem(
            title: strings.openFolderInFinder(strings.tabTitle(settings.selectedTab)),
            action: #selector(openActiveFolderInFinder(_:)),
            keyEquivalent: ""
        )
        openFinderItem.target = self
        menu.addItem(openFinderItem)

        let launchItem = NSMenuItem(
            title: strings.launchAtLogin,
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

        if let release = availableUpdate {
            let updateItem = NSMenuItem(
                title: strings.updateAvailableMenuItem(release.version.description),
                action: #selector(showAvailableUpdate(_:)),
                keyEquivalent: ""
            )
            updateItem.target = self
            menu.addItem(updateItem)
        } else {
            let checkUpdatesItem = NSMenuItem(
                title: strings.checkForUpdates,
                action: #selector(checkForUpdates(_:)),
                keyEquivalent: ""
            )
            checkUpdatesItem.target = self
            menu.addItem(checkUpdatesItem)
        }

        let autoUpdateItem = NSMenuItem(
            title: strings.checkUpdatesAutomatically,
            action: #selector(toggleAutoCheckForUpdates(_:)),
            keyEquivalent: ""
        )
        autoUpdateItem.target = self
        autoUpdateItem.state = settings.autoCheckForUpdates ? .on : .off
        menu.addItem(autoUpdateItem)

        menu.addItem(.separator())

        let quitItem = NSMenuItem(
            title: strings.quitApp,
            action: #selector(quitApp(_:)),
            keyEquivalent: "q"
        )
        quitItem.target = self
        menu.addItem(quitItem)

        let origin = NSPoint(x: 0, y: sender.bounds.height + 4)
        menu.popUp(positioning: nil, at: origin, in: sender)
    }

    @objc private func togglePinButton(_ sender: Any?) {
        let next = !settings.isFloatingPinned
        settings.isFloatingPinned = next
        updateHeaderButtons(isPinned: next)
        onFloatingPinnedChanged?(next)
    }

    @objc private func toggleWindowModeButton(_ sender: Any?) {
        if isFloatingPresentation {
            onRequestDockToMenuBar?()
        } else {
            onRequestPopOut?()
        }
    }

    @objc private func selectWindowMode(_ sender: NSMenuItem) {
        guard let raw = sender.representedObject as? String,
              let mode = WindowMode(rawValue: raw)
        else { return }

        settings.windowMode = mode
        onWindowModeChanged?(mode)
    }

    @objc private func togglePinFloatingWindow(_ sender: NSMenuItem) {
        let next = !settings.isFloatingPinned
        settings.isFloatingPinned = next
        updateHeaderButtons(isPinned: next)
        onFloatingPinnedChanged?(next)
    }

    @objc private func toggleGlobalShortcutEnabled(_ sender: NSMenuItem) {
        settings.isGlobalShortcutEnabled.toggle()
        onShortcutSettingsChanged?()
    }

    @objc private func selectShortcutPreset(_ sender: NSMenuItem) {
        guard sender.tag >= 0, sender.tag < GlobalShortcut.presets.count else { return }
        settings.globalShortcut = GlobalShortcut.presets[sender.tag]
        onShortcutSettingsChanged?()
    }

    @objc private func customizeGlobalShortcut(_ sender: NSMenuItem) {
        onRequestCustomizeShortcut?()
    }

    @objc private func resetGlobalShortcut(_ sender: NSMenuItem) {
        settings.globalShortcut = .defaultShortcut
        onShortcutSettingsChanged?()
    }

    @objc private func toggleColoredMenuBarIcon(_ sender: NSMenuItem) {
        settings.useColoredMenuBarIcon.toggle()
        onMenuBarIconStyleChanged?()
    }

    @objc private func selectDisplayMode(_ sender: NSMenuItem) {
        guard let raw = sender.representedObject as? String,
              let mode = DisplayMode(rawValue: raw)
        else { return }

        settings.displayMode = mode
        updatePreferredSize()
        onPreferredSizeChanged?(preferredContentSize)
        refresh(keepSelection: true)
    }

    @objc private func selectLanguage(_ sender: NSMenuItem) {
        guard let raw = sender.representedObject as? String,
              let language = AppLanguage(rawValue: raw)
        else { return }

        settings.language = language
        applyLocalizedStrings()
        onLanguageChanged?()
    }

    @objc private func checkForUpdates(_ sender: NSMenuItem) {
        onRequestCheckForUpdates?()
    }

    @objc private func showAvailableUpdate(_ sender: NSMenuItem) {
        guard let release = availableUpdate else { return }
        onRequestShowAvailableUpdate?(release)
    }

    @objc private func toggleAutoCheckForUpdates(_ sender: NSMenuItem) {
        settings.autoCheckForUpdates.toggle()
    }

    @objc private func openUpdateBanner(_ sender: Any?) {
        guard let release = availableUpdate else { return }
        NSWorkspace.shared.open(release.releaseURL)
        onRequestCloseTray?(false)
    }

    @objc private func dismissUpdateBanner(_ sender: Any?) {
        if let version = availableUpdate?.version.description {
            settings.dismissedUpdateVersion = version
        }
        updateBannerState()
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
        onRequestCloseTray?(false)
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
        onRequestCloseTray?(false)
    }

    private func handleEscape() {
        if QLPreviewPanel.sharedPreviewPanelExists(), QLPreviewPanel.shared().isVisible {
            QLPreviewPanel.shared().orderOut(nil)
            view.window?.makeFirstResponder(tableView)
        } else {
            onRequestCloseTray?(true)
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
        let strings = l10n

        let menu = NSMenu()

        let quickLookItem = NSMenuItem(
            title: strings.quickLook(count: count),
            action: #selector(contextQuickLook(_:)),
            keyEquivalent: " "
        )
        quickLookItem.keyEquivalentModifierMask = []
        quickLookItem.target = self
        menu.addItem(quickLookItem)

        let openItem = NSMenuItem(
            title: strings.openItem(count: count),
            action: #selector(contextOpen(_:)),
            keyEquivalent: "\r"
        )
        openItem.keyEquivalentModifierMask = []
        openItem.target = self
        menu.addItem(openItem)

        let revealItem = NSMenuItem(
            title: strings.revealInFinder,
            action: #selector(contextRevealInFinder(_:)),
            keyEquivalent: ""
        )
        revealItem.target = self
        menu.addItem(revealItem)

        let copyItem = NSMenuItem(
            title: strings.copyFile(count: count),
            action: #selector(contextCopy(_:)),
            keyEquivalent: "c"
        )
        copyItem.target = self
        menu.addItem(copyItem)

        menu.addItem(.separator())

        let trashItem = NSMenuItem(
            title: strings.moveToTrash(count: count),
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
        onRequestCloseTray?(false)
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
        cell.configure(with: item, placeholderIcon: placeholder, language: settings.language)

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
