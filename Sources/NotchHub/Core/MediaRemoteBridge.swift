import Foundation
import AppKit

public final class MediaRemoteBridge {
    public static let shared = MediaRemoteBridge()

    private let bundle: CFBundle?

    // Function signatures for MediaRemote private framework
    private typealias MRGetInfoFunc = @convention(c) (DispatchQueue, @escaping ([String: Any]) -> Void) -> Void
    private typealias MRGetPIDFunc = @convention(c) (DispatchQueue, @escaping (pid_t) -> Void) -> Void
    private typealias MRSendCommandFunc = @convention(c) (Int32, AnyObject?) -> Bool
    private typealias MRSetElapsedFunc = @convention(c) (Double) -> Void

    private var getInfo: MRGetInfoFunc?
    private var getPID: MRGetPIDFunc?
    private var sendCmd: MRSendCommandFunc?
    private var setElapsed: MRSetElapsedFunc?

    // MediaRemote command constants
    public enum Command: Int32 {
        case play = 0
        case pause = 1
        case togglePlayPause = 2
        case stop = 3
        case nextTrack = 4
        case previousTrack = 5
    }

    private init() {
        guard let b = CFBundleCreate(kCFAllocatorDefault, NSURL(fileURLWithPath: "/System/Library/PrivateFrameworks/MediaRemote.framework")) else {
            self.bundle = nil
            return
        }
        self.bundle = b

        if let ptr = CFBundleGetFunctionPointerForName(b, "MRMediaRemoteGetNowPlayingInfo" as CFString) {
            self.getInfo = unsafeBitCast(ptr, to: MRGetInfoFunc.self)
        }
        if let ptr = CFBundleGetFunctionPointerForName(b, "MRMediaRemoteGetNowPlayingApplicationPID" as CFString) {
            self.getPID = unsafeBitCast(ptr, to: MRGetPIDFunc.self)
        }
        if let ptr = CFBundleGetFunctionPointerForName(b, "MRMediaRemoteSendCommand" as CFString) {
            self.sendCmd = unsafeBitCast(ptr, to: MRSendCommandFunc.self)
        }
        if let ptr = CFBundleGetFunctionPointerForName(b, "MRMediaRemoteSetElapsedTime" as CFString) {
            self.setElapsed = unsafeBitCast(ptr, to: MRSetElapsedFunc.self)
        }
    }

    public var isAvailable: Bool {
        return getInfo != nil && getPID != nil
    }

    public func getActivePID() -> pid_t {
        guard let getPID = self.getPID else { return 0 }
        let sema = DispatchSemaphore(value: 0)
        var result: pid_t = 0
        getPID(DispatchQueue.global()) { pid in
            result = pid
            sema.signal()
        }
        _ = sema.wait(timeout: .now() + 0.05)
        return result
    }

    /// Synchronously fetches current media track from MediaRemote on a background thread.
    public func fetchNowPlayingSync() -> MediaTrack? {
        guard let getPID = self.getPID, let getInfo = self.getInfo else { return nil }

        let semaphore = DispatchSemaphore(value: 0)
        var resultTrack: MediaTrack? = nil

        getPID(DispatchQueue.global(qos: .userInitiated)) { pid in
            guard pid > 0 else {
                semaphore.signal()
                return
            }

            let app = NSRunningApplication(processIdentifier: pid)
            let bundleId = app?.bundleIdentifier ?? ""
            let localizedName = app?.localizedName ?? "Browser"

            getInfo(DispatchQueue.global(qos: .userInitiated)) { info in
                defer { semaphore.signal() }

                guard let rawTitle = info["kMRMediaRemoteNowPlayingInfoTitle"] as? String,
                      !rawTitle.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty else {
                    return
                }

                let artist = info["kMRMediaRemoteNowPlayingInfoArtist"] as? String ?? ""
                let album = info["kMRMediaRemoteNowPlayingInfoAlbum"] as? String ?? ""
                let duration = (info["kMRMediaRemoteNowPlayingInfoDuration"] as? Double)
                    ?? ((info["kMRMediaRemoteNowPlayingInfoDuration"] as? NSNumber)?.doubleValue)
                    ?? 0.0
                let elapsed = (info["kMRMediaRemoteNowPlayingInfoElapsedTime"] as? Double)
                    ?? ((info["kMRMediaRemoteNowPlayingInfoElapsedTime"] as? NSNumber)?.doubleValue)
                    ?? 0.0
                let rate = (info["kMRMediaRemoteNowPlayingInfoPlaybackRate"] as? Double)
                    ?? ((info["kMRMediaRemoteNowPlayingInfoPlaybackRate"] as? NSNumber)?.doubleValue)
                    ?? 0.0
                let artworkData = info["kMRMediaRemoteNowPlayingInfoArtworkData"] as? Data
                let timestamp = info["kMRMediaRemoteNowPlayingInfoTimestamp"] as? Date

                var liveElapsed = elapsed
                if let ts = timestamp, rate > 0 {
                    let diff = Date().timeIntervalSince(ts)
                    liveElapsed = elapsed + (diff * rate)
                }
                if duration > 0 {
                    liveElapsed = max(0.0, min(duration, liveElapsed))
                }

                let isPlaying = rate > 0.0

                var appName = localizedName
                if bundleId == "com.google.Chrome" {
                    appName = "YouTube"
                }

                resultTrack = MediaTrack(
                    title: rawTitle,
                    artist: artist.isEmpty ? appName : artist,
                    album: album,
                    isPlaying: isPlaying,
                    playerPosition: liveElapsed,
                    trackDuration: duration,
                    appName: appName,
                    artworkURL: nil,
                    artworkData: artworkData,
                    bundleIdentifier: bundleId,
                    isMediaRemoteSource: true
                )
            }
        }

        _ = semaphore.wait(timeout: .now() + 0.3) // 300ms timeout
        return resultTrack
    }

    // MARK: - Playback Control Commands
    @discardableResult
    public func sendCommand(_ command: Command) -> Bool {
        guard let sendCmd = self.sendCmd else { return false }
        return sendCmd(command.rawValue, nil)
    }

    public func togglePlayPause() {
        sendCommand(.togglePlayPause)
    }

    public func nextTrack() {
        sendCommand(.nextTrack)
    }

    public func previousTrack() {
        sendCommand(.previousTrack)
    }

    public func seek(to seconds: Double) {
        guard let setElapsed = self.setElapsed else { return }
        setElapsed(seconds)
    }

    // Helper: checks if any open tab in Chrome has youtube.com in URL
    private static func isChromeYouTubeTabPresent() -> Bool {
        let script = """
        tell application "Google Chrome"
            repeat with w in windows
                repeat with t in tabs of w
                    if URL of t contains "youtube.com" then return true
                end repeat
            end repeat
            return false
        end tell
        """
        guard let appleScript = NSAppleScript(source: script) else { return false }
        var error: NSDictionary?
        let output = appleScript.executeAndReturnError(&error)
        return output.booleanValue
    }
}
