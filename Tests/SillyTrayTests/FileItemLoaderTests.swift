import SillyTrayCore
import Foundation
import Testing

@Suite("SillyTrayCore Tests")
struct FileItemLoaderTests {
    @Test("Skips hidden files, sorts newest first, and respects display mode limits")
    func loaderSortingAndLimits() throws {
        let tempDir = FileManager.default.temporaryDirectory
            .appendingPathComponent("SillyTrayTests-\(UUID().uuidString)", isDirectory: true)
        try FileManager.default.createDirectory(at: tempDir, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: tempDir) }

        let hiddenURL = tempDir.appendingPathComponent(".hidden-file")
        try Data("hidden".utf8).write(to: hiddenURL)

        let baseDate = Date(timeIntervalSince1970: 1_700_000_000)
        for index in 1...25 {
            let fileURL = tempDir.appendingPathComponent(String(format: "file-%02d.txt", index))
            try Data("content-\(index)".utf8).write(to: fileURL)
            let modified = baseDate.addingTimeInterval(TimeInterval(index * 60))
            try FileManager.default.setAttributes([.modificationDate: modified], ofItemAtPath: fileURL.path)
        }

        let compact = FileItemLoader.loadItems(in: tempDir, mode: .compact)
        #expect(compact.totalCount == 25)
        #expect(compact.items.count == 8)
        #expect(compact.items.first?.name == "file-25.txt")
        #expect(compact.items.last?.name == "file-18.txt")
        #expect(!compact.items.contains(where: { $0.name.hasPrefix(".") }))
        #expect(!compact.isPermissionDenied)

        let recent = FileItemLoader.loadItems(in: tempDir, mode: .recent)
        #expect(recent.totalCount == 25)
        #expect(recent.items.count == 20)
        #expect(recent.items.first?.name == "file-25.txt")
        #expect(recent.items.last?.name == "file-06.txt")

        let all = FileItemLoader.loadItems(in: tempDir, mode: .all)
        #expect(all.totalCount == 25)
        #expect(all.items.count == 25)
        #expect(all.items.last?.name == "file-01.txt")
    }

    @Test("Formats metadata for files and folders")
    func metadataFormatting() {
        let now = Date(timeIntervalSince1970: 1_700_000_000)
        let fileItem = FileItem(
            url: URL(fileURLWithPath: "/tmp/screenshot.png"),
            name: "screenshot.png",
            dateAdded: now.addingTimeInterval(-120),
            fileSize: 2048,
            isDirectory: false,
            isPackage: false
        )
        let folderItem = FileItem(
            url: URL(fileURLWithPath: "/tmp/Archive"),
            name: "Archive",
            dateAdded: now.addingTimeInterval(-20),
            fileSize: nil,
            isDirectory: true,
            isPackage: false
        )

        #expect(FileMetadataFormatter.formatDate(fileItem.dateAdded, now: now) == "2m ago")
        #expect(FileMetadataFormatter.formatSize(for: fileItem) != nil)
        #expect(FileMetadataFormatter.formatDate(folderItem.dateAdded, now: now) == "Just now")
        #expect(FileMetadataFormatter.formatSize(for: folderItem) == "Folder")
    }

    @Test("AppSettings persists display mode and selected tab")
    @MainActor
    func settingsPersistence() {
        let suiteName = "com.trnqlo85.SillyTray.tests.\(UUID().uuidString)"
        let defaults = UserDefaults(suiteName: suiteName)!
        defer { defaults.removePersistentDomain(forName: suiteName) }

        let settings = AppSettings(defaults: defaults)
        #expect(settings.displayMode == .recent)
        #expect(settings.selectedTab == .downloads)

        settings.displayMode = .compact
        settings.selectedTab = .desktop

        let reloaded = AppSettings(defaults: defaults)
        #expect(reloaded.displayMode == .compact)
        #expect(reloaded.selectedTab == .desktop)
    }
}
