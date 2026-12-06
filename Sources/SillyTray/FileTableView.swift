import AppKit
import SillyTrayCore

final class FileTableView: NSTableView {
    var onToggleQuickLook: (() -> Void)?
    var onOpenSelected: (() -> Void)?
    var onEscape: (() -> Void)?
    var onSwitchTab: ((FolderTab) -> Void)?
    var onCopySelected: (() -> Void)?
    var onTrashSelected: (() -> Void)?
    var onContextMenuForRow: ((Int) -> NSMenu?)?

    override var acceptsFirstResponder: Bool { true }
    override var mouseDownCanMoveWindow: Bool { false }

    override func keyDown(with event: NSEvent) {
        let modifiers = event.modifierFlags.intersection([.command, .shift, .option, .control])

        // Delete / Backspace with Command or Shift moves selection to Trash
        if event.keyCode == 51 || event.keyCode == 117 {
            if modifiers == .command || modifiers == .shift {
                onTrashSelected?()
                return
            }
        }

        // Command shortcuts
        if modifiers == .command {
            switch event.charactersIgnoringModifiers?.lowercased() {
            case "1":
                onSwitchTab?(.downloads)
                return
            case "2":
                onSwitchTab?(.desktop)
                return
            case "c":
                onCopySelected?()
                return
            case "a":
                selectAll(nil)
                return
            default:
                break
            }
        }

        switch event.keyCode {
        case 49: // Space
            onToggleQuickLook?()
        case 36, 76: // Return / Keypad Enter
            onOpenSelected?()
        case 53: // Escape
            onEscape?()
        default:
            super.keyDown(with: event)
        }
    }

    @objc func copy(_ sender: Any?) {
        onCopySelected?()
    }

    override func menu(for event: NSEvent) -> NSMenu? {
        let point = convert(event.locationInWindow, from: nil)
        let clickedRow = row(at: point)
        guard clickedRow >= 0, clickedRow < numberOfRows else {
            return nil
        }

        if !selectedRowIndexes.contains(clickedRow) {
            selectRowIndexes(IndexSet(integer: clickedRow), byExtendingSelection: false)
        }

        return onContextMenuForRow?(clickedRow)
    }
}

final class NonDraggableScrollView: NSScrollView {
    override var mouseDownCanMoveWindow: Bool { false }
}
