import Foundation

public enum FolderTab: String, CaseIterable, Sendable {
    case downloads
    case desktop

    public var title: String {
        switch self {
        case .downloads: "Downloads"
        case .desktop: "Desktop"
        }
    }

    public var symbolName: String {
        switch self {
        case .downloads: "arrow.down.circle"
        case .desktop: "macwindow"
        }
    }

    public var directoryURL: URL? {
        let searchPath: FileManager.SearchPathDirectory = switch self {
        case .downloads: .downloadsDirectory
        case .desktop: .desktopDirectory
        }
        return FileManager.default.urls(for: searchPath, in: .userDomainMask).first
    }
}

public enum DisplayMode: String, CaseIterable, Sendable {
    case compact
    case recent
    case all

    public var title: String {
        switch self {
        case .compact: "Compact (Latest 8)"
        case .recent: "Recent (Latest 20)"
        case .all: "All Files (Scrollable)"
        }
    }

    public var itemLimit: Int? {
        switch self {
        case .compact: 8
        case .recent: 20
        case .all: nil
        }
    }

    public var preferredPopoverHeight: CGFloat {
        switch self {
        case .compact: 390
        case .recent: 480
        case .all: 520
        }
    }
}

public struct FileItem: Equatable, Hashable, Sendable {
    public let url: URL
    public let name: String
    public let dateAdded: Date
    public let fileSize: Int64?
    public let isDirectory: Bool
    public let isPackage: Bool

    public init(
        url: URL,
        name: String,
        dateAdded: Date,
        fileSize: Int64?,
        isDirectory: Bool,
        isPackage: Bool
    ) {
        self.url = url
        self.name = name
        self.dateAdded = dateAdded
        self.fileSize = fileSize
        self.isDirectory = isDirectory
        self.isPackage = isPackage
    }
}

public struct FolderLoadResult: Sendable {
    public let items: [FileItem]
    public let totalCount: Int
    public let isPermissionDenied: Bool
    public let errorMessage: String?

    public init(
        items: [FileItem],
        totalCount: Int,
        isPermissionDenied: Bool = false,
        errorMessage: String? = nil
    ) {
        self.items = items
        self.totalCount = totalCount
        self.isPermissionDenied = isPermissionDenied
        self.errorMessage = errorMessage
    }
}

public enum FileItemLoader {
    private static let resourceKeys: [URLResourceKey] = [
        .addedToDirectoryDateKey,
        .contentModificationDateKey,
        .creationDateKey,
        .fileSizeKey,
        .isDirectoryKey,
        .isPackageKey
    ]

    public static func loadItems(in directoryURL: URL, mode: DisplayMode) -> FolderLoadResult {
        let urls: [URL]
        do {
            urls = try FileManager.default.contentsOfDirectory(
                at: directoryURL,
                includingPropertiesForKeys: resourceKeys,
                options: [.skipsHiddenFiles]
            )
        } catch {
            let denied = isPermissionError(error)
            return FolderLoadResult(
                items: [],
                totalCount: 0,
                isPermissionDenied: denied,
                errorMessage: error.localizedDescription
            )
        }

        let keySet = Set(resourceKeys)
        let parsed: [FileItem] = urls.compactMap { url in
            let values = try? url.resourceValues(forKeys: keySet)
            let dateAdded =
                values?.addedToDirectoryDate
                ?? values?.contentModificationDate
                ?? values?.creationDate
                ?? .distantPast
            let isDirectory = values?.isDirectory ?? false
            let isPackage = values?.isPackage ?? false
            let fileSize: Int64? = if let size = values?.fileSize, (!isDirectory || isPackage) {
                Int64(size)
            } else {
                nil
            }

            return FileItem(
                url: url,
                name: url.lastPathComponent,
                dateAdded: dateAdded,
                fileSize: fileSize,
                isDirectory: isDirectory,
                isPackage: isPackage
            )
        }

        let sorted = parsed.sorted { lhs, rhs in
            if lhs.dateAdded != rhs.dateAdded {
                return lhs.dateAdded > rhs.dateAdded
            }
            let cmp = lhs.name.localizedCaseInsensitiveCompare(rhs.name)
            if cmp != .orderedSame {
                return cmp == .orderedAscending
            }
            return lhs.url.path < rhs.url.path
        }

        let limited: [FileItem] = if let limit = mode.itemLimit {
            Array(sorted.prefix(limit))
        } else {
            sorted
        }

        return FolderLoadResult(
            items: limited,
            totalCount: sorted.count,
            isPermissionDenied: false,
            errorMessage: nil
        )
    }

    private static func isPermissionError(_ error: Error) -> Bool {
        let nsError = error as NSError
        if nsError.domain == NSCocoaErrorDomain,
           nsError.code == CocoaError.fileReadNoPermission.rawValue
        {
            return true
        }
        if nsError.domain == NSPOSIXErrorDomain,
           nsError.code == Int(EACCES) || nsError.code == Int(EPERM)
        {
            return true
        }
        return false
    }
}

public enum FileMetadataFormatter {
    public static func formatSubtitle(
        for item: FileItem,
        now: Date = Date(),
        calendar: Calendar = .current
    ) -> String {
        let dateText = formatDate(item.dateAdded, now: now, calendar: calendar)
        if let sizeText = formatSize(for: item) {
            return "\(dateText) · \(sizeText)"
        }
        return dateText
    }

    public static func formatSize(for item: FileItem) -> String? {
        if item.isDirectory && !item.isPackage {
            return "Folder"
        }
        guard let fileSize = item.fileSize else {
            return nil
        }
        return ByteCountFormatter.string(fromByteCount: fileSize, countStyle: .file)
    }

    public static func formatDate(
        _ date: Date,
        now: Date = Date(),
        calendar: Calendar = .current
    ) -> String {
        if date == .distantPast {
            return "Unknown date"
        }

        let elapsed = now.timeIntervalSince(date)
        if elapsed >= 0 && elapsed < 60 {
            return "Just now"
        }
        if elapsed >= 60 && elapsed < 3600 {
            let minutes = Int(elapsed / 60)
            return "\(minutes)m ago"
        }
        if calendar.isDateInToday(date) && elapsed >= 0 {
            let hours = max(1, Int(elapsed / 3600))
            return "\(hours)h ago"
        }
        if calendar.isDateInYesterday(date) {
            return "Yesterday, \(date.formatted(date: .omitted, time: .shortened))"
        }
        return date.formatted(date: .abbreviated, time: .omitted)
    }
}

@MainActor
public final class AppSettings {
    private enum Keys {
        static let displayMode = "displayMode"
        static let selectedTab = "selectedTab"
    }

    private let defaults: UserDefaults

    public init(defaults: UserDefaults = .standard) {
        self.defaults = defaults
    }

    public var displayMode: DisplayMode {
        get {
            guard let raw = defaults.string(forKey: Keys.displayMode),
                  let mode = DisplayMode(rawValue: raw)
            else {
                return .recent
            }
            return mode
        }
        set {
            defaults.set(newValue.rawValue, forKey: Keys.displayMode)
        }
    }

    public var selectedTab: FolderTab {
        get {
            guard let raw = defaults.string(forKey: Keys.selectedTab),
                  let tab = FolderTab(rawValue: raw)
            else {
                return .downloads
            }
            return tab
        }
        set {
            defaults.set(newValue.rawValue, forKey: Keys.selectedTab)
        }
    }
}
