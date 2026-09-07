import Foundation

public enum IslandMode: Equatable {
    case compact
    case expandedMedia
    case volumeHUD(level: Float)
    case fileShelf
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
        isMediaRemoteSource: Bool = false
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
    }
}
