import AppKit
import SillyTrayCore
import QuickLookThumbnailing

@MainActor
final class ThumbnailService {
    private let cache = NSCache<NSString, NSImage>()

    init() {
        cache.countLimit = 250
    }

    func placeholderIcon(for url: URL) -> NSImage {
        NSWorkspace.shared.icon(forFile: url.path)
    }

    func cachedThumbnail(for item: FileItem) -> NSImage? {
        cache.object(forKey: cacheKey(for: item))
    }

    func thumbnail(for item: FileItem, size: CGSize, scale: CGFloat) async -> NSImage? {
        let key = cacheKey(for: item)
        if let cached = cache.object(forKey: key) {
            return cached
        }

        let effectiveScale = max(scale, 1.0)
        let request = QLThumbnailGenerator.Request(
            fileAt: item.url,
            size: size,
            scale: effectiveScale,
            representationTypes: .thumbnail
        )
        request.iconMode = false

        let cgImage: CGImage? = await withCheckedContinuation { continuation in
            QLThumbnailGenerator.shared.generateBestRepresentation(for: request) { representation, _ in
                continuation.resume(returning: representation?.cgImage)
            }
        }

        let image = cgImage.map {
            NSImage(
                cgImage: $0,
                size: NSSize(
                    width: CGFloat($0.width) / effectiveScale,
                    height: CGFloat($0.height) / effectiveScale
                )
            )
        }
        if let image {
            cache.setObject(image, forKey: key)
        }
        return image
    }

    private func cacheKey(for item: FileItem) -> NSString {
        "\(item.url.path)|\(item.dateAdded.timeIntervalSinceReferenceDate)" as NSString
    }
}
