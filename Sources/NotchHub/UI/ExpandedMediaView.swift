import SwiftUI

public struct ExpandedMediaView: View {
    @ObservedObject var detector = NotchDetector.shared
    @ObservedObject var media = MediaManager.shared

    public var body: some View {
        if let track = media.currentTrack {
            VStack(spacing: 12) {
                // Top Row: Artwork + Track Details + App Badge
                // Generous top padding ensures content is completely below the physical notch
                HStack(spacing: 12) {
                    // Album Artwork
                    Group {
                        if let artUrl = track.artworkURL, let url = URL(string: artUrl) {
                            AsyncImage(url: url) { phase in
                                switch phase {
                                case .success(let image):
                                    image.resizable().scaledToFill()
                                default:
                                    artworkPlaceholder(appName: track.appName)
                                }
                            }
                        } else {
                            artworkPlaceholder(appName: track.appName)
                        }
                    }
                    .frame(width: 52, height: 52)
                    .clipShape(RoundedRectangle(cornerRadius: 10))
                    .overlay(
                        RoundedRectangle(cornerRadius: 10)
                            .stroke(Color.white.opacity(0.15), lineWidth: 1)
                    )
                    .shadow(color: .black.opacity(0.4), radius: 4, y: 2)

                    // Track Info
                    VStack(alignment: .leading, spacing: 3) {
                        Text(track.title)
                            .font(.system(size: 13, weight: .bold))
                            .foregroundColor(.white)
                            .lineLimit(1)

                        Text(track.artist)
                            .font(.system(size: 11, weight: .medium))
                            .foregroundColor(.gray)
                            .lineLimit(1)

                        Text(track.album)
                            .font(.system(size: 10))
                            .foregroundColor(.gray.opacity(0.7))
                            .lineLimit(1)
                    }

                    Spacer()

                    // Mini Live Waveform
                    MiniWaveformView(
                        isPlaying: track.isPlaying,
                        color: track.appName == "Spotify" ? .green : .pink
                    )
                    .padding(.trailing, 4)
                }

                // Middle Row: Interactive Progress Slider with Seeking
                VStack(spacing: 4) {
                    GeometryReader { geo in
                        let progress = track.trackDuration > 0
                            ? min(1.0, max(0.0, track.playerPosition / track.trackDuration))
                            : 0.0

                        ZStack(alignment: .leading) {
                            Capsule()
                                .fill(Color.white.opacity(0.2))
                                .frame(height: 5)

                            Capsule()
                                .fill(Color.white)
                                .frame(width: max(5, geo.size.width * CGFloat(progress)), height: 5)
                        }
                        .contentShape(Rectangle())
                        // Interactive tap & drag to seek
                        .gesture(
                            DragGesture(minimumDistance: 0)
                                .onChanged { gesture in
                                    let frac = min(1.0, max(0.0, gesture.location.x / geo.size.width))
                                    media.seek(to: frac * track.trackDuration)
                                }
                        )
                    }
                    .frame(height: 8)

                    HStack {
                        Text(formatTime(track.playerPosition))
                            .font(.system(size: 9, weight: .medium, design: .monospaced))
                            .foregroundColor(.gray)

                        Spacer()

                        Text(formatTime(track.trackDuration))
                            .font(.system(size: 9, weight: .medium, design: .monospaced))
                            .foregroundColor(.gray)
                    }
                }

                // Bottom Row: Playback Controls
                HStack(spacing: 28) {
                    Button(action: {
                        media.previousTrack()
                    }) {
                        Image(systemName: "backward.fill")
                            .font(.system(size: 15))
                            .foregroundColor(.white)
                    }
                    .buttonStyle(.plain)

                    Button(action: {
                        media.togglePlayPause()
                    }) {
                        Image(systemName: track.isPlaying ? "pause.circle.fill" : "play.circle.fill")
                            .font(.system(size: 30))
                            .foregroundColor(.white)
                    }
                    .buttonStyle(.plain)

                    Button(action: {
                        media.nextTrack()
                    }) {
                        Image(systemName: "forward.fill")
                            .font(.system(size: 15))
                            .foregroundColor(.white)
                    }
                    .buttonStyle(.plain)
                }
            }
            .padding(.horizontal, 16)
            .padding(.top, detector.hasPhysicalNotch ? detector.notchHeight + 20 : 16)
            .padding(.bottom, 16)
        } else {
            // No media playing fallback
            VStack(spacing: 6) {
                Image(systemName: "music.note.list")
                    .font(.system(size: 20))
                    .foregroundColor(.gray)
                Text("No Music Playing")
                    .font(.system(size: 12, weight: .medium))
                    .foregroundColor(.gray)
            }
            .padding(.top, detector.hasPhysicalNotch ? detector.notchHeight + 20 : 16)
            .padding(.bottom, 20)
        }
    }

    private func artworkPlaceholder(appName: String) -> some View {
        ZStack {
            Color.white.opacity(0.1)
            Image(systemName: appName == "Spotify" ? "waveform.circle.fill" : "music.note")
                .font(.system(size: 24))
                .foregroundColor(appName == "Spotify" ? .green : .pink)
        }
    }

    private func formatTime(_ seconds: Double) -> String {
        guard !seconds.isNaN && !seconds.isInfinite && seconds >= 0 else { return "0:00" }
        let total = Int(seconds)
        let m = total / 60
        let s = total % 60
        return String(format: "%d:%02d", m, s)
    }
}
