import Foundation

/// Standalone GitHub Releases API update checker.
///
/// Queries `GET https://api.github.com/repos/{owner}/{repo}/releases/latest`
/// and compares the published release tag against your app's `CFBundleShortVersionString`.
/// Zero third-party dependencies — drop this file into any Swift/macOS repository and
/// initialize `GitHubUpdateChecker(owner: "...", repo: "...")` to notify users when
/// a newer release is available to download.
public struct SemanticVersion: Comparable, Equatable, Hashable, Sendable, CustomStringConvertible {
    public let major: Int
    public let minor: Int
    public let patch: Int
    public let prerelease: String?

    public init?(_ raw: String) {
        var trimmed = raw.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return nil }

        if trimmed.hasPrefix("v") || trimmed.hasPrefix("V") {
            trimmed.removeFirst()
        }
        guard !trimmed.isEmpty else { return nil }

        let coreString: String
        let prereleaseTag: String?
        if let dashIndex = trimmed.firstIndex(of: "-") {
            coreString = String(trimmed[..<dashIndex])
            let suffix = String(trimmed[trimmed.index(after: dashIndex)...])
            guard !suffix.isEmpty else { return nil }
            prereleaseTag = suffix
        } else {
            coreString = trimmed
            prereleaseTag = nil
        }

        let parts = coreString.split(separator: ".", omittingEmptySubsequences: false)
        guard (1...3).contains(parts.count) else { return nil }

        var numbers: [Int] = []
        numbers.reserveCapacity(3)
        for part in parts {
            guard !part.isEmpty,
                  part.allSatisfy(\.isASCII),
                  part.allSatisfy(\.isNumber),
                  let value = Int(part),
                  value >= 0
            else {
                return nil
            }
            numbers.append(value)
        }

        self.major = numbers[0]
        self.minor = numbers.count > 1 ? numbers[1] : 0
        self.patch = numbers.count > 2 ? numbers[2] : 0
        self.prerelease = prereleaseTag
    }

    public static func < (lhs: SemanticVersion, rhs: SemanticVersion) -> Bool {
        if lhs.major != rhs.major { return lhs.major < rhs.major }
        if lhs.minor != rhs.minor { return lhs.minor < rhs.minor }
        if lhs.patch != rhs.patch { return lhs.patch < rhs.patch }

        switch (lhs.prerelease, rhs.prerelease) {
        case (nil, nil):
            return false
        case (_?, nil):
            return true
        case (nil, _?):
            return false
        case let (l?, r?):
            return l < r
        }
    }

    public var description: String {
        let base = "\(major).\(minor).\(patch)"
        if let prerelease {
            return "\(base)-\(prerelease)"
        }
        return base
    }
}

public struct GitHubRelease: Equatable, Sendable {
    public let version: SemanticVersion
    public let tagName: String
    public let releaseURL: URL
    public let downloadURL: URL?
    public let notes: String

    public init(
        version: SemanticVersion,
        tagName: String,
        releaseURL: URL,
        downloadURL: URL?,
        notes: String
    ) {
        self.version = version
        self.tagName = tagName
        self.releaseURL = releaseURL
        self.downloadURL = downloadURL
        self.notes = notes
    }
}

public enum UpdateCheckResult: Equatable, Sendable {
    case updateAvailable(GitHubRelease)
    case upToDate(current: SemanticVersion, latest: SemanticVersion)
}

public enum UpdateCheckError: Error, Equatable, Sendable {
    case invalidCurrentVersion(String)
    case invalidResponse
    case httpError(Int)
    case noPublishedRelease
    case invalidReleasePayload
}

public final class GitHubUpdateChecker: Sendable {
    public typealias DataFetcher = @Sendable (URLRequest) async throws -> (Data, URLResponse)

    public let owner: String
    public let repo: String
    public let preferredAssetExtension: String
    private let fetcher: DataFetcher

    public init(
        owner: String,
        repo: String,
        preferredAssetExtension: String = ".dmg",
        fetcher: DataFetcher? = nil
    ) {
        self.owner = owner
        self.repo = repo
        self.preferredAssetExtension = preferredAssetExtension
        self.fetcher = fetcher ?? { request in
            try await URLSession.shared.data(for: request)
        }
    }

    public func checkForUpdate(currentVersion: String) async throws -> UpdateCheckResult {
        guard let current = SemanticVersion(currentVersion) else {
            throw UpdateCheckError.invalidCurrentVersion(currentVersion)
        }

        guard let endpoint = URL(string: "https://api.github.com/repos/\(owner)/\(repo)/releases/latest") else {
            throw UpdateCheckError.invalidReleasePayload
        }

        var request = URLRequest(url: endpoint)
        request.httpMethod = "GET"
        request.timeoutInterval = 10
        request.setValue("application/vnd.github+json", forHTTPHeaderField: "Accept")
        request.setValue("\(repo)/\(currentVersion)", forHTTPHeaderField: "User-Agent")
        request.setValue("2022-11-28", forHTTPHeaderField: "X-GitHub-Api-Version")

        let (data, response) = try await fetcher(request)
        guard let httpResponse = response as? HTTPURLResponse else {
            throw UpdateCheckError.invalidResponse
        }

        if httpResponse.statusCode == 404 {
            throw UpdateCheckError.noPublishedRelease
        }
        guard (200...299).contains(httpResponse.statusCode) else {
            throw UpdateCheckError.httpError(httpResponse.statusCode)
        }

        let decoded: LatestReleasePayload
        do {
            decoded = try JSONDecoder().decode(LatestReleasePayload.self, from: data)
        } catch {
            throw UpdateCheckError.invalidReleasePayload
        }

        if decoded.draft == true || decoded.prerelease == true {
            throw UpdateCheckError.noPublishedRelease
        }

        guard let latest = SemanticVersion(decoded.tagName),
              let releaseURL = URL(string: decoded.htmlURL)
        else {
            throw UpdateCheckError.invalidReleasePayload
        }

        let targetExtension = preferredAssetExtension.lowercased()
        let downloadURL = decoded.assets?
            .first(where: { $0.name.lowercased().hasSuffix(targetExtension) })
            .flatMap { URL(string: $0.browserDownloadURL) }

        if latest > current {
            let release = GitHubRelease(
                version: latest,
                tagName: decoded.tagName,
                releaseURL: releaseURL,
                downloadURL: downloadURL,
                notes: decoded.body ?? ""
            )
            return .updateAvailable(release)
        }

        return .upToDate(current: current, latest: latest)
    }
}

private struct LatestReleasePayload: Decodable {
    struct Asset: Decodable {
        let name: String
        let browserDownloadURL: String

        enum CodingKeys: String, CodingKey {
            case name
            case browserDownloadURL = "browser_download_url"
        }
    }

    let tagName: String
    let htmlURL: String
    let body: String?
    let draft: Bool?
    let prerelease: Bool?
    let assets: [Asset]?

    enum CodingKeys: String, CodingKey {
        case tagName = "tag_name"
        case htmlURL = "html_url"
        case body
        case draft
        case prerelease
        case assets
    }
}
