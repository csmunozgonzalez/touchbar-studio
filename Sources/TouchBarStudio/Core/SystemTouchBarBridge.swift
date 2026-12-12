// SPDX-License-Identifier: GPL-3.0-or-later
// Copyright (c) 2026 Cristian Stiven Muñoz González

import AppKit
import ObjectiveC
import CoreAudio
import AudioToolbox

// MARK: - Private macOS Bridges (DFRFoundation + AppKit + DisplayServices)

enum SystemTouchBarBridge {
    private typealias ShowCloseBoxFn = @convention(c) (Bool) -> Void
    private typealias ControlStripPresenceFn = @convention(c) (CFString, Bool) -> Void
    private typealias PresentPlacementMsgSend = @convention(c) (AnyClass, Selector, NSTouchBar, Int64, NSString) -> Void
    private typealias DismissMsgSend = @convention(c) (AnyClass, Selector, NSTouchBar) -> Void
    private typealias AddTrayMsgSend = @convention(c) (AnyClass, Selector, NSTouchBarItem) -> Void
    private typealias DSGetBrtFn = @convention(c) (UInt32, UnsafeMutablePointer<Float>) -> Int32
    private typealias DSSetBrtFn = @convention(c) (UInt32, Float) -> Int32

    private static let dfrHandle = dlopen("/System/Library/PrivateFrameworks/DFRFoundation.framework/DFRFoundation", RTLD_LAZY)
    private static let dsHandle = dlopen("/System/Library/PrivateFrameworks/DisplayServices.framework/DisplayServices", RTLD_LAZY)
    private static let loginHandle = dlopen("/System/Library/PrivateFrameworks/login.framework/login", RTLD_LAZY)
    private static let cbHandle = dlopen("/System/Library/PrivateFrameworks/CoreBrightness.framework/CoreBrightness", RTLD_LAZY)
    private static let kbClient: AnyObject? = {
        _ = cbHandle
        return (NSClassFromString("KeyboardBrightnessClient") as? NSObject.Type)?.init()
    }()
    private typealias GetKbBrtFn = @convention(c) (AnyObject, Selector, UInt64) -> Float
    private typealias SetKbBrtFn = @convention(c) (AnyObject, Selector, Float, UInt64) -> Bool

    private typealias LockScreenFn = @convention(c) () -> Void

    static func lockScreenNow() {
        guard let h = loginHandle, let sym = dlsym(h, "SACLockScreenImmediate") else { return }
        unsafeBitCast(sym, to: LockScreenFn.self)()
    }

    static func getCoreAudioOutputVolume() -> Float {
        var devID = AudioDeviceID(0)
        var size = UInt32(MemoryLayout<AudioDeviceID>.size)
        var addr = AudioObjectPropertyAddress(
            mSelector: kAudioHardwarePropertyDefaultOutputDevice,
            mScope: kAudioObjectPropertyScopeGlobal,
            mElement: kAudioObjectPropertyElementMain
        )
        guard AudioObjectGetPropertyData(AudioObjectID(kAudioObjectSystemObject), &addr, 0, nil, &size, &devID) == noErr else { return 0.5 }
        var vol: Float32 = 0.5
        var volSize = UInt32(MemoryLayout<Float32>.size)
        var volAddr = AudioObjectPropertyAddress(
            mSelector: kAudioHardwareServiceDeviceProperty_VirtualMainVolume,
            mScope: kAudioDevicePropertyScopeOutput,
            mElement: kAudioObjectPropertyElementMain
        )
        _ = AudioObjectGetPropertyData(devID, &volAddr, 0, nil, &volSize, &vol)
        return vol
    }

    static func setCoreAudioOutputVolume(_ value: Float) {
        var devID = AudioDeviceID(0)
        var size = UInt32(MemoryLayout<AudioDeviceID>.size)
        var addr = AudioObjectPropertyAddress(
            mSelector: kAudioHardwarePropertyDefaultOutputDevice,
            mScope: kAudioObjectPropertyScopeGlobal,
            mElement: kAudioObjectPropertyElementMain
        )
        guard AudioObjectGetPropertyData(AudioObjectID(kAudioObjectSystemObject), &addr, 0, nil, &size, &devID) == noErr else { return }
        var vol: Float32 = max(0.0, min(1.0, value))
        var mute: UInt32 = (vol <= 0.005) ? 1 : 0
        var volAddr = AudioObjectPropertyAddress(
            mSelector: kAudioHardwareServiceDeviceProperty_VirtualMainVolume,
            mScope: kAudioDevicePropertyScopeOutput,
            mElement: kAudioObjectPropertyElementMain
        )
        _ = AudioObjectSetPropertyData(devID, &volAddr, 0, nil, UInt32(MemoryLayout<Float32>.size), &vol)
        var muteAddr = AudioObjectPropertyAddress(
            mSelector: kAudioDevicePropertyMute,
            mScope: kAudioDevicePropertyScopeOutput,
            mElement: kAudioObjectPropertyElementMain
        )
        _ = AudioObjectSetPropertyData(devID, &muteAddr, 0, nil, UInt32(MemoryLayout<UInt32>.size), &mute)
    }

    static func getMainDisplayBrightness() -> Float {
        guard let h = dsHandle, let gSym = dlsym(h, "DisplayServicesGetBrightness") else { return 0.5 }
        let getFn = unsafeBitCast(gSym, to: DSGetBrtFn.self)
        var cur: Float = 0.5
        _ = getFn(CGMainDisplayID(), &cur)
        return cur
    }

    static func setMainDisplayBrightness(_ value: Float) {
        guard let h = dsHandle, let sSym = dlsym(h, "DisplayServicesSetBrightness") else { return }
        let setFn = unsafeBitCast(sSym, to: DSSetBrtFn.self)
        _ = setFn(CGMainDisplayID(), max(0.02, min(1.0, value)))
    }

    static func getKeyboardBrightness() -> Float {
        guard let client = kbClient, let cls = object_getClass(client) else { return 0.5 }
        let sel = Selector(("brightnessForKeyboard:"))
        guard let imp = class_getMethodImplementation(cls, sel) else { return 0.5 }
        let v = unsafeBitCast(imp, to: GetKbBrtFn.self)(client, sel, 1)
        return max(0.0, min(1.0, v))
    }

    static func setKeyboardBrightness(_ value: Float) {
        guard let client = kbClient, let cls = object_getClass(client) else { return }
        let sel = Selector(("setBrightness:forKeyboard:"))
        guard let imp = class_getMethodImplementation(cls, sel) else { return }
        _ = unsafeBitCast(imp, to: SetKbBrtFn.self)(client, sel, max(0.0, min(1.0, value)), 1)
    }

    static func setShowsCloseBoxWhenFrontMost(_ show: Bool) {
        guard let h = dfrHandle, let sym = dlsym(h, "DFRSystemModalShowsCloseBoxWhenFrontMost") else { return }
        unsafeBitCast(sym, to: ShowCloseBoxFn.self)(show)
    }

    static func setControlStripPresence(identifier: String, present: Bool) {
        guard let h = dfrHandle, let sym = dlsym(h, "DFRElementSetControlStripPresenceForIdentifier") else { return }
        unsafeBitCast(sym, to: ControlStripPresenceFn.self)(identifier as CFString, present)
    }

    static func addSystemTrayItem(_ item: NSTouchBarItem) {
        let sel = Selector(("addSystemTrayItem:"))
        guard class_getClassMethod(NSTouchBarItem.self, sel) != nil,
              let imp = class_getMethodImplementation(object_getClass(NSTouchBarItem.self), sel) else { return }
        unsafeBitCast(imp, to: AddTrayMsgSend.self)(NSTouchBarItem.self, sel, item)
    }

    static func removeSystemTrayItem(_ item: NSTouchBarItem) {
        let sel = Selector(("removeSystemTrayItem:"))
        guard class_getClassMethod(NSTouchBarItem.self, sel) != nil,
              let imp = class_getMethodImplementation(object_getClass(NSTouchBarItem.self), sel) else { return }
        unsafeBitCast(imp, to: AddTrayMsgSend.self)(NSTouchBarItem.self, sel, item)
    }

    static func present(_ touchBar: NSTouchBar, placement: Int64, identifier: String) {
        let sel = Selector(("presentSystemModalTouchBar:placement:systemTrayItemIdentifier:"))
        guard class_getClassMethod(NSTouchBar.self, sel) != nil,
              let imp = class_getMethodImplementation(object_getClass(NSTouchBar.self), sel) else { return }
        unsafeBitCast(imp, to: PresentPlacementMsgSend.self)(NSTouchBar.self, sel, touchBar, placement, identifier as NSString)
    }

    static func dismiss(_ touchBar: NSTouchBar) {
        let minSel = Selector(("minimizeSystemModalTouchBar:"))
        if class_getClassMethod(NSTouchBar.self, minSel) != nil,
           let minImp = class_getMethodImplementation(object_getClass(NSTouchBar.self), minSel) {
            unsafeBitCast(minImp, to: DismissMsgSend.self)(NSTouchBar.self, minSel, touchBar)
        }
        let sel = Selector(("dismissSystemModalTouchBar:"))
        guard class_getClassMethod(NSTouchBar.self, sel) != nil,
              let imp = class_getMethodImplementation(object_getClass(NSTouchBar.self), sel) else { return }
        unsafeBitCast(imp, to: DismissMsgSend.self)(NSTouchBar.self, sel, touchBar)
    }
}

