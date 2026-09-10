import AppKit
import Foundation

public final class ChromeYouTubeBridge {
    public static let shared = ChromeYouTubeBridge()

    public enum Command {
        case togglePlayPause
        case next
        case previous
        case seek(Double)
    }

    public enum ControlResult: Equatable {
        case success
        case javascriptDisabled
        case tabNotFound
        case unsupported
        case failed(String)
    }

    private struct PageSnapshot: Decodable {
        let title: String
        let artist: String
        let album: String
        let artworkURL: String?
        let isPlaying: Bool
        let position: Double
        let duration: Double
    }

    private init() {}

    public func fetchTrack() -> MediaTrack? {
        guard !NSRunningApplication.runningApplications(withBundleIdentifier: "com.google.Chrome").isEmpty else {
            return nil
        }

        let pageJavaScript = """
        (() => {
          const video = document.querySelector('video');
          const metadata = navigator.mediaSession && navigator.mediaSession.metadata;
          const cleanTitle = document.title.replace(/\\s*[-–]\\s*YouTube(?: Music)?\\s*$/, '');
          const artwork = metadata && metadata.artwork && metadata.artwork.length
            ? metadata.artwork[metadata.artwork.length - 1].src : null;
          const finite = value => Number.isFinite(value) ? value : 0;
          return JSON.stringify({
            title: (metadata && metadata.title) || cleanTitle || 'YouTube',
            artist: (metadata && metadata.artist) || 'YouTube',
            album: (metadata && metadata.album) || 'YouTube',
            artworkURL: artwork,
            isPlaying: !!video && !video.paused && !video.ended,
            position: video ? finite(video.currentTime) : 0,
            duration: video ? finite(video.duration) : 0
          });
        })()
        """

        let script = """
        on inspectYouTubeTab(browserTab)
            tell application "Google Chrome"
                set tabTitle to title of browserTab
                set tabURL to URL of browserTab
                try
                    set pageState to execute browserTab javascript \(appleScriptLiteral(pageJavaScript))
                    return {tabTitle, tabURL, pageState, ""}
                on error errorMessage number errorNumber
                    return {tabTitle, tabURL, "", errorMessage, errorNumber}
                end try
            end tell
        end inspectYouTubeTab

        tell application "Google Chrome"
            if (count of windows) is 0 then return {}

            set frontTab to active tab of front window
            set frontURL to URL of frontTab
            if frontURL contains "youtube.com/watch" or frontURL contains "music.youtube.com" then
                return my inspectYouTubeTab(frontTab)
            end if

            repeat with browserWindow in windows
                repeat with browserTab in tabs of browserWindow
                    set tabURL to URL of browserTab
                    if tabURL contains "youtube.com/watch" or tabURL contains "music.youtube.com" then
                        return my inspectYouTubeTab(browserTab)
                    end if
                end repeat
            end repeat
            return {}
        end tell
        """

        guard let values = runAppleScriptList(script), values.count >= 2 else { return nil }
        var fallbackTitle = values[0].stringValue?.trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
        let sourceURL = values[1].stringValue ?? ""
        guard !fallbackTitle.isEmpty, !sourceURL.isEmpty else { return nil }

        fallbackTitle = fallbackTitle
            .replacingOccurrences(of: " - YouTube Music", with: "")
            .replacingOccurrences(of: " - YouTube", with: "")

        var thumbnailURL = Self.thumbnailURL(from: sourceURL)
        if values.count >= 3,
           let json = values[2].stringValue,
           let data = json.data(using: .utf8),
           let snapshot = try? JSONDecoder().decode(PageSnapshot.self, from: data) {
            if let artwork = snapshot.artworkURL, !artwork.isEmpty {
                thumbnailURL = artwork
            }
            return MediaTrack(
                title: snapshot.title,
                artist: snapshot.artist,
                album: snapshot.album,
                isPlaying: snapshot.isPlaying,
                playerPosition: snapshot.position,
                trackDuration: snapshot.duration,
                appName: "YouTube",
                artworkURL: thumbnailURL,
                bundleIdentifier: "com.google.Chrome",
                sourceURL: sourceURL
            )
        }

        return MediaTrack(
            title: fallbackTitle,
            artist: "YouTube",
            album: "YouTube",
            appName: "YouTube",
            artworkURL: thumbnailURL,
            bundleIdentifier: "com.google.Chrome",
            sourceURL: sourceURL
        )
    }

    public func send(_ command: Command, preferredURL: String?) -> ControlResult {
        let javaScript: String
        switch command {
        case .togglePlayPause:
            javaScript = """
            (() => { const video = document.querySelector('video'); if (!video) return 'unsupported'; if (video.paused) video.play(); else video.pause(); return 'success'; })()
            """
        case .next:
            javaScript = """
            (() => { const selectors = ['.ytp-next-button', 'ytmusic-player-bar .next-button', 'tp-yt-paper-icon-button.next-button']; const button = selectors.map(s => document.querySelector(s)).find(Boolean); if (!button) return 'unsupported'; button.click(); return 'success'; })()
            """
        case .previous:
            javaScript = """
            (() => { const selectors = ['.ytp-prev-button', 'ytmusic-player-bar .previous-button', 'tp-yt-paper-icon-button.previous-button']; const button = selectors.map(s => document.querySelector(s)).find(Boolean); if (button) { button.click(); return 'success'; } const video = document.querySelector('video'); if (video) { video.currentTime = 0; return 'success'; } return 'unsupported'; })()
            """
        case .seek(let seconds):
            let safeSeconds = seconds.isFinite ? max(0, seconds) : 0
            let formatted = String(format: "%.3f", locale: Locale(identifier: "en_US_POSIX"), safeSeconds)
            javaScript = """
            (() => { const video = document.querySelector('video'); if (!video) return 'unsupported'; video.currentTime = \(formatted); return 'success'; })()
            """
        }

        let preferredURL = preferredURL ?? ""
        let script = """
        tell application "Google Chrome"
            repeat with browserWindow in windows
                repeat with browserTab in tabs of browserWindow
                    set tabURL to URL of browserTab
                    if (\(appleScriptLiteral(preferredURL)) is not "" and tabURL is \(appleScriptLiteral(preferredURL))) or (\(appleScriptLiteral(preferredURL)) is "" and (tabURL contains "youtube.com/watch" or tabURL contains "music.youtube.com")) then
                        try
                            set commandResult to execute browserTab javascript \(appleScriptLiteral(javaScript))
                            return {"result", commandResult}
                        on error errorMessage number errorNumber
                            return {"error", errorMessage, errorNumber}
                        end try
                    end if
                end repeat
            end repeat
            return {"notFound", ""}
        end tell
        """

        guard let values = runAppleScriptList(script), let kind = values.first?.stringValue else {
            return .failed("Chrome yanıt vermedi.")
        }

        let payload = values.count > 1 ? values[1].stringValue : nil
        return Self.classifyControlResponse(kind: kind, payload: payload)
    }

    static func classifyControlResponse(kind: String, payload: String?) -> ControlResult {
        switch kind {
        case "result":
            return payload == "success" ? .success : .unsupported
        case "notFound":
            return .tabNotFound
        case "error":
            let message = payload ?? "Bilinmeyen Chrome hatası"
            if message.localizedCaseInsensitiveContains("javascript") || message.localizedCaseInsensitiveContains("apple events") {
                return .javascriptDisabled
            }
            return .failed(message)
        default:
            return .failed("Beklenmeyen Chrome yanıtı.")
        }
    }

    private static func thumbnailURL(from sourceURL: String) -> String? {
        guard let queryItems = URLComponents(string: sourceURL)?.queryItems,
              let videoID = queryItems.first(where: { $0.name == "v" })?.value,
              !videoID.isEmpty else { return nil }
        return "https://img.youtube.com/vi/\(videoID)/hqdefault.jpg"
    }

    private func appleScriptLiteral(_ value: String) -> String {
        let escaped = value
            .replacingOccurrences(of: "\\", with: "\\\\")
            .replacingOccurrences(of: "\"", with: "\\\"")
            .replacingOccurrences(of: "\r", with: "\\r")
            .replacingOccurrences(of: "\n", with: "\\n")
        return "\"\(escaped)\""
    }

    private func runAppleScriptList(_ source: String) -> [NSAppleEventDescriptor]? {
        guard let script = NSAppleScript(source: source) else { return nil }
        var errorDictionary: NSDictionary?
        let result = script.executeAndReturnError(&errorDictionary)
        guard errorDictionary == nil, result.numberOfItems > 0 else { return nil }
        return (1...result.numberOfItems).compactMap { result.atIndex($0) }
    }
}
