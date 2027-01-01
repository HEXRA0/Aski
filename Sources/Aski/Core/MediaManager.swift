import AppKit
import Combine

public final class MediaManager: ObservableObject {
    public static let shared = MediaManager()

    @Published public private(set) var currentTrack: MediaTrack?
    @Published public private(set) var isAnyMediaPlaying = false
    @Published public private(set) var lastUpdatedAt: Date?
    @Published public private(set) var lastError: String?
    @Published public private(set) var controlNotice: String?

    private let pollQueue = DispatchQueue(label: "com.halil.aski.media-poll", qos: .utility)
    private let pollStateLock = NSLock()
    private let artworkRequestLock = NSLock()
    private let artworkCache = NSCache<NSString, NSData>()
    private var artworkRequests = Set<String>()
    private var pollInFlight = false
    private var pollingTimer: Timer?
    private var progressTimer: Timer?
    private var consecutiveEmptyPolls = 0
    private var cachedRemoteTrack: MediaTrack?
    private var remoteFetchedAt = Date.distantPast
    private var nextRemoteRefreshAt = Date.distantPast

    private init() {}

    public func startPolling() {
        DispatchQueue.main.async { [weak self] in
            guard let self, self.pollingTimer == nil else { return }

            self.pollNowPlaying()

            let pollingTimer = Timer(timeInterval: 1.5, repeats: true) { [weak self] _ in
                self?.pollNowPlaying()
            }
            RunLoop.main.add(pollingTimer, forMode: .common)
            self.pollingTimer = pollingTimer

            // Every tick redraws the island (including cover art), so once a second is enough.
            let progressTimer = Timer(timeInterval: 1, repeats: true) { [weak self] _ in
                self?.advanceProgress(by: 1)
            }
            RunLoop.main.add(progressTimer, forMode: .common)
            self.progressTimer = progressTimer
        }
    }

    public func stopPolling(clearTrack: Bool = true) {
        DispatchQueue.main.async { [weak self] in
            guard let self else { return }
            self.pollingTimer?.invalidate()
            self.progressTimer?.invalidate()
            self.pollingTimer = nil
            self.progressTimer = nil

            if clearTrack {
                self.currentTrack = nil
                self.isAnyMediaPlaying = false
            }
        }
    }

    public func pollNowPlaying() {
        guard AppSettings.shared.mediaControlsEnabled else {
            stopPolling()
            return
        }

        pollStateLock.lock()
        guard !pollInFlight else {
            pollStateLock.unlock()
            return
        }
        pollInFlight = true
        pollStateLock.unlock()

        pollQueue.async { [weak self] in
            guard let self else { return }
            defer {
                self.pollStateLock.lock()
                self.pollInFlight = false
                self.pollStateLock.unlock()
            }

            let spotify = self.isApplicationRunning("com.spotify.client") ? self.fetchSpotifyTrack() : nil
            let music = self.isApplicationRunning("com.apple.Music") ? self.fetchAppleMusicTrack() : nil

            // Prefer documented, app-specific integrations when one is actively playing.
            if let activeApp = [spotify, music].compactMap({ $0 }).first(where: { $0.isPlaying }) {
                self.publish(activeApp)
                return
            }

            let remote = self.fetchRemoteTrackWithBackoff()
            let chromeFallback = remote == nil ? self.fetchChromeYouTubeTrack() : nil
            let selected = MediaCandidateSelector.select(
                remote: remote,
                spotify: spotify,
                music: music,
                browserFallback: chromeFallback
            )
            self.publish(selected)
        }
    }

    private func publish(_ track: MediaTrack?) {
        DispatchQueue.main.async { [weak self] in
            guard let self else { return }

            if var track {
                self.consecutiveEmptyPolls = 0
                track.playerPosition = track.clampedPosition
                if track.artworkData == nil,
                   let artworkURL = track.artworkURL,
                   let cached = self.artworkCache.object(forKey: artworkURL as NSString) {
                    track.artworkData = cached as Data
                }
                if self.currentTrack != track {
                    self.currentTrack = track
                }
                self.isAnyMediaPlaying = track.isPlaying
                self.lastError = nil
                if !self.isYouTube(track) {
                    self.controlNotice = nil
                }
                self.loadArtworkIfNeeded(for: track)
            } else {
                self.consecutiveEmptyPolls += 1

                // MediaRemote can occasionally miss one response. Retain metadata briefly to
                // prevent visual flicker, but stop local progress immediately.
                if self.consecutiveEmptyPolls < 3, var retained = self.currentTrack {
                    retained.isPlaying = false
                    self.currentTrack = retained
                    self.isAnyMediaPlaying = false
                } else {
                    self.currentTrack = nil
                    self.isAnyMediaPlaying = false
                }
            }
            self.lastUpdatedAt = Date()
        }
    }

    private func loadArtworkIfNeeded(for track: MediaTrack) {
        guard track.artworkData == nil,
              let artworkURL = track.artworkURL,
              artworkCache.object(forKey: artworkURL as NSString) == nil,
              let url = URL(string: artworkURL) else { return }

        artworkRequestLock.lock()
        guard artworkRequests.insert(artworkURL).inserted else {
            artworkRequestLock.unlock()
            return
        }
        artworkRequestLock.unlock()

        URLSession.shared.dataTask(with: url) { [weak self] data, response, _ in
            guard let self else { return }
            defer {
                self.artworkRequestLock.lock()
                self.artworkRequests.remove(artworkURL)
                self.artworkRequestLock.unlock()
            }

            guard let data,
                  data.count <= 10_000_000,
                  let http = response as? HTTPURLResponse,
                  (200..<300).contains(http.statusCode),
                  NSImage(data: data) != nil else { return }

            self.artworkCache.setObject(data as NSData, forKey: artworkURL as NSString)
            DispatchQueue.main.async {
                guard var current = self.currentTrack,
                      current.identityKey == track.identityKey,
                      current.artworkURL == artworkURL else { return }
                current.artworkData = data
                self.currentTrack = current
            }
        }.resume()
    }

    private func advanceProgress(by interval: Double) {
        dispatchPrecondition(condition: .onQueue(.main))
        guard var track = currentTrack, track.isPlaying, track.hasSeekableTimeline else { return }
        track.playerPosition = min(track.trackDuration, track.clampedPosition + interval)
        currentTrack = track
    }

    private func isApplicationRunning(_ bundleIdentifier: String) -> Bool {
        !NSRunningApplication.runningApplications(withBundleIdentifier: bundleIdentifier).isEmpty
    }

    private func fetchRemoteTrackWithBackoff() -> MediaTrack? {
        let now = Date()
        if now < nextRemoteRefreshAt {
            guard var cachedRemoteTrack else { return nil }
            if cachedRemoteTrack.isPlaying {
                cachedRemoteTrack.playerPosition += now.timeIntervalSince(remoteFetchedAt)
            }
            return cachedRemoteTrack
        }

        let track = MediaRemoteBridge.shared.fetchNowPlayingSync()
        cachedRemoteTrack = track
        remoteFetchedAt = now
        // Active sessions stay responsive; unavailable or paused sessions back off to avoid
        // repeatedly hitting a private framework that may be restricted by the OS.
        nextRemoteRefreshAt = now.addingTimeInterval(track?.isPlaying == true ? 3 : 8)
        return track
    }

    // MARK: - Browser fallback

    private func fetchChromeYouTubeTrack() -> MediaTrack? {
        ChromeYouTubeBridge.shared.fetchTrack()
    }

    // MARK: - App-specific metadata fallbacks

    private func fetchSpotifyTrack() -> MediaTrack? {
        let script = """
        tell application "Spotify"
            set artworkURL to ""
            try
                set artworkURL to artwork url of current track
            end try
            return {(player state is playing), name of current track, artist of current track, album of current track, duration of current track, player position, artworkURL}
        end tell
        """
        guard let values = runAppleScriptList(script), values.count >= 6 else { return nil }

        return MediaTrack(
            title: values[1].stringValue ?? "",
            artist: values[2].stringValue ?? "",
            album: values[3].stringValue ?? "",
            isPlaying: values[0].booleanValue,
            playerPosition: descriptorDouble(values[5]),
            trackDuration: descriptorDouble(values[4]) / 1_000,
            appName: "Spotify",
            artworkURL: values.count > 6 ? values[6].stringValue : nil,
            bundleIdentifier: "com.spotify.client"
        )
    }

    private func fetchAppleMusicTrack() -> MediaTrack? {
        let script = """
        tell application "Music"
            return {(player state is playing), name of current track, artist of current track, album of current track, duration of current track, player position}
        end tell
        """
        guard let values = runAppleScriptList(script), values.count >= 6 else { return nil }

        return MediaTrack(
            title: values[1].stringValue ?? "",
            artist: values[2].stringValue ?? "",
            album: values[3].stringValue ?? "",
            isPlaying: values[0].booleanValue,
            playerPosition: descriptorDouble(values[5]),
            trackDuration: descriptorDouble(values[4]),
            appName: "Music",
            bundleIdentifier: "com.apple.Music"
        )
    }

    private func descriptorDouble(_ descriptor: NSAppleEventDescriptor) -> Double {
        if let string = descriptor.stringValue {
            return Double(string.replacingOccurrences(of: ",", with: ".")) ?? 0
        }
        return descriptor.doubleValue
    }

    private func runAppleScriptList(_ source: String) -> [NSAppleEventDescriptor]? {
        guard let result = runAppleScript(source), result.numberOfItems > 0 else { return nil }
        return (1...result.numberOfItems).compactMap { result.atIndex($0) }
    }

    private func runAppleScript(_ source: String) -> NSAppleEventDescriptor? {
        guard let script = NSAppleScript(source: source) else { return nil }
        var errorDictionary: NSDictionary?
        let result = script.executeAndReturnError(&errorDictionary)
        if let errorDictionary {
            DispatchQueue.main.async { [weak self] in
                self?.lastError = errorDictionary[NSAppleScript.errorMessage] as? String
            }
            return nil
        }
        return result
    }

    private func runAppleScriptAsync(_ source: String) {
        pollQueue.async { [weak self] in
            _ = self?.runAppleScript(source)
        }
    }

    // MARK: - Player activation

    public func openPlayingApp() {
        guard let track = currentTrack else { return }

        if track.bundleIdentifier == "com.google.Chrome" || track.appName == "YouTube" {
            let script = """
            tell application "Google Chrome"
                activate
                repeat with browserWindow in windows
                    set tabIndex to 0
                    repeat with browserTab in tabs of browserWindow
                        set tabIndex to tabIndex + 1
                        if URL of browserTab contains "youtube.com" then
                            set active tab index of browserWindow to tabIndex
                            set index of browserWindow to 1
                            return
                        end if
                    end repeat
                end repeat
            end tell
            """
            runAppleScriptAsync(script)
            return
        }

        guard let bundleIdentifier = track.bundleIdentifier,
              let applicationURL = NSWorkspace.shared.urlForApplication(withBundleIdentifier: bundleIdentifier) else { return }
        let configuration = NSWorkspace.OpenConfiguration()
        configuration.activates = true
        NSWorkspace.shared.openApplication(at: applicationURL, configuration: configuration)
    }

    // MARK: - Playback controls

    public static func postMediaKey(_ key: Int32) {
        func post(isDown: Bool) {
            let flags = NSEvent.ModifierFlags(rawValue: isDown ? 0xa00 : 0xb00)
            let data = Int((key << 16) | (isDown ? 0xa00 : 0xb00))
            let event = NSEvent.otherEvent(
                with: .systemDefined,
                location: .zero,
                modifierFlags: flags,
                timestamp: ProcessInfo.processInfo.systemUptime,
                windowNumber: 0,
                context: nil,
                subtype: 8,
                data1: data,
                data2: -1
            )
            event?.cgEvent?.post(tap: .cghidEventTap)
        }
        DispatchQueue.main.async {
            post(isDown: true)
            // A short press duration mirrors the hardware key more faithfully. Posting both
            // phases in the same run-loop slice is ignored by some Chromium versions.
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.015) {
                post(isDown: false)
            }
        }
    }

    public func togglePlayPause() {
        guard var track = currentTrack else { return }

        if isYouTube(track) {
            sendYouTubeCommand(.togglePlayPause, for: track)
        } else if track.isMediaRemoteSource {
            if !MediaRemoteBridge.shared.sendCommand(.togglePlayPause) {
                Self.postMediaKey(16)
            }
        } else if track.bundleIdentifier == "com.spotify.client" {
            runAppleScriptAsync("tell application \"Spotify\" to playpause")
        } else if track.bundleIdentifier == "com.apple.Music" {
            runAppleScriptAsync("tell application \"Music\" to playpause")
        } else {
            Self.postMediaKey(16)
        }

        track.isPlaying.toggle()
        currentTrack = track
        isAnyMediaPlaying = track.isPlaying
        scheduleRefresh()
    }

    public func nextTrack() {
        sendTransportCommand(remote: .nextTrack, mediaKey: 17, appCommand: "next track")
    }

    public func previousTrack() {
        sendTransportCommand(remote: .previousTrack, mediaKey: 18, appCommand: "previous track")
    }

    private func sendTransportCommand(remote: MediaRemoteBridge.Command, mediaKey: Int32, appCommand: String) {
        guard let track = currentTrack else { return }

        if isYouTube(track) {
            let youtubeCommand: ChromeYouTubeBridge.Command = remote == .nextTrack ? .next : .previous
            sendYouTubeCommand(youtubeCommand, for: track)
        } else if track.isMediaRemoteSource {
            if !MediaRemoteBridge.shared.sendCommand(remote) {
                Self.postMediaKey(mediaKey)
            }
        } else if track.bundleIdentifier == "com.spotify.client" {
            runAppleScriptAsync("tell application \"Spotify\" to \(appCommand)")
        } else if track.bundleIdentifier == "com.apple.Music" {
            runAppleScriptAsync("tell application \"Music\" to \(appCommand)")
        } else {
            Self.postMediaKey(mediaKey)
        }
        scheduleRefresh()
    }

    public func seek(to seconds: Double) {
        guard var track = currentTrack, track.hasSeekableTimeline else { return }
        let target = min(track.trackDuration, max(0, seconds))
        track.playerPosition = target
        currentTrack = track

        if isYouTube(track) {
            sendYouTubeCommand(.seek(target), for: track)
        } else if track.isMediaRemoteSource {
            MediaRemoteBridge.shared.seek(to: target)
        } else if track.bundleIdentifier == "com.spotify.client" {
            runAppleScriptAsync("tell application \"Spotify\" to set player position to \(target)")
        } else if track.bundleIdentifier == "com.apple.Music" {
            runAppleScriptAsync("tell application \"Music\" to set player position to \(target)")
        }
    }

    private func scheduleRefresh() {
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.4) { [weak self] in
            self?.pollNowPlaying()
        }
    }

    private func isYouTube(_ track: MediaTrack) -> Bool {
        track.bundleIdentifier == "com.google.Chrome" || track.appName == "YouTube"
    }

    private func sendYouTubeCommand(_ command: ChromeYouTubeBridge.Command, for track: MediaTrack) {
        pollQueue.async { [weak self] in
            guard let self else { return }
            let result = ChromeYouTubeBridge.shared.send(command, preferredURL: track.sourceURL)

            DispatchQueue.main.async {
                switch result {
                case .success:
                    self.controlNotice = nil
                case .javascriptDisabled:
                    if AXIsProcessTrusted(), let key = Self.fallbackMediaKey(for: command) {
                        self.controlNotice = nil
                        Self.postMediaKey(key)
                    } else {
                        self.controlNotice = "Chrome → Görünüm → Geliştirici → Apple Events'ten JavaScript'e izin ver seçeneğini aç."
                    }
                case .tabNotFound:
                    self.controlNotice = "YouTube sekmesi bulunamadı; çalan sekmeyi açık tutup yeniden dene."
                case .unsupported:
                    self.controlNotice = "Bu sayfa doğrudan komutu desteklemedi; macOS medya tuşu denendi."
                    if AXIsProcessTrusted(), let key = Self.fallbackMediaKey(for: command) { Self.postMediaKey(key) }
                case .failed(let message):
                    self.controlNotice = "Chrome denetimi başarısız: \(message)"
                    if AXIsProcessTrusted(), let key = Self.fallbackMediaKey(for: command) { Self.postMediaKey(key) }
                }
            }
        }
    }

    private static func fallbackMediaKey(for command: ChromeYouTubeBridge.Command) -> Int32? {
        switch command {
        case .togglePlayPause: return 16
        case .next: return 17
        case .previous: return 18
        case .seek: return nil
        }
    }
}
