import AudioToolbox
import CoreAudio
import Foundation

public final class AudioHUDObserver: @unchecked Sendable {
    public static let shared = AudioHUDObserver()

    public var onVolumeChanged: ((Float) -> Void)?
    private var lastVolume: Float = -1.0
    private var listenerBlock: AudioObjectPropertyListenerBlock?

    private init() {
        setupVolumeListener()
    }

    private func setupVolumeListener() {
        var defaultAddr = AudioObjectPropertyAddress(
            mSelector: kAudioHardwarePropertyDefaultOutputDevice,
            mScope: kAudioObjectPropertyScopeGlobal,
            mElement: kAudioObjectPropertyElementMain
        )

        var defaultDevice: AudioObjectID = 0
        var size = UInt32(MemoryLayout<AudioObjectID>.size)
        let status = AudioObjectGetPropertyData(
            AudioObjectID(kAudioObjectSystemObject),
            &defaultAddr,
            0,
            nil,
            &size,
            &defaultDevice
        )
        guard status == noErr, defaultDevice != 0 else { return }

        // Read current volume
        self.lastVolume = getDeviceVolume(deviceID: defaultDevice)

        // Listen for volume property changes on default output device
        var volAddr = AudioObjectPropertyAddress(
            mSelector: kAudioHardwareServiceDeviceProperty_VirtualMainVolume,
            mScope: kAudioDevicePropertyScopeOutput,
            mElement: kAudioObjectPropertyElementMain
        )

        let block: AudioObjectPropertyListenerBlock = { [weak self] _, _ in
            guard let self = self else { return }
            let newVol = self.getDeviceVolume(deviceID: defaultDevice)
            if abs(newVol - self.lastVolume) > 0.005 {
                self.lastVolume = newVol
                DispatchQueue.main.async {
                    self.onVolumeChanged?(newVol)
                }
            }
        }
        self.listenerBlock = block

        AudioObjectAddPropertyListenerBlock(
            defaultDevice,
            &volAddr,
            DispatchQueue.global(qos: .userInitiated),
            block
        )
    }

    private func getDeviceVolume(deviceID: AudioObjectID) -> Float {
        var address = AudioObjectPropertyAddress(
            mSelector: kAudioHardwareServiceDeviceProperty_VirtualMainVolume,
            mScope: kAudioDevicePropertyScopeOutput,
            mElement: kAudioObjectPropertyElementMain
        )
        var volume: Float32 = 1.0
        var size = UInt32(MemoryLayout<Float32>.size)
        var status = AudioObjectGetPropertyData(deviceID, &address, 0, nil, &size, &volume)
        if status == noErr {
            return volume
        }

        // Fallback selector
        address.mSelector = kAudioDevicePropertyVolumeScalar
        status = AudioObjectGetPropertyData(deviceID, &address, 0, nil, &size, &volume)
        if status == noErr {
            return volume
        }

        return 1.0
    }
}
