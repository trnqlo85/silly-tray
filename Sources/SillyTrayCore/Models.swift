import CoreGraphics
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
        calendar: Calendar = .current,
        language: AppLanguage = .english
    ) -> String {
        let dateText = formatDate(item.dateAdded, now: now, calendar: calendar, language: language)
        if let sizeText = formatSize(for: item, language: language) {
            return "\(dateText) · \(sizeText)"
        }
        return dateText
    }

    public static func formatSize(
        for item: FileItem,
        language: AppLanguage = .english
    ) -> String? {
        if item.isDirectory && !item.isPackage {
            return L10n(language: language).folder
        }
        guard let fileSize = item.fileSize else {
            return nil
        }
        return ByteCountFormatter.string(fromByteCount: fileSize, countStyle: .file)
    }

    public static func formatDate(
        _ date: Date,
        now: Date = Date(),
        calendar: Calendar = .current,
        language: AppLanguage = .english
    ) -> String {
        let l10n = L10n(language: language)
        if date == .distantPast {
            return l10n.unknownDate
        }

        let elapsed = now.timeIntervalSince(date)
        if elapsed >= 0 && elapsed < 60 {
            return l10n.justNow
        }
        if elapsed >= 60 && elapsed < 3600 {
            let minutes = Int(elapsed / 60)
            return l10n.minutesAgo(minutes)
        }
        if calendar.isDateInToday(date) && elapsed >= 0 {
            let hours = max(1, Int(elapsed / 3600))
            return l10n.hoursAgo(hours)
        }
        let locale = language.resolvedLocale
        if calendar.isDateInYesterday(date) {
            let timeText = date.formatted(
                Date.FormatStyle(date: .omitted, time: .shortened, locale: locale)
            )
            return l10n.yesterday(time: timeText)
        }
        return date.formatted(
            Date.FormatStyle(date: .abbreviated, time: .omitted, locale: locale)
        )
    }
}

public enum WindowMode: String, CaseIterable, Sendable {
    case popover
    case floating
}

public struct GlobalShortcut: Equatable, Hashable, Sendable {
    public let keyCode: UInt32
    public let carbonModifiers: UInt32

    public static let commandModifier: UInt32 = 0x0100
    public static let shiftModifier: UInt32 = 0x0200
    public static let optionModifier: UInt32 = 0x0800
    public static let controlModifier: UInt32 = 0x1000
    public static let supportedModifiersMask: UInt32 =
        commandModifier | shiftModifier | optionModifier | controlModifier

    public static let defaultShortcut = GlobalShortcut(
        keyCode: 2,
        carbonModifiers: optionModifier | shiftModifier
    )

    public static let presets: [GlobalShortcut] = [
        GlobalShortcut(keyCode: 2, carbonModifiers: optionModifier | shiftModifier),
        GlobalShortcut(keyCode: 2, carbonModifiers: controlModifier | optionModifier),
        GlobalShortcut(keyCode: 2, carbonModifiers: controlModifier | shiftModifier),
        GlobalShortcut(keyCode: 17, carbonModifiers: optionModifier | shiftModifier)
    ]

    public init(keyCode: UInt32, carbonModifiers: UInt32) {
        self.keyCode = keyCode
        self.carbonModifiers = carbonModifiers & Self.supportedModifiersMask
    }

    public var isValid: Bool {
        let primaryModifiers = carbonModifiers & (Self.commandModifier | Self.optionModifier | Self.controlModifier)
        guard primaryModifiers != 0 else { return false }
        guard keyCode != 53, !(54...63).contains(keyCode) else { return false }
        return Self.keyDisplayName(for: keyCode) != nil
    }

    public var displayString: String {
        var parts = ""
        if (carbonModifiers & Self.controlModifier) != 0 { parts += "⌃" }
        if (carbonModifiers & Self.optionModifier) != 0 { parts += "⌥" }
        if (carbonModifiers & Self.shiftModifier) != 0 { parts += "⇧" }
        if (carbonModifiers & Self.commandModifier) != 0 { parts += "⌘" }
        parts += Self.keyDisplayName(for: keyCode) ?? "?"
        return parts
    }

    public static func keyDisplayName(for keyCode: UInt32) -> String? {
        switch keyCode {
        case 0: "A"
        case 11: "B"
        case 8: "C"
        case 2: "D"
        case 14: "E"
        case 3: "F"
        case 5: "G"
        case 4: "H"
        case 34: "I"
        case 38: "J"
        case 40: "K"
        case 37: "L"
        case 46: "M"
        case 45: "N"
        case 31: "O"
        case 35: "P"
        case 12: "Q"
        case 15: "R"
        case 1: "S"
        case 17: "T"
        case 32: "U"
        case 9: "V"
        case 13: "W"
        case 7: "X"
        case 16: "Y"
        case 6: "Z"
        case 29: "0"
        case 18: "1"
        case 19: "2"
        case 20: "3"
        case 21: "4"
        case 23: "5"
        case 22: "6"
        case 26: "7"
        case 28: "8"
        case 25: "9"
        case 27: "-"
        case 24: "="
        case 33: "["
        case 30: "]"
        case 42: "\\"
        case 41: ";"
        case 39: "'"
        case 43: ","
        case 47: "."
        case 44: "/"
        case 50: "`"
        case 49: "Space"
        case 36: "↩"
        case 48: "⇥"
        case 51: "⌫"
        case 117: "⌦"
        case 123: "←"
        case 124: "→"
        case 125: "↓"
        case 126: "↑"
        case 122: "F1"
        case 120: "F2"
        case 99: "F3"
        case 118: "F4"
        case 96: "F5"
        case 97: "F6"
        case 98: "F7"
        case 100: "F8"
        case 101: "F9"
        case 109: "F10"
        case 103: "F11"
        case 111: "F12"
        default: nil
        }
    }
}

public enum FloatingWindowPositioner {
    public static func clamp(origin: CGPoint, panelSize: CGSize, into frame: CGRect) -> CGPoint {
        let maxX = max(frame.minX, frame.maxX - panelSize.width)
        let maxY = max(frame.minY, frame.maxY - panelSize.height)
        let clampedX = min(max(origin.x, frame.minX), maxX)
        let clampedY = min(max(origin.y, frame.minY), maxY)
        return CGPoint(x: clampedX, y: clampedY)
    }

    public static func resolvedOrigin(
        savedOrigin: CGPoint?,
        panelSize: CGSize,
        visibleFrames: [CGRect],
        preferredScreenFrame: CGRect? = nil,
        defaultMargin: CGFloat = 16
    ) -> CGPoint {
        guard !visibleFrames.isEmpty else {
            return savedOrigin ?? .zero
        }

        let fallback: CGRect = if let preferredScreenFrame, !preferredScreenFrame.isEmpty {
            preferredScreenFrame
        } else {
            visibleFrames[0]
        }

        guard let savedOrigin else {
            let defaultOrigin = CGPoint(
                x: fallback.maxX - panelSize.width - defaultMargin,
                y: fallback.maxY - panelSize.height - defaultMargin
            )
            return clamp(origin: defaultOrigin, panelSize: panelSize, into: fallback)
        }

        let candidate = CGRect(origin: savedOrigin, size: panelSize)
        var bestFrame: CGRect?
        var bestArea: CGFloat = 0

        for frame in visibleFrames where frame.intersects(candidate) {
            let intersection = frame.intersection(candidate)
            let area = intersection.width * intersection.height
            if area > bestArea {
                bestArea = area
                bestFrame = frame
            }
        }

        if let bestFrame {
            return clamp(origin: savedOrigin, panelSize: panelSize, into: bestFrame)
        }

        let candidateCenter = CGPoint(x: candidate.midX, y: candidate.midY)
        var closestFrame = fallback
        var minDistanceSquared = CGFloat.infinity

        for frame in visibleFrames {
            let dx = frame.midX - candidateCenter.x
            let dy = frame.midY - candidateCenter.y
            let distanceSquared = dx * dx + dy * dy
            if distanceSquared < minDistanceSquared {
                minDistanceSquared = distanceSquared
                closestFrame = frame
            } else if distanceSquared == minDistanceSquared, frame == fallback {
                closestFrame = frame
            }
        }

        return clamp(origin: savedOrigin, panelSize: panelSize, into: closestFrame)
    }
}

public enum StatusItemVisibility {
    public static func isVisible(
        buttonFrameOnScreen: CGRect,
        isWindowVisible: Bool,
        isOccluded: Bool,
        screenFrame: CGRect?,
        auxiliaryTopLeftArea: CGRect?,
        auxiliaryTopRightArea: CGRect?
    ) -> Bool {
        guard isWindowVisible,
              !isOccluded,
              buttonFrameOnScreen.width >= 4,
              buttonFrameOnScreen.height >= 4
        else {
            return false
        }

        if let screenFrame {
            guard screenFrame.intersects(buttonFrameOnScreen) else {
                return false
            }
            guard buttonFrameOnScreen.minX >= screenFrame.minX,
                  buttonFrameOnScreen.maxX <= screenFrame.maxX
            else {
                return false
            }

            if let left = auxiliaryTopLeftArea,
               let right = auxiliaryTopRightArea,
               !left.isEmpty,
               !right.isEmpty,
               right.minX > left.maxX,
               buttonFrameOnScreen.minX < right.minX
            {
                return false
            }
        }

        return true
    }
}

public struct FreshFileTracker: Sendable {
    private var knownURLs: Set<URL>

    public init(initialURLs: Set<URL> = []) {
        self.knownURLs = initialURLs
    }

    public mutating func seed(with urls: Set<URL>) {
        knownURLs = urls
    }

    public mutating func detectAddedFiles(currentURLs: Set<URL>) -> Set<URL> {
        let added = currentURLs.subtracting(knownURLs)
        knownURLs = currentURLs
        return added
    }
}

@MainActor
public final class AppSettings {
    private enum Keys {
        static let displayMode = "displayMode"
        static let selectedTab = "selectedTab"
        static let language = "appLanguage"
        static let autoCheckForUpdates = "autoCheckForUpdates"
        static let lastUpdateCheckDate = "lastUpdateCheckDate"
        static let dismissedUpdateVersion = "dismissedUpdateVersion"
        static let windowMode = "windowMode"
        static let floatingOriginX = "floatingOriginX"
        static let floatingOriginY = "floatingOriginY"
        static let isFloatingPinned = "isFloatingPinned"
        static let isGlobalShortcutEnabled = "isGlobalShortcutEnabled"
        static let globalShortcutKeyCode = "globalShortcutKeyCode"
        static let globalShortcutModifiers = "globalShortcutModifiers"
        static let useColoredMenuBarIcon = "useColoredMenuBarIcon"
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

    public var language: AppLanguage {
        get {
            guard let raw = defaults.string(forKey: Keys.language),
                  let lang = AppLanguage(rawValue: raw)
            else {
                return .system
            }
            return lang
        }
        set {
            defaults.set(newValue.rawValue, forKey: Keys.language)
        }
    }

    public var autoCheckForUpdates: Bool {
        get {
            defaults.object(forKey: Keys.autoCheckForUpdates) == nil
                ? true
                : defaults.bool(forKey: Keys.autoCheckForUpdates)
        }
        set {
            defaults.set(newValue, forKey: Keys.autoCheckForUpdates)
        }
    }

    public var lastUpdateCheckDate: Date? {
        get {
            defaults.object(forKey: Keys.lastUpdateCheckDate) as? Date
        }
        set {
            defaults.set(newValue, forKey: Keys.lastUpdateCheckDate)
        }
    }

    public var dismissedUpdateVersion: String? {
        get {
            defaults.string(forKey: Keys.dismissedUpdateVersion)
        }
        set {
            defaults.set(newValue, forKey: Keys.dismissedUpdateVersion)
        }
    }

    public var windowMode: WindowMode {
        get {
            guard let raw = defaults.string(forKey: Keys.windowMode),
                  let mode = WindowMode(rawValue: raw)
            else {
                return .popover
            }
            return mode
        }
        set {
            defaults.set(newValue.rawValue, forKey: Keys.windowMode)
        }
    }

    public var floatingOrigin: CGPoint? {
        get {
            guard defaults.object(forKey: Keys.floatingOriginX) != nil,
                  defaults.object(forKey: Keys.floatingOriginY) != nil
            else {
                return nil
            }
            return CGPoint(
                x: defaults.double(forKey: Keys.floatingOriginX),
                y: defaults.double(forKey: Keys.floatingOriginY)
            )
        }
        set {
            if let newValue {
                defaults.set(Double(newValue.x), forKey: Keys.floatingOriginX)
                defaults.set(Double(newValue.y), forKey: Keys.floatingOriginY)
            } else {
                defaults.removeObject(forKey: Keys.floatingOriginX)
                defaults.removeObject(forKey: Keys.floatingOriginY)
            }
        }
    }

    public var isFloatingPinned: Bool {
        get {
            defaults.object(forKey: Keys.isFloatingPinned) == nil
                ? false
                : defaults.bool(forKey: Keys.isFloatingPinned)
        }
        set {
            defaults.set(newValue, forKey: Keys.isFloatingPinned)
        }
    }

    public var isGlobalShortcutEnabled: Bool {
        get {
            defaults.object(forKey: Keys.isGlobalShortcutEnabled) == nil
                ? true
                : defaults.bool(forKey: Keys.isGlobalShortcutEnabled)
        }
        set {
            defaults.set(newValue, forKey: Keys.isGlobalShortcutEnabled)
        }
    }

    public var globalShortcut: GlobalShortcut {
        get {
            guard let keyCodeObj = defaults.object(forKey: Keys.globalShortcutKeyCode) as? NSNumber,
                  let modObj = defaults.object(forKey: Keys.globalShortcutModifiers) as? NSNumber
            else {
                return .defaultShortcut
            }
            let candidate = GlobalShortcut(
                keyCode: keyCodeObj.uint32Value,
                carbonModifiers: modObj.uint32Value
            )
            return candidate.isValid ? candidate : .defaultShortcut
        }
        set {
            defaults.set(Int(newValue.keyCode), forKey: Keys.globalShortcutKeyCode)
            defaults.set(Int(newValue.carbonModifiers), forKey: Keys.globalShortcutModifiers)
        }
    }

    public var useColoredMenuBarIcon: Bool {
        get {
            defaults.object(forKey: Keys.useColoredMenuBarIcon) == nil
                ? false
                : defaults.bool(forKey: Keys.useColoredMenuBarIcon)
        }
        set {
            defaults.set(newValue, forKey: Keys.useColoredMenuBarIcon)
        }
    }
}
