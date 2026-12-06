import AppKit
import Carbon.HIToolbox
import SillyTrayCore

/// Modal shortcut capture dialog that converts an `NSEvent` key press into a validated `GlobalShortcut`.
@MainActor
enum ShortcutRecorderDialog {
    static func runModal(language: AppLanguage, currentShortcut: GlobalShortcut) -> GlobalShortcut? {
        let l10n = L10n(language: language)
        let alert = NSAlert()
        alert.alertStyle = .informational
        alert.messageText = l10n.shortcutRecorderTitle
        alert.informativeText = l10n.shortcutRecorderMessage

        let saveButton = alert.addButton(withTitle: l10n.saveButton)
        saveButton.isEnabled = false
        alert.addButton(withTitle: l10n.cancelButton)

        let accessory = ShortcutCaptureView(
            currentShortcutText: currentShortcut.displayString,
            placeholderText: l10n.shortcutRecorderPlaceholder,
            hintText: l10n.shortcutRecorderRequirementHint
        )
        alert.accessoryView = accessory

        var capturedShortcut: GlobalShortcut?
        let monitor = NSEvent.addLocalMonitorForEvents(matching: .keyDown) { event in
            // Allow Escape to dismiss the dialog cleanly via Cancel.
            if event.keyCode == UInt16(kVK_Escape),
               event.modifierFlags.intersection([.command, .option, .control, .shift]).isEmpty
            {
                return event
            }

            let modifiers = carbonModifiers(from: event.modifierFlags)
            let candidate = GlobalShortcut(keyCode: UInt32(event.keyCode), carbonModifiers: modifiers)

            if candidate.isValid {
                capturedShortcut = candidate
                accessory.showShortcut(candidate.displayString, isError: false)
                saveButton.isEnabled = true
            } else {
                accessory.showShortcut(l10n.shortcutRecorderPlaceholder, isError: true)
                NSSound.beep()
            }
            return nil
        }

        defer {
            if let monitor {
                NSEvent.removeMonitor(monitor)
            }
        }

        NSApp.activate(ignoringOtherApps: true)
        let response = alert.runModal()
        guard response == .alertFirstButtonReturn else {
            return nil
        }
        return capturedShortcut
    }

    private static func carbonModifiers(from flags: NSEvent.ModifierFlags) -> UInt32 {
        var result: UInt32 = 0
        if flags.contains(.command) { result |= GlobalShortcut.commandModifier }
        if flags.contains(.shift) { result |= GlobalShortcut.shiftModifier }
        if flags.contains(.option) { result |= GlobalShortcut.optionModifier }
        if flags.contains(.control) { result |= GlobalShortcut.controlModifier }
        return result
    }
}

@MainActor
private final class ShortcutCaptureView: NSView {
    private let pillView = NSView()
    private let shortcutLabel = NSTextField(labelWithString: "")
    private let hintLabel = NSTextField(labelWithString: "")

    init(currentShortcutText: String, placeholderText: String, hintText: String) {
        super.init(frame: NSRect(x: 0, y: 0, width: 260, height: 68))

        pillView.translatesAutoresizingMaskIntoConstraints = false
        pillView.wantsLayer = true
        pillView.layer?.cornerRadius = 8
        pillView.layer?.borderWidth = 1
        pillView.layer?.backgroundColor = NSColor.controlBackgroundColor.cgColor
        pillView.layer?.borderColor = NSColor.separatorColor.cgColor

        shortcutLabel.translatesAutoresizingMaskIntoConstraints = false
        shortcutLabel.font = .systemFont(ofSize: 15, weight: .semibold)
        shortcutLabel.alignment = .center
        shortcutLabel.textColor = .secondaryLabelColor
        shortcutLabel.stringValue = "\(placeholderText) (\(currentShortcutText))"

        hintLabel.translatesAutoresizingMaskIntoConstraints = false
        hintLabel.font = .systemFont(ofSize: 11, weight: .regular)
        hintLabel.alignment = .center
        hintLabel.textColor = .secondaryLabelColor
        hintLabel.stringValue = hintText

        pillView.addSubview(shortcutLabel)
        addSubview(pillView)
        addSubview(hintLabel)

        NSLayoutConstraint.activate([
            pillView.topAnchor.constraint(equalTo: topAnchor, constant: 2),
            pillView.leadingAnchor.constraint(equalTo: leadingAnchor),
            pillView.trailingAnchor.constraint(equalTo: trailingAnchor),
            pillView.heightAnchor.constraint(equalToConstant: 44),

            shortcutLabel.centerXAnchor.constraint(equalTo: pillView.centerXAnchor),
            shortcutLabel.centerYAnchor.constraint(equalTo: pillView.centerYAnchor),
            shortcutLabel.leadingAnchor.constraint(greaterThanOrEqualTo: pillView.leadingAnchor, constant: 10),
            shortcutLabel.trailingAnchor.constraint(lessThanOrEqualTo: pillView.trailingAnchor, constant: -10),

            hintLabel.topAnchor.constraint(equalTo: pillView.bottomAnchor, constant: 6),
            hintLabel.leadingAnchor.constraint(equalTo: leadingAnchor),
            hintLabel.trailingAnchor.constraint(equalTo: trailingAnchor)
        ])
    }

    required init?(coder: NSCoder) {
        fatalError("init(coder:) has not been implemented")
    }

    func showShortcut(_ text: String, isError: Bool) {
        shortcutLabel.stringValue = text
        shortcutLabel.textColor = isError ? .systemOrange : .labelColor
        hintLabel.textColor = isError ? .systemOrange : .secondaryLabelColor
    }
}
