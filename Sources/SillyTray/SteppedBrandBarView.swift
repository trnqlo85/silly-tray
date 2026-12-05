import AppKit

/// Renders Silly Tray's signature 5-color stepped decreasing palette bar along the top edge.
@MainActor
final class SteppedBrandBarView: NSView {
    private struct Segment {
        let ratio: CGFloat
        let color: NSColor
    }

    private static let segments: [Segment] = [
        Segment(ratio: 0.35, color: NSColor(srgbRed: 0x24 / 255.0, green: 0x70 / 255.0, blue: 0x9D / 255.0, alpha: 1)), // #24709D Deep Ocean
        Segment(ratio: 0.25, color: NSColor(srgbRed: 0x2F / 255.0, green: 0x88 / 255.0, blue: 0xA9 / 255.0, alpha: 1)), // #2F88A9 Cerulean
        Segment(ratio: 0.18, color: NSColor(srgbRed: 0x7A / 255.0, green: 0xAC / 255.0, blue: 0xB2 / 255.0, alpha: 1)), // #7AACB2 Seafoam Mist
        Segment(ratio: 0.13, color: NSColor(srgbRed: 0xF5 / 255.0, green: 0xB6 / 255.0, blue: 0x46 / 255.0, alpha: 1)), // #F5B646 Marigold Sun
        Segment(ratio: 0.09, color: NSColor(srgbRed: 0xE0 / 255.0, green: 0x6F / 255.0, blue: 0x2C / 255.0, alpha: 1))  // #E06F2C Sunset Terracotta
    ]

    override var isFlipped: Bool { true }
    override var isOpaque: Bool { false }

    override init(frame frameRect: NSRect) {
        super.init(frame: frameRect)
        alphaValue = 0.94
    }

    required init?(coder: NSCoder) {
        super.init(coder: coder)
        alphaValue = 0.94
    }

    override func draw(_ dirtyRect: NSRect) {
        guard bounds.width > 0, bounds.height > 0 else { return }

        var cursorX: CGFloat = 0
        for (index, segment) in Self.segments.enumerated() {
            let isLast = index == Self.segments.count - 1
            let nextX = isLast ? bounds.maxX : (cursorX + bounds.width * segment.ratio).rounded()
            let rect = NSRect(
                x: cursorX,
                y: 0,
                width: max(0, nextX - cursorX),
                height: bounds.height
            )
            segment.color.setFill()
            rect.fill()
            cursorX = nextX
        }
    }
}
