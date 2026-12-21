// SPDX-License-Identifier: GPL-3.0-or-later
import XCTest
@testable import TouchBarStudio

final class ConfigurationTests: XCTestCase {
    private let directory = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
    private let suite = UUID().uuidString
    private lazy var preferences = UserDefaults(suiteName: suite)!
    private lazy var files = ConfigurationStore(directory: directory)
    private var button: StudioButtonItem {
        StudioButtonItem(title: "Demo", color: RGBAColor(r: 1, g: 1, b: 1), script: "sample")
    }
    private var sample: StudioConfigV3 {
        StudioConfigV3(profiles: [TouchBarProfile(name: "Custom", buttons: [button])], rightWidgets: [])
    }

    override func setUpWithError() throws {
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
    }

    override func tearDownWithError() throws {
        preferences.removePersistentDomain(forName: suite)
        try FileManager.default.removeItem(at: directory)
    }

    @MainActor private func makeStore() -> TouchBarStore {
        TouchBarStore(files: files, preferences: preferences, startServices: false)
    }

    @MainActor func testFirstLaunchEmptyDockAndImmediateExit() async throws {
        let store = makeStore()
        XCTAssertFalse(store.needsRecovery)
        XCTAssertFalse(store.profiles.isEmpty)
        store.profiles[0].name = "Renamed"
        store.rightWidgets = []
        XCTAssertTrue(store.flushPendingChanges())
        let reopened = makeStore()
        XCTAssertEqual(reopened.profiles[0].name, "Renamed")
        XCTAssertEqual(reopened.rightWidgets, [])
    }

    @MainActor func testV2PreservesOriginal() async throws {
        let old = LegacyStudioConfigV2(buttons: [button], liveBarEnabled: false)
        let bytes = try JSONEncoder().encode(old)
        try bytes.write(to: files.url)
        let store = makeStore()
        XCTAssertEqual(store.currentButtons, old.buttons)
        XCTAssertFalse(store.liveBarEnabled)
        XCTAssertEqual(try Data(contentsOf: files.original), bytes)
        XCTAssertEqual(try files.load()?.schemaVersion, 3)
    }

    @MainActor func testMissingLegacySetting() async throws {
        var object = try XCTUnwrap(JSONSerialization.jsonObject(with: JSONEncoder().encode(sample)) as? [String: Any])
        object.removeValue(forKey: "schemaVersion")
        object.removeValue(forKey: "showLiveCPU")
        try JSONSerialization.data(withJSONObject: object).write(to: files.url)
        let store = makeStore()
        XCTAssertFalse(store.needsRecovery)
        XCTAssertEqual(store.activeProfile?.name, "Custom")
        XCTAssertEqual(store.rightWidgets, [])
    }

    @MainActor func testCorruptedFileSurvivesLaunchAndEdit() async throws {
        let broken = Data("{".utf8)
        try broken.write(to: files.url)
        let store = makeStore()
        XCTAssertTrue(store.needsRecovery)
        store.profiles[0].name = "Ignored"
        XCTAssertFalse(store.saveConfigImmediate())
        XCTAssertTrue(makeStore().needsRecovery)
        XCTAssertEqual(try Data(contentsOf: files.url), broken)
        try store.install(sample, approved: [])
        XCTAssertEqual(try files.load()?.profiles.first?.name, "Custom")
        let preserved = try FileManager.default.contentsOfDirectory(at: directory, includingPropertiesForKeys: nil)
        XCTAssertTrue(try preserved.contains { try Data(contentsOf: $0) == broken })
    }

    @MainActor func testLegacyClipboardRequiresNewChoiceEvenAfterRestart() async throws {
        var old = sample
        old.schemaVersion = nil
        old.miniApps = MiniAppsConfig(clipboardHistoryEnabled: true)
        try JSONEncoder().encode(old).write(to: files.url)
        let store = makeStore()
        XCTAssertTrue(store.showClipboardChoice)
        XCTAssertFalse(store.clipboard.enabled)
        let reopened = makeStore()
        XCTAssertTrue(reopened.showClipboardChoice)
        reopened.setClipboardConsent(false)
        XCTAssertFalse(makeStore().showClipboardChoice)
    }

    @MainActor func testStructuredActionDiscardsScriptAndUntrustedGrants() async throws {
        var config = sample
        config.authorizationScope = UUID()
        config.profiles[0].buttons[0].kind = .webURL
        config.profiles[0].buttons[0].script = "#builtin:lock"
        config.rightWidgets = [RightWidgetItem(kind: .clock, width: 64, script: "ignored")]
        let store = makeStore()
        try store.install(config, approved: [])
        XCTAssertEqual(store.currentButtons[0].script, "")
        XCTAssertEqual(store.rightWidgets[0].script, "")
        XCTAssertNotEqual(try files.load()?.authorizationScope, config.authorizationScope)
    }

    @MainActor func testRecoveryFromValidBackup() async throws {
        let old = sample
        let backup = try JSONEncoder().encode(old)
        try backup.write(to: files.backup)
        try Data("bad".utf8).write(to: files.url)
        let store = makeStore()
        XCTAssertTrue(store.needsRecovery)
        try store.install(ConfigurationStore.decode(Data(contentsOf: files.backup)), approved: [])
        XCTAssertFalse(store.needsRecovery)
        XCTAssertEqual(try Data(contentsOf: files.backup), backup)
        XCTAssertEqual(makeStore().profiles, old.profiles)
    }

    func testRejectInvalidValuesBeforeSaving() throws {
        for modify: (inout StudioConfigV3) -> Void in [
            { $0.schemaVersion = 4 }, { $0.activeProfileIndex = -1 },
            { $0.profiles.append($0.profiles[0]) }, { $0.miniApps = MiniAppsConfig(pomoWorkMinutes: Int.max) }
        ] {
            var config = sample
            modify(&config)
            XCTAssertThrowsError(try ConfigurationStore.decode(JSONEncoder().encode(config)))
        }
    }

    func testMissingMainFileWithBackupAndConcurrentEdit() throws {
        XCTAssertNil(try files.load())
        try files.save(sample)
        let bytes = try Data(contentsOf: files.url)
        try files.save(sample)
        XCTAssertEqual(try Data(contentsOf: files.backup), bytes)
        let edited = Data("edited".utf8)
        try edited.write(to: files.url)
        XCTAssertThrowsError(try files.save(sample))
        XCTAssertEqual(try Data(contentsOf: files.url), edited)
        try FileManager.default.removeItem(at: files.url)
        XCTAssertThrowsError(try files.load())
        XCTAssertTrue(files.blocked)
    }

    @MainActor func testFailedBackupDoesNotReplaceConfigurationOrGrants() async throws {
        let store = makeStore()
        let candidate = sample
        let approved = ReviewableAction.list(candidate)
        try store.install(candidate, approved: approved)
        let bytes = try Data(contentsOf: files.url)
        let scope = try XCTUnwrap(files.load()?.authorizationScope)
        try FileManager.default.removeItem(at: files.backup)
        try FileManager.default.createDirectory(at: files.backup, withIntermediateDirectories: false)
        XCTAssertThrowsError(try store.install(sample, approved: []))
        XCTAssertEqual(try Data(contentsOf: files.url), bytes)
        XCTAssertEqual(store.profiles, candidate.profiles)
        XCTAssertTrue(ActionExecutor(preferences: preferences).allows(approved[0], scope: scope))
    }

    @MainActor func testImportConsentIsolationAndReauthorization() async throws {
        let store = makeStore()
        var config = sample
        config.miniApps = MiniAppsConfig(clipboardHistoryEnabled: true)
        let actions = ReviewableAction.list(config)
        store.profiles[0].name = "Pending"
        try store.install(config, approved: actions)
        XCTAssertFalse(store.clipboard.enabled)
        XCTAssertFalse(store.miniApps.clipboardHistoryEnabled)
        XCTAssertFalse(preferences.bool(forKey: ClipboardHistory.consentKey))
        let first = try XCTUnwrap(files.load()?.authorizationScope)
        XCTAssertTrue(ActionExecutor(preferences: preferences).allows(actions[0], scope: first))
        store.profiles[0].buttons[0].script = "changed"
        XCTAssertFalse(ActionExecutor(preferences: preferences).allows(actions[0], scope: first))
        try store.install(config, approved: actions)
        try store.install(config, approved: [])
        try await Task.sleep(nanoseconds: 250_000_000)
        let reloaded = try XCTUnwrap(files.load())
        let second = try XCTUnwrap(reloaded.authorizationScope)
        XCTAssertNotEqual(first, second)
        XCTAssertEqual(reloaded.profiles, config.profiles)
        XCTAssertFalse(ActionExecutor(preferences: preferences).allows(actions[0], scope: second))
        let exported = directory.appendingPathComponent("export.json")
        try files.export(reloaded, to: exported)
        XCTAssertNil(try ConfigurationStore.decode(Data(contentsOf: exported)).authorizationScope)
        XCTAssertThrowsError(try files.export(reloaded, to: files.url))
    }

    func testReviewIncludesDisabledProfilesAndPinnedScripts() throws {
        var config = sample
        var shortcut = button
        shortcut.kind = .macShortcut
        shortcut.targetValue = "Test Shortcut"
        shortcut.enabled = false
        config.profiles.append(TouchBarProfile(name: "Other", buttons: [shortcut]))
        config.rightWidgets = [RightWidgetItem(kind: .pinnedScript, width: 50, script: "sample")]
        let actions = ReviewableAction.list(config)
        XCTAssertEqual(actions.count, 3)
        var calls: [[String]] = []
        let executor = ActionExecutor(preferences: preferences) { _, arguments in calls.append(arguments) }
        let scope = UUID()
        for action in actions { XCTAssertEqual(executor.run(action, scope: scope), .blocked) }
        XCTAssertTrue(calls.isEmpty)
        executor.replaceGrants([actions[1]], scope: scope)
        XCTAssertEqual(executor.run(actions[0], scope: scope), .blocked)
        XCTAssertEqual(executor.run(actions[1], scope: scope), .started)
        XCTAssertEqual(executor.run(actions[2], scope: scope), .blocked)
        shortcut.id = UUID()
        XCTAssertEqual(executor.run(try XCTUnwrap(ReviewableAction(shortcut, profile: "Copy")), scope: scope), .blocked)
        XCTAssertEqual(calls, [["run", "Test Shortcut"]])
    }
}
