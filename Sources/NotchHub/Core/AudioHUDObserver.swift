import AudioToolbox
import CoreAudio
import Foundation

public struct AudioHUDState: Equatable {
    public let volume: Float
    public let isMuted: Bool
    public let deviceName: String

    public var effectiveVolume: Float { isMuted ? 0 : volume }
}

public final class AudioHUDObserver: @unchecked Sendable {
    public static let shared = AudioHUDObserver()

    public var onVolumeChanged: ((AudioHUDState) -> Void)?

    private let lock = NSLock()
    private var isRunning = false
    private var deviceID = AudioObjectID(kAudioObjectUnknown)
    private var lastState: AudioHUDState?
    private var defaultDeviceListener: AudioObjectPropertyListenerBlock?
    private var volumeListener: AudioObjectPropertyListenerBlock?

    private init() {}

    deinit {
        stop()
    }

    public func start() {
        lock.lock()
        guard !isRunning else {
            lock.unlock()
            return
        }
        isRunning = true
        lock.unlock()

        installDefaultDeviceListener()
        rebindOutputDevice(emitInitialValue: false)
    }

    public func stop() {
        lock.lock()
        guard isRunning else {
            lock.unlock()
            return
        }
        isRunning = false
        lock.unlock()

        removeVolumeListeners()

        if let defaultDeviceListener {
            var address = Self.defaultOutputAddress
            AudioObjectRemovePropertyListenerBlock(
                AudioObjectID(kAudioObjectSystemObject),
                &address,
                DispatchQueue.main,
                defaultDeviceListener
            )
        }
        defaultDeviceListener = nil
    }

    private static var defaultOutputAddress: AudioObjectPropertyAddress {
        AudioObjectPropertyAddress(
            mSelector: kAudioHardwarePropertyDefaultOutputDevice,
            mScope: kAudioObjectPropertyScopeGlobal,
            mElement: kAudioObjectPropertyElementMain
        )
    }

    private static var volumeAddress: AudioObjectPropertyAddress {
        AudioObjectPropertyAddress(
            mSelector: kAudioHardwareServiceDeviceProperty_VirtualMainVolume,
            mScope: kAudioDevicePropertyScopeOutput,
            mElement: kAudioObjectPropertyElementMain
        )
    }

    private static var muteAddress: AudioObjectPropertyAddress {
        AudioObjectPropertyAddress(
            mSelector: kAudioDevicePropertyMute,
            mScope: kAudioDevicePropertyScopeOutput,
            mElement: kAudioObjectPropertyElementMain
        )
    }

    private func installDefaultDeviceListener() {
        let listener: AudioObjectPropertyListenerBlock = { [weak self] _, _ in
            self?.rebindOutputDevice(emitInitialValue: true)
        }
        defaultDeviceListener = listener

        var address = Self.defaultOutputAddress
        AudioObjectAddPropertyListenerBlock(
            AudioObjectID(kAudioObjectSystemObject),
            &address,
            DispatchQueue.main,
            listener
        )
    }

    private func rebindOutputDevice(emitInitialValue: Bool) {
        removeVolumeListeners()

        var address = Self.defaultOutputAddress
        var newDeviceID = AudioObjectID(kAudioObjectUnknown)
        var size = UInt32(MemoryLayout<AudioObjectID>.size)
        let status = AudioObjectGetPropertyData(
            AudioObjectID(kAudioObjectSystemObject),
            &address,
            0,
            nil,
            &size,
            &newDeviceID
        )
        guard status == noErr, newDeviceID != AudioObjectID(kAudioObjectUnknown) else { return }
        deviceID = newDeviceID

        let listener: AudioObjectPropertyListenerBlock = { [weak self] _, _ in
            self?.emitIfChanged()
        }
        volumeListener = listener

        var volumeAddress = Self.volumeAddress
        if AudioObjectHasProperty(deviceID, &volumeAddress) {
            AudioObjectAddPropertyListenerBlock(deviceID, &volumeAddress, DispatchQueue.main, listener)
        }

        var muteAddress = Self.muteAddress
        if AudioObjectHasProperty(deviceID, &muteAddress) {
            AudioObjectAddPropertyListenerBlock(deviceID, &muteAddress, DispatchQueue.main, listener)
        }

        lastState = readState()
        if emitInitialValue, let lastState {
            DispatchQueue.main.async { [weak self] in
                self?.onVolumeChanged?(lastState)
            }
        }
    }

    private func removeVolumeListeners() {
        guard deviceID != AudioObjectID(kAudioObjectUnknown), let volumeListener else { return }

        var volumeAddress = Self.volumeAddress
        if AudioObjectHasProperty(deviceID, &volumeAddress) {
            AudioObjectRemovePropertyListenerBlock(deviceID, &volumeAddress, DispatchQueue.main, volumeListener)
        }

        var muteAddress = Self.muteAddress
        if AudioObjectHasProperty(deviceID, &muteAddress) {
            AudioObjectRemovePropertyListenerBlock(deviceID, &muteAddress, DispatchQueue.main, volumeListener)
        }
        self.volumeListener = nil
    }

    private func emitIfChanged() {
        guard let state = readState(), state != lastState else { return }
        lastState = state
        DispatchQueue.main.async { [weak self] in
            self?.onVolumeChanged?(state)
        }
    }

    private func readState() -> AudioHUDState? {
        guard deviceID != AudioObjectID(kAudioObjectUnknown) else { return nil }

        let volume = readVolume(deviceID: deviceID)
        return AudioHUDState(
            volume: min(1, max(0, volume)),
            isMuted: readMute(deviceID: deviceID),
            deviceName: readDeviceName(deviceID: deviceID)
        )
    }

    private func readVolume(deviceID: AudioObjectID) -> Float {
        var address = Self.volumeAddress
        var value: Float32 = 1
        var size = UInt32(MemoryLayout<Float32>.size)
        if AudioObjectHasProperty(deviceID, &address),
           AudioObjectGetPropertyData(deviceID, &address, 0, nil, &size, &value) == noErr {
            return value
        }

        address.mSelector = kAudioDevicePropertyVolumeScalar
        var channelValues: [Float] = []
        for channel in [UInt32(1), UInt32(2)] {
            address.mElement = channel
            value = 1
            size = UInt32(MemoryLayout<Float32>.size)
            if AudioObjectHasProperty(deviceID, &address),
               AudioObjectGetPropertyData(deviceID, &address, 0, nil, &size, &value) == noErr {
                channelValues.append(value)
            }
        }
        return channelValues.isEmpty ? 1 : channelValues.reduce(0, +) / Float(channelValues.count)
    }

    private func readMute(deviceID: AudioObjectID) -> Bool {
        var address = Self.muteAddress
        guard AudioObjectHasProperty(deviceID, &address) else { return false }
        var value: UInt32 = 0
        var size = UInt32(MemoryLayout<UInt32>.size)
        return AudioObjectGetPropertyData(deviceID, &address, 0, nil, &size, &value) == noErr && value != 0
    }

    private func readDeviceName(deviceID: AudioObjectID) -> String {
        var address = AudioObjectPropertyAddress(
            mSelector: kAudioObjectPropertyName,
            mScope: kAudioObjectPropertyScopeGlobal,
            mElement: kAudioObjectPropertyElementMain
        )
        var name: CFString = "Bilinmeyen Aygıt" as CFString
        var size = UInt32(MemoryLayout<CFString>.size)
        let status = withUnsafeMutablePointer(to: &name) { pointer in
            AudioObjectGetPropertyData(deviceID, &address, 0, nil, &size, pointer)
        }
        return status == noErr ? name as String : "Ses Çıkışı"
    }
}
