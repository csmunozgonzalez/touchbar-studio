// SPDX-License-Identifier: GPL-3.0-or-later
// Copyright (c) 2026 Cristian Stiven Muñoz González

import Foundation

struct AppUpdateInfo: Equatable, Sendable {
    let version: String
    let releaseURL: URL
    let summary: String
}

enum UpdateCheckResult: Equatable, Sendable {
    case updateAvailable(AppUpdateInfo)
    case upToDate(current: String)
    case failed(String)
}

enum UpdateChecker {
    static let latestReleaseEndpoint = URL(string: "https://api.github.com/repos/csmunozgonzalez/touchbar-studio/releases/latest")!
    static let releasesPageURL = URL(string: "https://github.com/csmunozgonzalez/touchbar-studio/releases/latest")!
    static let lastCheckTimestampKey = "updates.lastCheckedAt"
    static let minimumAutoCheckInterval: TimeInterval = 12 * 60 * 60

    private struct GitHubReleasePayload: Decodable {
        let tagName: String
        let htmlURL: String
        let name: String?
        let body: String?
        let draft: Bool?
        let prerelease: Bool?

        enum CodingKeys: String, CodingKey {
            case tagName = "tag_name"
            case htmlURL = "html_url"
            case name
            case body
            case draft
            case prerelease
        }
    }

    static func currentAppVersion(bundle: Bundle = .main) -> String {
        (bundle.object(forInfoDictionaryKey: "CFBundleShortVersionString") as? String)?
            .trimmingCharacters(in: .whitespacesAndNewlines) ?? "1.2.1"
    }

    static func cleanVersionString(_ raw: String) -> String {
        var s = raw.trimmingCharacters(in: .whitespacesAndNewlines)
        if s.hasPrefix("v") || s.hasPrefix("V") {
            s.removeFirst()
        }
        return s
    }

    static func parseVersionComponents(_ raw: String) -> [Int]? {
        let cleaned = cleanVersionString(raw)
        guard !cleaned.isEmpty else { return nil }
        let core = cleaned.split(separator: "-", maxSplits: 1, omittingEmptySubsequences: true).first.map(String.init) ?? cleaned
        let parts = core.split(separator: ".", omittingEmptySubsequences: false)
        guard !parts.isEmpty else { return nil }
        var nums: [Int] = []
        for p in parts {
            guard let n = Int(p), n >= 0 else { return nil }
            nums.append(n)
        }
        return nums
    }

    static func isNewerVersion(remote: String, current: String) -> Bool {
        guard let r = parseVersionComponents(remote),
              let c = parseVersionComponents(current) else {
            return false
        }
        let count = max(r.count, c.count)
        for i in 0..<count {
            let rv = i < r.count ? r[i] : 0
            let cv = i < c.count ? c[i] : 0
            if rv != cv { return rv > cv }
        }
        return false
    }

    /// The download button only opens this project's releases, whatever the answer says.
    static func safeReleaseURL(_ raw: String) -> URL {
        guard let url = URL(string: raw), url.scheme == "https", url.host == "github.com",
              url.path.hasPrefix("/csmunozgonzalez/touchbar-studio/releases/"), !url.path.contains("..") else { return releasesPageURL }
        return url
    }

    static func parseLatestRelease(data: Data, currentVersion: String) throws -> UpdateCheckResult {
        let payload = try JSONDecoder().decode(GitHubReleasePayload.self, from: data)
        if payload.draft == true || payload.prerelease == true {
            return .upToDate(current: cleanVersionString(currentVersion))
        }
        let remoteClean = cleanVersionString(payload.tagName)
        guard isNewerVersion(remote: remoteClean, current: currentVersion) else {
            return .upToDate(current: cleanVersionString(currentVersion))
        }
        let url = safeReleaseURL(payload.htmlURL)
        let title = (payload.name ?? "").trimmingCharacters(in: .whitespacesAndNewlines)
        let summary = title.isEmpty ? "TouchBar Studio v\(remoteClean)" : title
        return .updateAvailable(AppUpdateInfo(version: remoteClean, releaseURL: url, summary: summary))
    }

    static func shouldRunAutomaticCheck(preferences: UserDefaults = .standard, now: Date = Date()) -> Bool {
        let last = preferences.double(forKey: lastCheckTimestampKey)
        guard last > 0 else { return true }
        return now.timeIntervalSince1970 - last >= minimumAutoCheckInterval
    }

    static func recordCheckTimestamp(preferences: UserDefaults = .standard, now: Date = Date()) {
        preferences.set(now.timeIntervalSince1970, forKey: lastCheckTimestampKey)
    }

    static func fetchLatestRelease(currentVersion: String, session: URLSession = .shared) async -> UpdateCheckResult {
        var req = URLRequest(url: latestReleaseEndpoint, cachePolicy: .reloadIgnoringLocalCacheData, timeoutInterval: 8.0)
        req.setValue("application/vnd.github+json", forHTTPHeaderField: "Accept")
        req.setValue("TouchBarStudio/\(cleanVersionString(currentVersion))", forHTTPHeaderField: "User-Agent")

        do {
            let (data, response) = try await session.data(for: req)
            if let http = response as? HTTPURLResponse, !(200...299).contains(http.statusCode) {
                return .failed("HTTP \(http.statusCode)")
            }
            return try parseLatestRelease(data: data, currentVersion: currentVersion)
        } catch {
            return .failed(error.localizedDescription)
        }
    }
}
