import AppKit
import Combine

public final class MediaManager: ObservableObject {
    public static let shared = MediaManager()

    @Published public private(set) var currentTrack: MediaTrack?
    @Published public private(set) var isAnyMediaPlaying: Bool = false

    private var timer: Timer?
    private var progressTimer: Timer?

    private init() {
        startPolling()
        startSmoothProgressTimer()
    }

    public func startPolling() {
        DispatchQueue.main.async { [weak self] in
            guard let self = self else { return }
            self.pollNowPlaying()
            let t = Timer(timeInterval: 1.0, repeats: true) { [weak self] _ in
                self?.pollNowPlaying()
            }
            RunLoop.main.add(t, forMode: .common)
            self.timer = t
        }
    }

    private func startSmoothProgressTimer() {
        DispatchQueue.main.async { [weak self] in
            guard let self = self else { return }
            let t = Timer(timeInterval: 0.5, repeats: true) { [weak self] _ in
                guard let self = self, let track = self.currentTrack, track.isPlaying else { return }
                if track.playerPosition < track.trackDuration {
                    var updated = track
                    updated.playerPosition += 0.5
                    self.currentTrack = updated
                }
            }
            RunLoop.main.add(t, forMode: .common)
            self.progressTimer = t
        }
    }

    public func pollNowPlaying() {
        DispatchQueue.global(qos: .userInitiated).async { [weak self] in
            guard let self = self else { return }

            let remoteTrack = MediaRemoteBridge.shared.fetchNowPlayingSync()
            let spotifyTrack = self.fetchSpotifyTrack()
            let musicTrack = self.fetchAppleMusicTrack()

            // 1. Priority: ANY actively playing track (isPlaying == true)
            if let s = spotifyTrack, s.isPlaying {
                self.updateTrack(s, isPlaying: true)
                return
            }
            if let m = musicTrack, m.isPlaying {
                self.updateTrack(m, isPlaying: true)
                return
            }
            if let r = remoteTrack, r.isPlaying {
                self.updateTrack(r, isPlaying: true)
                return
            }

            // 2. If nothing is actively playing:
            // Prefer Spotify or Apple Music (the user's music library)
            if let s = spotifyTrack, !s.title.isEmpty {
                self.updateTrack(s, isPlaying: false)
                return
            }
            if let m = musicTrack, !m.title.isEmpty {
                self.updateTrack(m, isPlaying: false)
                return
            }
            if let r = remoteTrack, !r.title.isEmpty {
                self.updateTrack(r, isPlaying: false)
                return
            }

            // 3. Fallback to Chrome YouTube tab check if available
            let chromeTrack = self.fetchChromeYouTubeTrack()
            if let c = chromeTrack, !c.title.isEmpty {
                self.updateTrack(c, isPlaying: false)
                return
            }

            self.updateTrack(nil, isPlaying: false)
        }
    }

    private func updateTrack(_ track: MediaTrack?, isPlaying: Bool) {
        DispatchQueue.main.async {
            NSLog("[NotchHub] updateTrack: title=\(track?.title ?? "nil"), isPlaying=\(isPlaying), app=\(track?.appName ?? "nil")")
            self.currentTrack = track
            self.isAnyMediaPlaying = isPlaying
        }
    }

    // MARK: - Chrome YouTube Detection
    private func fetchChromeYouTubeTrack() -> MediaTrack? {
        // 1. If MediaRemote already detected Chrome / YouTube, use it directly (0.2ms, native framework!)
        if let remote = MediaRemoteBridge.shared.fetchNowPlayingSync(),
           remote.bundleIdentifier == "com.google.Chrome" || remote.appName == "YouTube" {
            return remote
        }

        // 2. If Chrome is running, check its active tab
        guard NSRunningApplication.runningApplications(withBundleIdentifier: "com.google.Chrome").first != nil else {
            return nil
        }

        let script = """
        tell application "Google Chrome"
            if (count of windows) > 0 then
                set t to active tab of front window
                set tabUrl to URL of t
                if tabUrl contains "youtube.com/watch" or tabUrl contains "music.youtube.com" then
                    return (title of t) & ":::" & tabUrl
                end if
            end if
            return ""
        end tell
        """
        guard let output = runAppleScript(script), !output.isEmpty else { return nil }
        let parts = output.components(separatedBy: ":::")
        guard parts.count >= 2 else { return nil }

        var rawTitle = parts[0].trimmingCharacters(in: .whitespacesAndNewlines)
        let rawUrl = parts[1].trimmingCharacters(in: .whitespacesAndNewlines)

        if rawTitle.hasSuffix(" - YouTube") {
            rawTitle = String(rawTitle.dropLast(10))
        }

        var thumbnailURL: String? = nil
        if let queryItems = URLComponents(string: rawUrl)?.queryItems,
           let v = queryItems.first(where: { $0.name == "v" })?.value {
            thumbnailURL = "https://img.youtube.com/vi/\(v)/hqdefault.jpg"
        }

        return MediaTrack(
            title: rawTitle,
            artist: "YouTube",
            album: "YouTube",
            isPlaying: false,
            playerPosition: 0,
            trackDuration: 0,
            appName: "YouTube",
            artworkURL: thumbnailURL,
            artworkData: nil,
            bundleIdentifier: "com.google.Chrome",
            isMediaRemoteSource: true
        )
    }

    // MARK: - Spotify AppleScript
    private func fetchSpotifyTrack() -> MediaTrack? {
        let scriptSource = """
        if application "Spotify" is running then
            tell application "Spotify"
                set isPlaying to (player state is playing)
                set trackName to name of current track
                set trackArtist to artist of current track
                set trackAlbum to album of current track
                set trackDur to duration of current track
                set trackPos to player position
                set artUrl to artwork url of current track
                return (isPlaying as text) & ":::" & trackName & ":::" & trackArtist & ":::" & trackAlbum & ":::" & (trackDur as text) & ":::" & (trackPos as text) & ":::" & artUrl
            end tell
        else
            return ""
        end if
        """
        guard let output = runAppleScript(scriptSource), !output.isEmpty else { return nil }
        let parts = output.components(separatedBy: ":::")
        guard parts.count >= 6 else { return nil }

        let isPlaying = (parts[0].lowercased() == "true")
        let title = parts[1]
        let artist = parts[2]
        let album = parts[3]
        // Locale fix: Turkish locale uses comma as decimal separator in AppleScript output
        let rawDur = parts[4].replacingOccurrences(of: ",", with: ".")
        let rawPos = parts[5].replacingOccurrences(of: ",", with: ".")
        let durationMs = Double(rawDur) ?? 0.0
        let positionSec = Double(rawPos) ?? 0.0
        let artUrl = parts.count > 6 ? parts[6] : nil

        return MediaTrack(
            title: title,
            artist: artist,
            album: album,
            isPlaying: isPlaying,
            playerPosition: positionSec,
            trackDuration: durationMs / 1000.0, // ms to seconds
            appName: "Spotify",
            artworkURL: artUrl
        )
    }

    // MARK: - Apple Music AppleScript
    private func fetchAppleMusicTrack() -> MediaTrack? {
        let scriptSource = """
        if application "Music" is running then
            tell application "Music"
                set isPlaying to (player state is playing)
                set trackName to name of current track
                set trackArtist to artist of current track
                set trackAlbum to album of current track
                set trackDur to duration of current track
                set trackPos to player position
                return (isPlaying as text) & ":::" & trackName & ":::" & trackArtist & ":::" & trackAlbum & ":::" & (trackDur as text) & ":::" & (trackPos as text)
            end tell
        else
            return ""
        end if
        """
        guard let output = runAppleScript(scriptSource), !output.isEmpty else { return nil }
        let parts = output.components(separatedBy: ":::")
        guard parts.count >= 6 else { return nil }

        let isPlaying = (parts[0].lowercased() == "true")
        let title = parts[1]
        let artist = parts[2]
        let album = parts[3]
        // Locale fix: Turkish locale uses comma as decimal separator
        let rawDur = parts[4].replacingOccurrences(of: ",", with: ".")
        let rawPos = parts[5].replacingOccurrences(of: ",", with: ".")
        let durationSec = Double(rawDur) ?? 0.0
        let positionSec = Double(rawPos) ?? 0.0

        return MediaTrack(
            title: title,
            artist: artist,
            album: album,
            isPlaying: isPlaying,
            playerPosition: positionSec,
            trackDuration: durationSec,
            appName: "Music",
            artworkURL: nil
        )
    }

    // MARK: - Open Playing Application
    public func openPlayingApp() {
        guard let track = currentTrack else { return }

        DispatchQueue.main.async {
            // Check if playing from YouTube or Chrome
            if track.appName == "YouTube" || track.bundleIdentifier == "com.google.Chrome" || track.appName.lowercased().contains("chrome") {
                let script = """
                tell application "Google Chrome"
                    activate
                    repeat with w in windows
                        set tabIndex to 0
                        repeat with t in tabs of w
                            set tabIndex to tabIndex + 1
                            if URL of t contains "youtube.com" then
                                set active tab index of w to tabIndex
                                set index of w to 1
                                return
                            end if
                        end repeat
                    end repeat
                end tell
                """
                self.runAppleScriptAsync(script)
                return
            }

            // Spotify
            if track.appName.lowercased() == "spotify" || track.bundleIdentifier == "com.spotify.client" {
                self.runAppleScriptAsync("tell application \"Spotify\" to activate")
                return
            }

            // Apple Music
            if track.appName.lowercased() == "music" || track.bundleIdentifier == "com.apple.Music" {
                self.runAppleScriptAsync("tell application \"Music\" to activate")
                return
            }

            // Fallback by bundle identifier
            if let bundleId = track.bundleIdentifier, !bundleId.isEmpty,
               let url = NSWorkspace.shared.urlForApplication(withBundleIdentifier: bundleId) {
                let config = NSWorkspace.OpenConfiguration()
                config.activates = true
                NSWorkspace.shared.openApplication(at: url, configuration: config)
            }
        }
    }

    // MARK: - Native macOS Media Keys (HID Event Tap)
    public static func postMediaKey(_ key: Int32) {
        func doKey(_ down: Bool) {
            let flags = NSEvent.ModifierFlags(rawValue: down ? 0xa00 : 0xb00)
            let data1 = Int((key << 16) | (down ? 0xa00 : 0xb00))
            let ev = NSEvent.otherEvent(
                with: .systemDefined,
                location: .zero,
                modifierFlags: flags,
                timestamp: 0,
                windowNumber: 0,
                context: nil,
                subtype: 8, // NX_SUBTYPE_AUX_CONTROL_BUTTONS
                data1: data1,
                data2: -1
            )
            let cgEv = ev?.cgEvent
            cgEv?.post(tap: .cghidEventTap)
        }
        doKey(true)
        doKey(false)
    }

    // MARK: - Playback Controls
    public func togglePlayPause() {
        guard let track = currentTrack else { return }

        NSLog("[NotchHub] togglePlayPause for: \(track.appName), isPlaying before: \(track.isPlaying)")

        if track.isMediaRemoteSource || track.appName == "YouTube" || track.bundleIdentifier == "com.google.Chrome" {
            let ok = MediaRemoteBridge.shared.sendCommand(.togglePlayPause)
            if !ok {
                Self.postMediaKey(16) // NX_KEYTYPE_PLAY
            }
        } else {
            runAppleScriptAsync("tell application \"\(track.appName)\" to playpause")
        }

        // Immediate local toggle for responsive UI
        var updated = track
        updated.isPlaying.toggle()
        self.currentTrack = updated
        self.isAnyMediaPlaying = updated.isPlaying
    }

    public func nextTrack() {
        guard let track = currentTrack else { return }

        NSLog("[NotchHub] nextTrack for: \(track.appName)")

        if track.isMediaRemoteSource || track.appName == "YouTube" || track.bundleIdentifier == "com.google.Chrome" {
            let ok = MediaRemoteBridge.shared.sendCommand(.nextTrack)
            if !ok {
                Self.postMediaKey(17) // NX_KEYTYPE_NEXT
            }
        } else {
            runAppleScriptAsync("tell application \"\(track.appName)\" to next track")
        }

        DispatchQueue.main.asyncAfter(deadline: .now() + 0.3) { [weak self] in
            self?.pollNowPlaying()
        }
    }

    public func previousTrack() {
        guard let track = currentTrack else { return }

        NSLog("[NotchHub] previousTrack for: \(track.appName)")

        if track.isMediaRemoteSource || track.appName == "YouTube" || track.bundleIdentifier == "com.google.Chrome" {
            let ok = MediaRemoteBridge.shared.sendCommand(.previousTrack)
            if !ok {
                Self.postMediaKey(18) // NX_KEYTYPE_PREVIOUS
            }
        } else {
            runAppleScriptAsync("tell application \"\(track.appName)\" to previous track")
        }

        DispatchQueue.main.asyncAfter(deadline: .now() + 0.3) { [weak self] in
            self?.pollNowPlaying()
        }
    }

    public func seek(to seconds: Double) {
        guard let track = currentTrack else { return }

        var updated = track
        updated.playerPosition = seconds
        self.currentTrack = updated

        if track.isMediaRemoteSource || track.appName == "YouTube" || track.bundleIdentifier == "com.google.Chrome" {
            MediaRemoteBridge.shared.seek(to: seconds)
        } else {
            let secInt = Int(seconds)
            runAppleScriptAsync("tell application \"\(track.appName)\" to set player position to \(secInt)")
        }
    }

    private func runAppleScript(_ source: String) -> String? {
        guard let script = NSAppleScript(source: source) else { return nil }
        var errorDict: NSDictionary?
        let result = script.executeAndReturnError(&errorDict)
        if errorDict != nil { return nil }
        return result.stringValue
    }

    private func runAppleScriptAsync(_ source: String) {
        DispatchQueue.global(qos: .userInitiated).async {
            if let script = NSAppleScript(source: source) {
                var errorDict: NSDictionary?
                script.executeAndReturnError(&errorDict)
            }
        }
    }
}
