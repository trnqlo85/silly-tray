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

    @Test("AppSettings persists language and update preferences")
    @MainActor
    func settingsPersistsLanguageAndUpdatePrefs() {
        let suiteName = "com.trnqlo85.SillyTray.tests.\(UUID().uuidString)"
        let defaults = UserDefaults(suiteName: suiteName)!
        defer { defaults.removePersistentDomain(forName: suiteName) }

        let settings = AppSettings(defaults: defaults)
        #expect(settings.language == .system)
        #expect(settings.autoCheckForUpdates == true)
        #expect(settings.lastUpdateCheckDate == nil)
        #expect(settings.dismissedUpdateVersion == nil)

        let checkDate = Date(timeIntervalSince1970: 1_750_000_000)
        settings.language = .japanese
        settings.autoCheckForUpdates = false
        settings.lastUpdateCheckDate = checkDate
        settings.dismissedUpdateVersion = "1.2.0"

        let reloaded = AppSettings(defaults: defaults)
        #expect(reloaded.language == .japanese)
        #expect(reloaded.autoCheckForUpdates == false)
        #expect(reloaded.lastUpdateCheckDate == checkDate)
        #expect(reloaded.dismissedUpdateVersion == "1.2.0")
    }

    @Test("AppLanguage resolves all 9 supported languages, fallback, and explicit override")
    func languageResolution() {
        let cases: [(String, AppLanguage)] = [
            ("en-US", .english),
            ("es-MX", .spanish),
            ("de-DE", .german),
            ("fr-FR", .french),
            ("pt-BR", .portuguese),
            ("it-IT", .italian),
            ("ja-JP", .japanese),
            ("zh-Hans-CN", .chineseSimplified),
            ("ko-KR", .korean),
            ("sv-SE", .english)
        ]

        for (tag, expected) in cases {
            #expect(AppLanguage.system.resolved(preferredLanguages: [tag]) == expected)
        }

        #expect(AppLanguage.system.resolved(preferredLanguages: ["sv-SE", "de-DE"]) == .german)
        #expect(AppLanguage.french.resolved(preferredLanguages: ["ja-JP"]) == .french)
    }

    @Test("L10n provides non-empty strings across all 9 languages and formats metadata")
    func localizationCompleteness() {
        let now = Date(timeIntervalSince1970: 1_700_000_000)
        let recentFile = FileItem(
            url: URL(fileURLWithPath: "/tmp/doc.pdf"),
            name: "doc.pdf",
            dateAdded: now.addingTimeInterval(-10),
            fileSize: 1024,
            isDirectory: false,
            isPackage: false
        )
        let folder = FileItem(
            url: URL(fileURLWithPath: "/tmp/Notes"),
            name: "Notes",
            dateAdded: now.addingTimeInterval(-10),
            fileSize: nil,
            isDirectory: true,
            isPackage: false
        )

        #expect(AppLanguage.supportedLanguages.count == 9)

        for lang in AppLanguage.supportedLanguages {
            let l10n = L10n(language: lang)
            #expect(!lang.nativeName.isEmpty)
            #expect(!l10n.downloads.isEmpty)
            #expect(!l10n.desktop.isEmpty)
            #expect(!l10n.folder.isEmpty)
            #expect(!l10n.checkForUpdates.isEmpty)
            #expect(!l10n.updateBannerTitle("1.1.0").isEmpty)
            #expect(!l10n.updateAlertNewVersionMessage(current: "1.0.0", latest: "1.1.0").isEmpty)
            #expect(!FileMetadataFormatter.formatDate(recentFile.dateAdded, now: now, language: lang).isEmpty)
            #expect(!FileMetadataFormatter.formatSize(for: folder, language: lang)!.isEmpty)
        }

        #expect(FileMetadataFormatter.formatDate(recentFile.dateAdded, now: now, language: .spanish) == "Hace un momento")
        #expect(FileMetadataFormatter.formatSize(for: folder, language: .spanish) == "Carpeta")
        #expect(FileMetadataFormatter.formatDate(recentFile.dateAdded, now: now, language: .german) == "Gerade eben")
        #expect(FileMetadataFormatter.formatSize(for: folder, language: .german) == "Ordner")
        #expect(FileMetadataFormatter.formatDate(recentFile.dateAdded, now: now, language: .japanese) == "たった今")
        #expect(FileMetadataFormatter.formatSize(for: folder, language: .japanese) == "フォルダ")
    }

    @Test("SemanticVersion parses and compares versions correctly")
    func semanticVersionParsingAndComparison() {
        #expect(SemanticVersion("v1.1.0")! > SemanticVersion("1.0.0")!)
        #expect(SemanticVersion("1.10.0")! > SemanticVersion("1.2.0")!)
        #expect(SemanticVersion("1.1.0-beta.1")! < SemanticVersion("1.1.0")!)
        #expect(SemanticVersion("v1.2") == SemanticVersion("1.2.0"))
        #expect(SemanticVersion("") == nil)
        #expect(SemanticVersion("v") == nil)
        #expect(SemanticVersion("1.2.x") == nil)
        #expect(SemanticVersion("1.2.3-") == nil)
        #expect(SemanticVersion("1.2.3.4") == nil)
    }

    @Test("GitHubUpdateChecker detects newer release and DMG download URL")
    func githubUpdateAvailable() async throws {
        let json = """
        {
          "tag_name": "v1.1.0",
          "html_url": "https://github.com/trnqlo85/silly-tray/releases/tag/v1.1.0",
          "body": "Multi-language support",
          "draft": false,
          "prerelease": false,
          "assets": [
            {
              "name": "SillyTray-1.1.0.dmg.sha256",
              "browser_download_url": "https://github.com/trnqlo85/silly-tray/releases/download/v1.1.0/SillyTray-1.1.0.dmg.sha256"
            },
            {
              "name": "SillyTray-1.1.0.dmg",
              "browser_download_url": "https://github.com/trnqlo85/silly-tray/releases/download/v1.1.0/SillyTray-1.1.0.dmg"
            }
          ]
        }
        """

        let checker = GitHubUpdateChecker(owner: "trnqlo85", repo: "silly-tray") { request in
            let response = HTTPURLResponse(
                url: request.url!,
                statusCode: 200,
                httpVersion: nil,
                headerFields: nil
            )!
            return (Data(json.utf8), response)
        }

        let result = try await checker.checkForUpdate(currentVersion: "1.0.0")
        guard case let .updateAvailable(release) = result else {
            Issue.record("Expected updateAvailable, got \(result)")
            return
        }

        #expect(release.version == SemanticVersion("1.1.0"))
        #expect(release.tagName == "v1.1.0")
        #expect(release.releaseURL.absoluteString == "https://github.com/trnqlo85/silly-tray/releases/tag/v1.1.0")
        #expect(release.downloadURL?.absoluteString == "https://github.com/trnqlo85/silly-tray/releases/download/v1.1.0/SillyTray-1.1.0.dmg")
        #expect(release.notes == "Multi-language support")
    }

    @Test("GitHubUpdateChecker returns upToDate, handles drafts, and surfaces HTTP errors")
    func githubUpdateEdgeCases() async throws {
        let sameVersionJSON = """
        {
          "tag_name": "v1.1.0",
          "html_url": "https://github.com/trnqlo85/silly-tray/releases/tag/v1.1.0",
          "draft": false,
          "prerelease": false,
          "assets": []
        }
        """
        let upToDateChecker = GitHubUpdateChecker(owner: "trnqlo85", repo: "silly-tray") { request in
            let response = HTTPURLResponse(url: request.url!, statusCode: 200, httpVersion: nil, headerFields: nil)!
            return (Data(sameVersionJSON.utf8), response)
        }
        let upToDateResult = try await upToDateChecker.checkForUpdate(currentVersion: "1.1.0")
        #expect(upToDateResult == .upToDate(current: SemanticVersion("1.1.0")!, latest: SemanticVersion("1.1.0")!))

        let prereleaseJSON = """
        {
          "tag_name": "v2.0.0-beta.1",
          "html_url": "https://github.com/trnqlo85/silly-tray/releases/tag/v2.0.0-beta.1",
          "draft": false,
          "prerelease": true,
          "assets": []
        }
        """
        let prereleaseChecker = GitHubUpdateChecker(owner: "trnqlo85", repo: "silly-tray") { request in
            let response = HTTPURLResponse(url: request.url!, statusCode: 200, httpVersion: nil, headerFields: nil)!
            return (Data(prereleaseJSON.utf8), response)
        }
        await #expect(throws: UpdateCheckError.noPublishedRelease) {
            try await prereleaseChecker.checkForUpdate(currentVersion: "1.1.0")
        }

        let http500Checker = GitHubUpdateChecker(owner: "trnqlo85", repo: "silly-tray") { request in
            let response = HTTPURLResponse(url: request.url!, statusCode: 500, httpVersion: nil, headerFields: nil)!
            return (Data(), response)
        }
        await #expect(throws: UpdateCheckError.httpError(500)) {
            try await http500Checker.checkForUpdate(currentVersion: "1.1.0")
        }
    }
}
