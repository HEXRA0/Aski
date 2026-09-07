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
        self.pollNowPlaying()
        self.timer = Timer.scheduledTimer(withTimeInterval: 1.0, repeats: true) { [weak self] _ in
            self?.pollNowPlaying()
        }
    }

    private func startSmoothProgressTimer() {
        self.progressTimer = Timer.scheduledTimer(withTimeInterval: 0.5, repeats: true) { [weak self] _ in
            guard let self = self, let track = self.currentTrack, track.isPlaying else { return }
            if track.playerPosition < track.trackDuration {
                var updated = track
                updated.playerPosition += 0.5
                DispatchQueue.main.async {
                    self.currentTrack = updated
                }
            }
        }
    }

    public func pollNowPlaying() {
        DispatchQueue.global(qos: .userInitiated).async { [weak self] in
            // 1. Try Spotify first
            if let spotifyTrack = self?.fetchSpotifyTrack(), spotifyTrack.isPlaying {
                DispatchQueue.main.async {
                    self?.currentTrack = spotifyTrack
                    self?.isAnyMediaPlaying = true
                }
                return
            }

            // 2. Try Apple Music
            if let musicTrack = self?.fetchAppleMusicTrack(), musicTrack.isPlaying {
                DispatchQueue.main.async {
                    self?.currentTrack = musicTrack
                    self?.isAnyMediaPlaying = true
                }
                return
            }

            // 3. Fallback: check if either is paused but has track info
            if let spotifyTrack = self?.fetchSpotifyTrack(), !spotifyTrack.title.isEmpty {
                DispatchQueue.main.async {
                    self?.currentTrack = spotifyTrack
                    self?.isAnyMediaPlaying = false
                }
                return
            }

            if let musicTrack = self?.fetchAppleMusicTrack(), !musicTrack.title.isEmpty {
                DispatchQueue.main.async {
                    self?.currentTrack = musicTrack
                    self?.isAnyMediaPlaying = false
                }
                return
            }

            DispatchQueue.main.async {
                self?.currentTrack = nil
                self?.isAnyMediaPlaying = false
            }
        }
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

    // MARK: - Playback Controls
    public func togglePlayPause() {
        guard let app = currentTrack?.appName else { return }
        runAppleScriptAsync("tell application \"\(app)\" to playpause")
        // Immediate local toggle for responsive UI
        if var track = currentTrack {
            track.isPlaying.toggle()
            self.currentTrack = track
            self.isAnyMediaPlaying = track.isPlaying
        }
    }

    public func nextTrack() {
        guard let app = currentTrack?.appName else { return }
        runAppleScriptAsync("tell application \"\(app)\" to next track")
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.3) { [weak self] in
            self?.pollNowPlaying()
        }
    }

    public func previousTrack() {
        guard let app = currentTrack?.appName else { return }
        runAppleScriptAsync("tell application \"\(app)\" to previous track")
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.3) { [weak self] in
            self?.pollNowPlaying()
        }
    }

    public func seek(to seconds: Double) {
        guard let app = currentTrack?.appName else { return }
        if var track = currentTrack {
            track.playerPosition = seconds
            self.currentTrack = track
        }
        let secInt = Int(seconds)
        runAppleScriptAsync("tell application \"\(app)\" to set player position to \(secInt)")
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
