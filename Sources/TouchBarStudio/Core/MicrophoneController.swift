// SPDX-License-Identifier: GPL-3.0-or-later
import Foundation
import CoreAudio
import AudioToolbox

struct InputReading: Equatable {
    enum Control: Equatable { case mute(Bool), gain(Float32) }
    let device: AudioDeviceID
    let uid: String
    let name: String
    let control: Control

    var status: String {
        let label: String
        switch control {
        case .mute(true): label = L10n.t("Muted", "Silenciado")
        case .mute(false): label = L10n.t("Mute off", "Silencio desactivado")
        case .gain(let gain):
            let percent = gain == 0 ? "0" : String(max(1, Int((gain * 100).rounded())))
            label = L10n.t("Input gain", "Ganancia de entrada") + " " + percent + "%"
        }
        return name + " · " + label
    }
}

protocol InputDevice {
    func read() throws -> InputReading
    func write(_ value: InputReading.Control, to device: AudioDeviceID) throws
}

struct CoreAudioInput: InputDevice {
    enum Failure: Error { case unavailable }
    private func address(_ selector: AudioObjectPropertySelector, input: Bool = false) -> AudioObjectPropertyAddress {
        AudioObjectPropertyAddress(mSelector: selector,
            mScope: input ? kAudioDevicePropertyScopeInput : kAudioObjectPropertyScopeGlobal,
            mElement: kAudioObjectPropertyElementMain)
    }

    private func number<T: Numeric>(_ device: AudioObjectID, _ property: AudioObjectPropertyAddress) throws -> T {
        var property = property
        var value: T = 0
        var size = UInt32(MemoryLayout<T>.size)
        let result = withUnsafeMutableBytes(of: &value) { buffer in
            AudioObjectGetPropertyData(device, &property, 0, nil, &size, buffer.baseAddress!)
        }
        guard result == noErr, size == MemoryLayout<T>.size else { throw Failure.unavailable }
        return value
    }

    private func string(_ device: AudioDeviceID, _ selector: AudioObjectPropertySelector) throws -> String {
        var property = address(selector)
        var result: Unmanaged<CFString>?
        var size = UInt32(MemoryLayout.size(ofValue: result))
        guard AudioObjectGetPropertyData(device, &property, 0, nil, &size, &result) == noErr,
              let result else { throw Failure.unavailable }
        return result.takeRetainedValue() as String
    }

    private func currentID() throws -> AudioDeviceID {
        let id: AudioDeviceID = try number(AudioObjectID(kAudioObjectSystemObject), address(kAudioHardwarePropertyDefaultInputDevice))
        guard id != kAudioObjectUnknown else { throw Failure.unavailable }
        return id
    }

    func read() throws -> InputReading {
        let device = try currentID()
        let uid = try string(device, kAudioDevicePropertyDeviceUID)
        let name = try string(device, kAudioObjectPropertyName)
        var mute = address(kAudioDevicePropertyMute, input: true)
        let control: InputReading.Control
        if AudioObjectHasProperty(device, &mute) {
            let muted: UInt32 = try number(device, mute)
            control = .mute(muted != 0)
        } else {
            let gain: Float32 = try number(device, address(kAudioHardwareServiceDeviceProperty_VirtualMainVolume, input: true))
            guard (0...1).contains(gain) else { throw Failure.unavailable }
            control = .gain(gain)
        }
        guard try currentID() == device else { throw Failure.unavailable }
        return InputReading(device: device, uid: uid, name: name, control: control)
    }

    func write(_ value: InputReading.Control, to device: AudioDeviceID) throws {
        var property: AudioObjectPropertyAddress
        var bits: UInt32
        switch value {
        case .mute(let muted):
            property = address(kAudioDevicePropertyMute, input: true)
            bits = muted ? 1 : 0
        case .gain(let gain):
            property = address(kAudioHardwareServiceDeviceProperty_VirtualMainVolume, input: true)
            bits = gain.bitPattern
        }
        var writable = DarwinBoolean(false)
        guard try currentID() == device,
              AudioObjectIsPropertySettable(device, &property, &writable) == noErr, writable.boolValue,
              AudioObjectSetPropertyData(device, &property, 0, nil, UInt32(MemoryLayout.size(ofValue: bits)), &bits) == noErr
        else { throw Failure.unavailable }
    }
}

@MainActor
final class MicrophoneController {
    enum State: Equatable { case unknown, pending, verified(InputReading) }
    private let input: InputDevice
    private var previousGain: [String: Float32] = [:]
    private(set) var state: State = .unknown

    init(input: InputDevice = CoreAudioInput()) { self.input = input }

    func refresh() {
        guard state != .pending else { return }
        state = (try? input.read()).map(State.verified) ?? .unknown
    }

    func toggle(chooseGain: (String) -> Float32?, pending: () -> Void,
                confirm: (InputReading) -> Void, failure: () -> Void) async {
        guard state != .pending else { return }
        state = .pending
        pending()
        do {
            let first = try input.read()
            let target: InputReading.Control
            switch first.control {
            case .mute(let muted): target = .mute(!muted)
            case .gain(let level) where level > 0:
                previousGain[first.uid] = level
                target = .gain(0)
            case .gain:
                guard let level = previousGain[first.uid] ?? chooseGain(first.name),
                      level > 0, level <= 1, try input.read() == first else { throw CoreAudioInput.Failure.unavailable }
                target = .gain(level)
            }
            let deadline = ContinuousClock.now + .milliseconds(800)
            try input.write(target, to: first.device)
            repeat {
                try await Task.sleep(nanoseconds: 50_000_000)
                let checked = try input.read()
                guard checked.device == first.device, checked.uid == first.uid,
                      ContinuousClock.now < deadline else { break }
                let matches: Bool
                if case .gain(let desired) = target, case .gain(let actual) = checked.control, desired > 0 {
                    matches = actual > 0 && abs(actual - desired) <= 0.01
                } else { matches = checked.control == target }
                if matches {
                    state = .verified(checked)
                    confirm(checked)
                    return
                }
            } while ContinuousClock.now < deadline
        } catch {
            // Failed reads and writes must never generate a success banner.
        }
        state = .unknown
        refresh()
        failure()
    }
}
