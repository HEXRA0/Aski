import Foundation

public enum IslandMode: Equatable {
    case compact
    case expandedMedia
    case volumeHUD(state: AudioHUDState)
    case fileShelf
}

public enum IslandPresentationPolicy {
    public static func preferredExpandedMode(
        mediaControlsEnabled: Bool,
        isMediaPlaying: Bool,
        fileShelfEnabled: Bool,
        hasShelfItems: Bool
    ) -> IslandMode? {
        if fileShelfEnabled, hasShelfItems {
            return .fileShelf
        }
        if mediaControlsEnabled, isMediaPlaying {
            return .expandedMedia
        }
        return nil
    }
}

public struct MediaTrack: Equatable {
    public var title: String
    public var artist: String
    public var album: String
    public var isPlaying: Bool
    public var playerPosition: Double
    public var trackDuration: Double
    public var appName: String // "Spotify", "Music", "YouTube", etc.
    public var artworkURL: String?
    public var artworkData: Data?
    public var bundleIdentifier: String?
    public var isMediaRemoteSource: Bool
    public var sourceURL: String?

    public init(
        title: String = "",
        artist: String = "",
        album: String = "",
        isPlaying: Bool = false,
        playerPosition: Double = 0,
        trackDuration: Double = 0,
        appName: String = "Music",
        artworkURL: String? = nil,
        artworkData: Data? = nil,
        bundleIdentifier: String? = nil,
        isMediaRemoteSource: Bool = false,
        sourceURL: String? = nil
    ) {
        self.title = title
        self.artist = artist
        self.album = album
        self.isPlaying = isPlaying
        self.playerPosition = playerPosition
        self.trackDuration = trackDuration
        self.appName = appName
        self.artworkURL = artworkURL
        self.artworkData = artworkData
        self.bundleIdentifier = bundleIdentifier
        self.isMediaRemoteSource = isMediaRemoteSource
        self.sourceURL = sourceURL
    }

    public var normalizedTitle: String {
        title.trimmingCharacters(in: .whitespacesAndNewlines)
    }

    public var identityKey: String {
        [bundleIdentifier ?? appName, normalizedTitle, artist]
            .joined(separator: "|")
            .lowercased()
    }

    public var hasSeekableTimeline: Bool {
        trackDuration.isFinite && trackDuration > 0
    }

    public var clampedPosition: Double {
        guard hasSeekableTimeline else { return max(0, playerPosition.isFinite ? playerPosition : 0) }
        return min(trackDuration, max(0, playerPosition.isFinite ? playerPosition : 0))
    }

    public var progress: Double {
        guard hasSeekableTimeline else { return 0 }
        return min(1, max(0, clampedPosition / trackDuration))
    }
}

public enum MediaCandidateSelector {
    /// Selects the active system source first, while retaining useful paused metadata.
    public static func select(
        remote: MediaTrack?,
        spotify: MediaTrack?,
        music: MediaTrack?,
        browserFallback: MediaTrack? = nil
    ) -> MediaTrack? {
        let candidates = [remote, spotify, music, browserFallback]
            .compactMap { $0 }
            .filter { !$0.normalizedTitle.isEmpty }

        if let activeRemote = remote, activeRemote.isPlaying, !activeRemote.normalizedTitle.isEmpty {
            return activeRemote
        }
        if let active = candidates.first(where: { $0.isPlaying }) {
            return active
        }

        // App-specific APIs generally retain better paused metadata than MediaRemote.
        return [spotify, music, remote, browserFallback]
            .compactMap { $0 }
            .first(where: { !$0.normalizedTitle.isEmpty })
    }
}
