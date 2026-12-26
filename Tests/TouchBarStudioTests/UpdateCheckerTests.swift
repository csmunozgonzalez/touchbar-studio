// SPDX-License-Identifier: GPL-3.0-or-later
// Copyright (c) 2026 Cristian Stiven Muñoz González

import Foundation
import XCTest
@testable import TouchBarStudio

final class UpdateCheckerTests: XCTestCase {
    func testSemVerComparisonHandlesStandardAndDoubleDigitReleases() {
        XCTAssertTrue(UpdateChecker.isNewerVersion(remote: "v1.3.0", current: "1.2.0"))
        XCTAssertTrue(UpdateChecker.isNewerVersion(remote: "1.10.0", current: "1.2.0"))
        XCTAssertTrue(UpdateChecker.isNewerVersion(remote: "2.0.0", current: "1.9.9"))
        XCTAssertTrue(UpdateChecker.isNewerVersion(remote: "1.2.1", current: "1.2"))

        XCTAssertFalse(UpdateChecker.isNewerVersion(remote: "v1.2.0", current: "1.2.0"))
        XCTAssertFalse(UpdateChecker.isNewerVersion(remote: "1.1.9", current: "1.2.0"))
        XCTAssertFalse(UpdateChecker.isNewerVersion(remote: "invalid", current: "1.2.0"))
    }

    func testParseLatestReleaseReturnsAvailableUpdateWhenNewer() throws {
        let json = """
        {
          "tag_name": "v1.4.0",
          "name": "TouchBar Studio v1.4.0",
          "html_url": "https://github.com/csmunozgonzalez/touchbar-studio/releases/tag/v1.4.0",
          "draft": false,
          "prerelease": false
        }
        """.data(using: .utf8)!

        let result = try UpdateChecker.parseLatestRelease(data: json, currentVersion: "1.3.0")
        XCTAssertEqual(
            result,
            .updateAvailable(
                AppUpdateInfo(
                    version: "1.4.0",
                    releaseURL: URL(string: "https://github.com/csmunozgonzalez/touchbar-studio/releases/tag/v1.4.0")!,
                    summary: "TouchBar Studio v1.4.0"
                )
            )
        )
    }

    func testParseLatestReleaseSkipsPrereleaseAndDraft() throws {
        let prereleaseJSON = """
        {
          "tag_name": "v2.0.0-beta.1",
          "html_url": "https://github.com/csmunozgonzalez/touchbar-studio/releases/tag/v2.0.0-beta.1",
          "draft": false,
          "prerelease": true
        }
        """.data(using: .utf8)!
        XCTAssertEqual(try UpdateChecker.parseLatestRelease(data: prereleaseJSON, currentVersion: "1.3.0"), .upToDate(current: "1.3.0"))

        let draftJSON = """
        {
          "tag_name": "v2.0.0",
          "html_url": "https://github.com/csmunozgonzalez/touchbar-studio/releases/tag/v2.0.0",
          "draft": true,
          "prerelease": false
        }
        """.data(using: .utf8)!
        XCTAssertEqual(try UpdateChecker.parseLatestRelease(data: draftJSON, currentVersion: "1.3.0"), .upToDate(current: "1.3.0"))
    }

    func testParseLatestReleaseReturnsUpToDateForSameOrOlderVersion() throws {
        let sameJSON = """
        {
          "tag_name": "v1.3.0",
          "html_url": "https://github.com/csmunozgonzalez/touchbar-studio/releases/tag/v1.3.0",
          "draft": false,
          "prerelease": false
        }
        """.data(using: .utf8)!
        XCTAssertEqual(try UpdateChecker.parseLatestRelease(data: sameJSON, currentVersion: "1.3.0"), .upToDate(current: "1.3.0"))
    }

    func testDownloadLinkNeverLeavesThisProject() {
        let good = "https://github.com/csmunozgonzalez/touchbar-studio/releases/tag/v1.4.0"
        XCTAssertEqual(UpdateChecker.safeReleaseURL(good).absoluteString, good)
        for bad in ["https://example.com/csmunozgonzalez/touchbar-studio/releases/x", "http://github.com/csmunozgonzalez/touchbar-studio/releases/x",
                    "https://github.com/other/touchbar-studio/releases/x", "file:///Applications", ""] {
            XCTAssertEqual(UpdateChecker.safeReleaseURL(bad), UpdateChecker.releasesPageURL, bad)
        }
    }

    func testAutomaticCheckThrottling() {
        let suite = "UpdateCheckerTests.\(UUID().uuidString)"
        let defaults = UserDefaults(suiteName: suite)!
        defer { defaults.removePersistentDomain(forName: suite) }

        let t0 = Date(timeIntervalSince1970: 1_800_000_000)
        XCTAssertTrue(UpdateChecker.shouldRunAutomaticCheck(preferences: defaults, now: t0))

        UpdateChecker.recordCheckTimestamp(preferences: defaults, now: t0)
        XCTAssertFalse(UpdateChecker.shouldRunAutomaticCheck(preferences: defaults, now: t0.addingTimeInterval(3600)))
        XCTAssertTrue(UpdateChecker.shouldRunAutomaticCheck(preferences: defaults, now: t0.addingTimeInterval(13 * 3600)))
    }
}
