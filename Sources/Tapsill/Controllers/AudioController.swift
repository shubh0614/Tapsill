import CoreAudio
import AudioToolbox

/// Volume and mute for the current default devices. Every call looks the device up again, so switching outputs just works.
enum AudioController {
    enum Direction {
        case output, input
        var scope: AudioObjectPropertyScope { self == .output ? kAudioObjectPropertyScopeOutput : kAudioObjectPropertyScopeInput }
        var defaultDevice: AudioObjectPropertySelector {
            self == .output ? kAudioHardwarePropertyDefaultOutputDevice : kAudioHardwarePropertyDefaultInputDevice
        }
    }

    private static let system = AudioObjectID(kAudioObjectSystemObject)
    private static let mainVolume = kAudioHardwareServiceDeviceProperty_VirtualMainVolume
    private static var inputVolumeBeforeMute: Float = 0.75

    private static func address(_ selector: AudioObjectPropertySelector,
                                _ scope: AudioObjectPropertyScope = kAudioObjectPropertyScopeGlobal) -> AudioObjectPropertyAddress {
        AudioObjectPropertyAddress(mSelector: selector, mScope: scope, mElement: kAudioObjectPropertyElementMain)
    }

    static func device(_ direction: Direction) -> AudioObjectID? {
        guard let id: AudioObjectID = read(system, address(direction.defaultDevice), 0), id != 0 else { return nil }
        return id
    }

    private static func read<T: BitwiseCopyable>(_ object: AudioObjectID, _ address: AudioObjectPropertyAddress, _ initial: T) -> T? {
        var address = address, value = initial, size = UInt32(MemoryLayout<T>.size)
        return AudioObjectGetPropertyData(object, &address, 0, nil, &size, &value) == noErr ? value : nil
    }

    private static func write<T: BitwiseCopyable>(_ object: AudioObjectID, _ address: AudioObjectPropertyAddress, _ newValue: T) -> Bool {
        var address = address, value = newValue, settable = DarwinBoolean(false)
        guard AudioObjectIsPropertySettable(object, &address, &settable) == noErr, settable.boolValue else { return false }
        return AudioObjectSetPropertyData(object, &address, 0, nil, UInt32(MemoryLayout<T>.size), &value) == noErr
    }

    /// nil when the device has no software volume (many HDMI and DisplayPort outputs).
    static func volume(_ direction: Direction = .output) -> Float? {
        device(direction).flatMap { read($0, address(mainVolume, direction.scope), Float(0)) }
    }

    @discardableResult
    static func setVolume(_ value: Float, _ direction: Direction = .output) -> Bool {
        guard let device = device(direction) else { return false }
        if direction == .output, value > 0, isMuted(.output) == true {
            _ = write(device, address(kAudioDevicePropertyMute, direction.scope), UInt32(0))
        }
        return write(device, address(mainVolume, direction.scope), value)
    }

    static func isMuted(_ direction: Direction) -> Bool? {
        guard let device = device(direction) else { return nil }
        if let mute = read(device, address(kAudioDevicePropertyMute, direction.scope), UInt32(0)) { return mute != 0 }
        return volume(direction).map { $0 == 0 }
    }

    /// Returns the new state, or nil if the device can't be muted.
    static func toggleMute(_ direction: Direction) -> Bool? {
        guard let device = device(direction), let muted = isMuted(direction) else { return nil }
        return setMuted(!muted, direction, on: device) ? !muted : nil
    }

    static func setMuted(_ muted: Bool, _ direction: Direction, on device: AudioObjectID) -> Bool {
        if write(device, address(kAudioDevicePropertyMute, direction.scope), UInt32(muted ? 1 : 0)) { return true }
        guard direction == .input else { return false }
        // Some microphones have a level but no mute switch.
        let level = address(mainVolume, direction.scope)
        if muted, let current = read(device, level, Float(0)), current > 0 { inputVolumeBeforeMute = current }
        return write(device, level, muted ? 0 : inputVolumeBeforeMute)
    }

    // shortcut: only device switches are observed, add a per-device mute listener if other apps muting the mic matters.
    static func onDefaultDeviceChange(_ handler: @escaping () -> Void) {
        for direction in [Direction.output, .input] {
            var address = address(direction.defaultDevice)
            AudioObjectAddPropertyListenerBlock(system, &address, .main) { _, _ in handler() }
        }
    }
}
