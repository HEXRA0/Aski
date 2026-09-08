import Testing
@testable import NotchHub

@Test func progressIsClampedToTimeline() {
    var track = MediaTrack(title: "Track", playerPosition: 150, trackDuration: 100)
    #expect(track.progress == 1)
    #expect(track.clampedPosition == 100)

    track.playerPosition = -20
    #expect(track.progress == 0)
    #expect(track.clampedPosition == 0)
}

@Test func invalidTimelineIsNotSeekable() {
    let track = MediaTrack(title: "Live", playerPosition: 42, trackDuration: 0)
    #expect(!track.hasSeekableTimeline)
    #expect(track.progress == 0)
}

@Test func activeRemoteCandidateWins() {
    let remote = MediaTrack(title: "YouTube", isPlaying: true, appName: "YouTube")
    let spotify = MediaTrack(title: "Paused Spotify", isPlaying: false, appName: "Spotify")

    #expect(MediaCandidateSelector.select(remote: remote, spotify: spotify, music: nil) == remote)
}

@Test func activeFallbackWinsOverPausedRemoteCandidate() {
    let remote = MediaTrack(title: "Paused Browser", isPlaying: false, appName: "Browser")
    let music = MediaTrack(title: "Playing Music", isPlaying: true, appName: "Music")

    #expect(MediaCandidateSelector.select(remote: remote, spotify: nil, music: music) == music)
}

@Test func blankCandidatesAreIgnored() {
    let blank = MediaTrack(title: "   ", isPlaying: true)
    #expect(MediaCandidateSelector.select(remote: blank, spotify: nil, music: nil) == nil)
}

@Test func browserSourceURLIsRetainedForTargetedControls() {
    let url = "https://www.youtube.com/watch?v=example"
    let track = MediaTrack(title: "Video", appName: "YouTube", sourceURL: url)
    #expect(track.sourceURL == url)
}

@Test func localizedChromeJavaScriptErrorIsRecognized() {
    let message = "JavaScript'i AppleScript üzerinden çalıştırma seçeneği kapalı."
    #expect(ChromeYouTubeBridge.classifyControlResponse(kind: "error", payload: message) == .javascriptDisabled)
}

@Test func successfulChromeCommandIsRecognized() {
    #expect(ChromeYouTubeBridge.classifyControlResponse(kind: "result", payload: "success") == .success)
}

@Test func islandStaysCompactWithoutActiveContent() {
    let mode = IslandPresentationPolicy.preferredExpandedMode(
        mediaControlsEnabled: true,
        isMediaPlaying: false,
        fileShelfEnabled: true,
        hasShelfItems: false
    )
    #expect(mode == nil)
}

@Test func pausedMetadataDoesNotExpandIsland() {
    let mode = IslandPresentationPolicy.preferredExpandedMode(
        mediaControlsEnabled: true,
        isMediaPlaying: false,
        fileShelfEnabled: false,
        hasShelfItems: false
    )
    #expect(mode == nil)
}

@Test func activeMediaExpandsIsland() {
    let mode = IslandPresentationPolicy.preferredExpandedMode(
        mediaControlsEnabled: true,
        isMediaPlaying: true,
        fileShelfEnabled: true,
        hasShelfItems: false
    )
    #expect(mode == .expandedMedia)
}

@Test func shelfContentTakesExpansionPriority() {
    let mode = IslandPresentationPolicy.preferredExpandedMode(
        mediaControlsEnabled: true,
        isMediaPlaying: true,
        fileShelfEnabled: true,
        hasShelfItems: true
    )
    #expect(mode == .fileShelf)
}
