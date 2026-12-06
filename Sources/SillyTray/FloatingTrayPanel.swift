import AppKit

/// Floating translucent panel used when Silly Tray is detached from the menu bar
/// or opened via global shortcut when the menu bar icon is hidden behind a notch.
@MainActor
final class FloatingTrayPanel: NSPanel {
    init(contentRect: NSRect) {
        super.init(
            contentRect: contentRect,
            styleMask: [.borderless, .fullSizeContentView],
            backing: .buffered,
            defer: false
        )

        level = .floating
        isFloatingPanel = true
        hidesOnDeactivate = false
        collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary]
        isOpaque = false
        backgroundColor = .clear
        hasShadow = true
        isMovableByWindowBackground = true
        animationBehavior = .utilityWindow
    }

    override var canBecomeKey: Bool { true }
    override var canBecomeMain: Bool { false }
}

@MainActor
final class FloatingTraySurfaceView: NSVisualEffectView {
    override init(frame frameRect: NSRect) {
        super.init(frame: frameRect)
        configure()
    }

    required init?(coder: NSCoder) {
        super.init(coder: coder)
        configure()
    }

    private func configure() {
        material = .popover
        blendingMode = .behindWindow
        state = .active
        wantsLayer = true
        layer?.cornerRadius = 12
        layer?.masksToBounds = true
        layer?.borderWidth = 1
        updateBorderColor()
    }

    override func updateLayer() {
        super.updateLayer()
        updateBorderColor()
    }

    override func viewDidChangeEffectiveAppearance() {
        super.viewDidChangeEffectiveAppearance()
        updateBorderColor()
    }

    private func updateBorderColor() {
        let isDark = effectiveAppearance.bestMatch(from: [.darkAqua, .aqua]) == .darkAqua
        let border = isDark
            ? NSColor.white.withAlphaComponent(0.14)
            : NSColor.black.withAlphaComponent(0.10)
        layer?.borderColor = border.cgColor
    }
}

@MainActor
final class FloatingTrayContainerViewController: NSViewController {
    private weak var attachedChild: NSViewController?

    override func loadView() {
        view = FloatingTraySurfaceView()
    }

    func attachContent(_ child: NSViewController) {
        if attachedChild === child {
            return
        }
        if let existing = attachedChild {
            detachContent(existing)
        }

        _ = view
        addChild(child)
        let childView = child.view
        childView.translatesAutoresizingMaskIntoConstraints = false
        view.addSubview(childView)

        NSLayoutConstraint.activate([
            childView.topAnchor.constraint(equalTo: view.topAnchor),
            childView.leadingAnchor.constraint(equalTo: view.leadingAnchor),
            childView.trailingAnchor.constraint(equalTo: view.trailingAnchor),
            childView.bottomAnchor.constraint(equalTo: view.bottomAnchor)
        ])
        attachedChild = child
    }

    func detachContent(_ child: NSViewController) {
        guard attachedChild === child else { return }
        child.view.removeFromSuperview()
        child.removeFromParent()
        attachedChild = nil
    }
}
