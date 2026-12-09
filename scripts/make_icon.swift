import AppKit
import Foundation

guard CommandLine.arguments.count >= 4 else {
    fputs("Usage: swift make_icon.swift <input_image> <output_icns> <output_png>\n", stderr)
    exit(1)
}

let inputPath = CommandLine.arguments[1]
let outputIcnsPath = CommandLine.arguments[2]
let outputPngPath = CommandLine.arguments[3]

guard let nsImage = NSImage(contentsOfFile: inputPath),
      let cgImage = nsImage.cgImage(forProposedRect: nil, context: nil, hints: nil)
else {
    fputs("Error: Could not load image at \(inputPath)\n", stderr)
    exit(1)
}

let width = cgImage.width
let height = cgImage.height

// Read raw RGBA pixels to locate the squircle bounds cleanly
let colorSpace = CGColorSpaceCreateDeviceRGB()
var pixels = [UInt8](repeating: 0, count: width * height * 4)
guard let probeCtx = CGContext(
    data: &pixels,
    width: width,
    height: height,
    bitsPerComponent: 8,
    bytesPerRow: width * 4,
    space: colorSpace,
    bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue
) else {
    fputs("Error: Failed to create probe context\n", stderr)
    exit(1)
}
probeCtx.draw(cgImage, in: CGRect(x: 0, y: 0, width: width, height: height))

func pixelAt(_ x: Int, _ y: Int) -> (Int, Int, Int) {
    let idx = (y * width + x) * 4
    return (Int(pixels[idx]), Int(pixels[idx + 1]), Int(pixels[idx + 2]))
}

func isForeground(_ x: Int, _ y: Int) -> Bool {
    let (r, g, b) = pixelAt(x, y)
    let chroma = max(r, max(g, b)) - min(r, min(g, b))
    let luma = (r + g + b) / 3
    return chroma > 35 || luma < 215
}

// Scan along central axes to locate exact squircle edges (ignoring neutral gray drop shadow)
let midX = width / 2
let midY = height / 2

var minX = 0
for x in 0..<midX where isForeground(x, midY) { minX = x; break }
var maxX = width - 1
for x in stride(from: width - 1, through: midX, by: -1) where isForeground(x, midY) { maxX = x; break }
var minY = 0
for y in 0..<midY where isForeground(midX, y) { minY = y; break }
var maxY = height - 1
for y in stride(from: height - 1, through: midY, by: -1) where isForeground(midX, y) { maxY = y; break }

// Keep a clean square crop inset by 1px to eliminate any edge anti-alias fringe
let inset = 1
let rawW = maxX - minX - inset * 2
let rawH = maxY - minY - inset * 2
let side = max(100, min(rawW, rawH))
let centerX = (minX + maxX) / 2
let centerY = (minY + maxY) / 2
let cropRect = CGRect(
    x: centerX - side / 2,
    y: centerY - side / 2,
    width: side,
    height: side
)

guard let croppedCG = cgImage.cropping(to: cropRect) else {
    fputs("Error: Failed to crop squircle\n", stderr)
    exit(1)
}

func renderIcon(canvasSize: Int, marginRatio: CGFloat = 100.0 / 1024.0) -> CGImage {
    let s = CGFloat(canvasSize)
    let margin = s * marginRatio
    let bodySize = s - margin * 2
    let cornerRadius = bodySize * 0.2237
    let bodyRect = CGRect(x: margin, y: margin, width: bodySize, height: bodySize)

    guard let ctx = CGContext(
        data: nil,
        width: canvasSize,
        height: canvasSize,
        bitsPerComponent: 8,
        bytesPerRow: 0,
        space: colorSpace,
        bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue
    ) else {
        fatalError("Failed to create render context")
    }

    ctx.interpolationQuality = .high
    ctx.setShouldAntialias(true)
    ctx.clear(CGRect(x: 0, y: 0, width: canvasSize, height: canvasSize))

    // Clip cleanly to macOS squircle on transparent canvas
    let squirclePath = CGPath(
        roundedRect: bodyRect,
        cornerWidth: cornerRadius,
        cornerHeight: cornerRadius,
        transform: nil
    )
    ctx.saveGState()
    ctx.addPath(squirclePath)
    ctx.clip()
    ctx.draw(croppedCG, in: bodyRect)
    ctx.restoreGState()

    // Subtle 1px inner glass edge highlight on larger sizes
    if canvasSize >= 128 {
        ctx.saveGState()
        ctx.addPath(squirclePath)
        ctx.setStrokeColor(CGColor(red: 1, green: 1, blue: 1, alpha: 0.16))
        ctx.setLineWidth(max(1.0, s / 512.0))
        ctx.strokePath()
        ctx.restoreGState()
    }

    guard let out = ctx.makeImage() else {
        fatalError("Failed to finalize icon image")
    }
    return out
}

func writePNG(_ image: CGImage, to path: String) throws {
    let url = URL(fileURLWithPath: path)
    try FileManager.default.createDirectory(at: url.deletingLastPathComponent(), withIntermediateDirectories: true)
    let rep = NSBitmapImageRep(cgImage: image)
    guard let data = rep.representation(using: .png, properties: [:]) else {
        throw NSError(domain: "make_icon", code: 1)
    }
    try data.write(to: url)
}

// Create temporary .iconset directory
let tempDir = FileManager.default.temporaryDirectory
    .appendingPathComponent("SillyTrayIcon-\(UUID().uuidString)")
let iconsetDir = tempDir.appendingPathComponent("AppIcon.iconset")
try FileManager.default.createDirectory(at: iconsetDir, withIntermediateDirectories: true)
defer { try? FileManager.default.removeItem(at: tempDir) }

let slots: [(String, Int)] = [
    ("icon_16x16.png", 16),
    ("icon_16x16@2x.png", 32),
    ("icon_32x32.png", 32),
    ("icon_32x32@2x.png", 64),
    ("icon_128x128.png", 128),
    ("icon_128x128@2x.png", 256),
    ("icon_256x256.png", 256),
    ("icon_256x256@2x.png", 512),
    ("icon_512x512.png", 512),
    ("icon_512x512@2x.png", 1024)
]

for (filename, px) in slots {
    let img = renderIcon(canvasSize: px)
    try writePNG(img, to: iconsetDir.appendingPathComponent(filename).path)
}

// Export 512x512 transparent PNG for README
let readmeIcon = renderIcon(canvasSize: 512)
try writePNG(readmeIcon, to: outputPngPath)

// Ensure parent dir exists for .icns
let icnsURL = URL(fileURLWithPath: outputIcnsPath)
try FileManager.default.createDirectory(at: icnsURL.deletingLastPathComponent(), withIntermediateDirectories: true)

let process = Process()
process.executableURL = URL(fileURLWithPath: "/usr/bin/iconutil")
process.arguments = ["-c", "icns", iconsetDir.path, "-o", outputIcnsPath]
try process.run()
process.waitUntilExit()

guard process.terminationStatus == 0 else {
    fputs("Error: iconutil exited with status \(process.terminationStatus)\n", stderr)
    exit(1)
}

print("Cropped squircle: \(cropRect)")
print("Wrote ICNS: \(outputIcnsPath)")
print("Wrote PNG:  \(outputPngPath)")
