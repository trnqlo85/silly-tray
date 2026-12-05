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

        let request = QLThumbnailGenerator.Request(
            fileAt: item.url,
            size: size,
            scale: max(scale, 1.0),
            representationTypes: .thumbnail
        )
        request.iconMode = false

        let image: NSImage? = await withCheckedContinuation { continuation in
            QLThumbnailGenerator.shared.generateBestRepresentation(for: request) { representation, _ in
                continuation.resume(returning: representation?.nsImage)
            }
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
