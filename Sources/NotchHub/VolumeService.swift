import AudioToolbox
import CoreAudio
import Foundation

/// Volume of the current default output device.
final class VolumeService: ObservableObject {
    @Published private(set) var volume: Float = 0
    @Published private(set) var muted = false
    /// False for outputs such as HDMI that have no software volume.
    @Published private(set) var available = false

    private static func address(_ selector: AudioObjectPropertySelector,
                                _ scope: AudioObjectPropertyScope = kAudioDevicePropertyScopeOutput) -> AudioObjectPropertyAddress {
        AudioObjectPropertyAddress(mSelector: selector, mScope: scope, mElement: kAudioObjectPropertyElementMain)
    }

    private func device() -> AudioObjectID {
        var id = AudioObjectID(kAudioObjectUnknown)
        var size = UInt32(MemoryLayout<AudioObjectID>.size)
        var a = Self.address(kAudioHardwarePropertyDefaultOutputDevice, kAudioObjectPropertyScopeGlobal)
        AudioObjectGetPropertyData(AudioObjectID(kAudioObjectSystemObject), &a, 0, nil, &size, &id)
        return id
    }

    func refresh() {
        let id = device()
        var level: Float32 = 0
        var size = UInt32(MemoryLayout<Float32>.size)
        var a = Self.address(kAudioHardwareServiceDeviceProperty_VirtualMainVolume)
        var settable = DarwinBoolean(false)
        let ok = AudioObjectGetPropertyData(id, &a, 0, nil, &size, &level) == noErr
            && AudioObjectIsPropertySettable(id, &a, &settable) == noErr && settable.boolValue
        var mute: UInt32 = 0
        size = UInt32(MemoryLayout<UInt32>.size)
        var m = Self.address(kAudioDevicePropertyMute)
        if AudioObjectGetPropertyData(id, &m, 0, nil, &size, &mute) != noErr { mute = 0 }
        if available != ok { available = ok }
        if ok, abs(volume - level) > 0.001 { volume = level }
        if muted != (mute != 0) { muted = mute != 0 }
    }

    func set(_ value: Float) {
        var level = min(max(value, 0), 1)
        var a = Self.address(kAudioHardwareServiceDeviceProperty_VirtualMainVolume)
        AudioObjectSetPropertyData(device(), &a, 0, nil, UInt32(MemoryLayout<Float32>.size), &level)
        if muted && level > 0 { setMuted(false) }
        refresh()
    }

    func setMuted(_ on: Bool) {
        var value: UInt32 = on ? 1 : 0
        var a = Self.address(kAudioDevicePropertyMute)
        AudioObjectSetPropertyData(device(), &a, 0, nil, UInt32(MemoryLayout<UInt32>.size), &value)
        refresh()
    }
}
