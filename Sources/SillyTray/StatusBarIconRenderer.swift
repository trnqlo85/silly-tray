import AppKit

/// Renders the menu bar status item icon in either native monochrome template mode
/// or optional coastal palette mode, with an optional warm fresh-file indicator dot.
@MainActor
enum StatusBarIconRenderer {
    static func makeIcon(colored: Bool, hasFreshFile: Bool) -> NSImage {
        if !colored && !hasFreshFile {
            let image = NSImage(
                systemSymbolName: "tray.and.arrow.down",
                accessibilityDescription: "Silly Tray"
            ) ?? NSImage()
            image.isTemplate = true
            return image
        }

        let isColored = colored
        let showDot = hasFreshFile

        let image = NSImage(size: NSSize(width: 22, height: 18), flipped: false) { rect in
            let isDark = NSAppearance.currentDrawing().bestMatch(from: [.darkAqua, .aqua]) == .darkAqua

            if let baseSymbol = NSImage(
                systemSymbolName: "tray.and.arrow.down",
                accessibilityDescription: "Silly Tray"
            ) {
                var config = NSImage.SymbolConfiguration(pointSize: 15, weight: .medium)
                if isColored {
                    let palette: [NSColor] = isDark
                        ? [
                            NSColor(srgbRed: 0xF5 / 255.0, green: 0xB6 / 255.0, blue: 0x46 / 255.0, alpha: 1),
                            NSColor(srgbRed: 0x7A / 255.0, green: 0xAC / 255.0, blue: 0xB2 / 255.0, alpha: 1)
                        ]
                        : [
                            NSColor(srgbRed: 0xE0 / 255.0, green: 0x6F / 255.0, blue: 0x2C / 255.0, alpha: 1),
                            NSColor(srgbRed: 0x24 / 255.0, green: 0x70 / 255.0, blue: 0x9D / 255.0, alpha: 1)
                        ]
                    config = config.applying(NSImage.SymbolConfiguration(paletteColors: palette))
                } else {
                    config = config.applying(NSImage.SymbolConfiguration(paletteColors: [.labelColor]))
                }

                let configured = baseSymbol.withSymbolConfiguration(config) ?? baseSymbol
                let symbolSize = configured.size
                let maxSide: CGFloat = 17
                let scale = min(maxSide / max(symbolSize.width, 1), maxSide / max(symbolSize.height, 1), 1)
                let drawSize = NSSize(width: symbolSize.width * scale, height: symbolSize.height * scale)
                let drawRect = NSRect(
                    x: rect.midX - drawSize.width / 2,
                    y: rect.midY - drawSize.height / 2,
                    width: drawSize.width,
                    height: drawSize.height
                )
                configured.draw(in: drawRect, from: .zero, operation: .sourceOver, fraction: 1.0)
            }

            if showDot {
                let dotRect = NSRect(
                    x: rect.maxX - 6.0,
                    y: rect.maxY - 6.0,
                    width: 5.5,
                    height: 5.5
                )
                let dotColor = isDark
                    ? NSColor(srgbRed: 0xF5 / 255.0, green: 0xB6 / 255.0, blue: 0x46 / 255.0, alpha: 1)
                    : NSColor(srgbRed: 0xE0 / 255.0, green: 0x6F / 255.0, blue: 0x2C / 255.0, alpha: 1)
                let haloColor = isDark
                    ? NSColor.black.withAlphaComponent(0.45)
                    : NSColor.white.withAlphaComponent(0.75)

                let dotPath = NSBezierPath(ovalIn: dotRect)
                haloColor.setStroke()
                dotPath.lineWidth = 1.0
                dotPath.stroke()

                dotColor.setFill()
                dotPath.fill()
            }

            return true
        }

        image.isTemplate = false
        image.accessibilityDescription = "Silly Tray"
        return image
    }
}
