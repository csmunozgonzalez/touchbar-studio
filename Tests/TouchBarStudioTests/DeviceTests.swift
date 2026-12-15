// SPDX-License-Identifier: GPL-3.0-or-later
import XCTest
@testable import TouchBarStudio

final class ClipboardTests: XCTestCase {
    func testConsentClearAndDisable() {
        var history = ClipboardHistory()
        var reads = 0
        func poll(_ counter: Int) {
            history.poll(change: counter, skip: false, types: { [] }) {
                reads += 1
                return "sample"
            }
        }
        poll(1)
        history.configure(true, change: 1)
        poll(1)
        XCTAssertEqual(reads, 0)
        poll(2)
        XCTAssertEqual(history.entries.count, 1)
        history.clear(change: 2)
        for _ in 0..<5 { poll(2) }
        XCTAssertTrue(history.entries.isEmpty)
        XCTAssertEqual(reads, 1)
        poll(3)
        XCTAssertEqual(history.entries.count, 1)
        history.configure(false, change: 3)
        poll(4)
        XCTAssertTrue(history.entries.isEmpty)
        XCTAssertEqual(reads, 2)
    }

    func testMarkedAndTemporaryCopiesAreSkippedBeforeReading() {
        var history = ClipboardHistory()
        history.configure(true, change: 0)
        for (index, type) in ClipboardHistory.excludedTypes.enumerated() {
            history.poll(change: index + 1, skip: false, types: { [type] }) { XCTFail(); return nil }
        }
        history.poll(change: 20, skip: true, types: { [] }) { XCTFail(); return nil }
        history.poll(change: 20, skip: false, types: { [] }) { XCTFail(); return nil }
        XCTAssertTrue(history.entries.isEmpty)
    }

    func testEntryIdentityAndCapacity() throws {
        var history = ClipboardHistory()
        history.configure(true, change: 0)
        func add(_ change: Int, _ text: String) {
            history.poll(change: change, skip: false, types: { [] }) { text }
        }
        add(1, "first")
        let id = try XCTUnwrap(history.entries.first?.id)
        add(2, "second")
        XCTAssertEqual(history.entries.first(where: { $0.id == id })?.text, "first")
        add(3, "first")
        XCTAssertEqual(history.entries.first?.id, id)
        add(4, String(repeating: "a", count: 4001))
        XCTAssertEqual(history.entries.count, 2)
        for i in 5...25 { add(i, String(i)) }
        XCTAssertEqual(history.entries.count, 16)
        XCTAssertFalse(history.entries.contains { $0.id == id })
        XCTAssertTrue(ClipboardHistory().entries.isEmpty)
    }
}

private final class FakeInput: InputDevice {
    var id: UInt32 = 1
    var control: InputReading.Control = .mute(false)
    var writes = 0
    var failRead = false
    var failWrite = false
    var switchDevice = false
    var ignoreWrite = false

    func read() throws -> InputReading {
        if failRead { throw CoreAudioInput.Failure.unavailable }
        return InputReading(device: id, uid: String(id), name: "Demo", control: control)
    }

    func write(_ value: InputReading.Control, to device: UInt32) throws {
        XCTAssertEqual(device, id)
        writes += 1
        if failWrite { throw CoreAudioInput.Failure.unavailable }
        if switchDevice { id += 1 }
        if !ignoreWrite { control = value }
    }
}

final class MicrophoneTests: XCTestCase {
    @MainActor func testConfirmationAndDoubleTap() async {
        let input = FakeInput()
        let mic = MicrophoneController(input: input)
        var confirmations: [InputReading] = []
        let started = expectation(description: "Awaiting input verification")
        let task = Task { @MainActor in
            await mic.toggle(chooseGain: { _ in nil }, pending: { started.fulfill() }, confirm: { confirmations.append($0) }, failure: { XCTFail() })
        }
        await fulfillment(of: [started], timeout: 2)
        XCTAssertEqual(mic.state, .pending)
        mic.refresh()
        XCTAssertTrue(confirmations.isEmpty)
        await mic.toggle(chooseGain: { _ in nil }, pending: { XCTFail() }, confirm: { _ in XCTFail() }, failure: { XCTFail() })
        await task.value
        XCTAssertEqual(input.writes, 1)
        XCTAssertEqual(confirmations.map(\.control), [.mute(true)])
    }

    @MainActor func testReadWriteDeviceAndTimeoutFailures() async {
        for mode in 0...3 {
            let input = FakeInput()
            input.failRead = mode == 0
            input.failWrite = mode == 1
            input.switchDevice = mode == 2
            input.ignoreWrite = mode == 3
            let mic = MicrophoneController(input: input)
            var failures = 0
            await mic.toggle(chooseGain: { _ in nil }, pending: {}, confirm: { _ in XCTFail() }, failure: { failures += 1 })
            XCTAssertEqual(failures, 1)
            if input.failRead { XCTAssertEqual(mic.state, .unknown) }
            if input.ignoreWrite {
                input.control = .mute(true)
                mic.refresh()
                XCTAssertEqual(failures, 1)
            }
        }
    }

    @MainActor func testGainIsRestoredOnlyForTheSameDevice() async {
        let input = FakeInput()
        input.control = .gain(0.38)
        let mic = MicrophoneController(input: input)
        var confirmed: [InputReading.Control] = []
        for _ in 0..<2 {
            await mic.toggle(chooseGain: { _ in XCTFail(); return nil }, pending: {},
                             confirm: { confirmed.append($0.control) }, failure: { XCTFail() })
        }
        XCTAssertEqual(confirmed, [.gain(0), .gain(0.38)])
        input.id = 2
        input.control = .gain(0)
        await mic.toggle(chooseGain: { _ in 0.55 }, pending: {},
                         confirm: { XCTAssertEqual($0.control, .gain(0.55)) }, failure: { XCTFail() })
    }
}
