import SwiftUI

public struct ExpandedMediaView: View {
    @ObservedObject var detector = NotchDetector.shared
    @ObservedObject var media = MediaManager.shared

    @State private var isDragging: Bool = false
    @State private var dragFraction: Double = 0.0

    public var body: some View {
        if let track = media.currentTrack {
            VStack(spacing: 12) {
                // Top Row: Clickable Card to Open Playing App (Spotify / Apple Music / YouTube)
                HStack(spacing: 12) {
                    // Album Artwork
                    Group {
                        if let artData = track.artworkData, let nsImg = NSImage(data: artData) {
                            Image(nsImage: nsImg)
                                .resizable()
                                .scaledToFill()
                        } else if let artUrl = track.artworkURL, let url = URL(string: artUrl) {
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

                    // Track Info with external link indicator
                    VStack(alignment: .leading, spacing: 3) {
                        HStack(spacing: 4) {
                            Text(track.title)
                                .font(.system(size: 13, weight: .bold))
                                .foregroundColor(.white)
                                .lineLimit(1)

                            Image(systemName: "arrow.up.right")
                                .font(.system(size: 9, weight: .semibold))
                                .foregroundColor(.gray.opacity(0.8))
                        }

                        Text(track.artist)
                            .font(.system(size: 11, weight: .medium))
                            .foregroundColor(.gray)
                            .lineLimit(1)

                        Text(track.album.isEmpty ? track.appName : track.album)
                            .font(.system(size: 10))
                            .foregroundColor(.gray.opacity(0.7))
                            .lineLimit(1)

                        Text(track.appName)
                            .font(.system(size: 8.5, weight: .bold))
                            .foregroundColor(themeColor(for: track.appName))
                            .padding(.horizontal, 6)
                            .padding(.vertical, 2)
                            .background(Capsule().fill(themeColor(for: track.appName).opacity(0.14)))
                    }

                    Spacer()

                    // Mini Live Waveform
                    MiniWaveformView(
                        isPlaying: track.isPlaying,
                        color: themeColor(for: track.appName)
                    )
                    .padding(.trailing, 4)
                }
                .contentShape(Rectangle())
                .onTapGesture {
                    media.openPlayingApp()
                }
                .help("Open \(track.appName)")

                // Middle Row: Interactive Progress Slider with Seeking
                VStack(spacing: 4) {
                    GeometryReader { geo in
                        let activeFraction: Double = isDragging
                            ? dragFraction
                            : track.progress

                        ZStack(alignment: .leading) {
                            Capsule()
                                .fill(Color.white.opacity(0.2))
                                .frame(height: 5)

                            Capsule()
                                .fill(themeColor(for: track.appName))
                                .frame(width: geo.size.width * CGFloat(activeFraction), height: 5)

                            // Thumb knob
                            Circle()
                                .fill(Color.white)
                                .frame(width: 10, height: 10)
                                .offset(x: max(0, min(geo.size.width - 10, (geo.size.width * CGFloat(activeFraction)) - 5)))
                                .shadow(color: .black.opacity(0.5), radius: 2)
                        }
                        .frame(height: 12)
                        .contentShape(Rectangle())
                        // Interactive tap & drag to seek
                        .gesture(
                            DragGesture(minimumDistance: 0)
                                .onChanged { gesture in
                                    guard track.hasSeekableTimeline else { return }
                                    isDragging = true
                                    let frac = min(1.0, max(0.0, Double(gesture.location.x / geo.size.width)))
                                    dragFraction = frac
                                }
                                .onEnded { gesture in
                                    guard track.hasSeekableTimeline else { return }
                                    let frac = min(1.0, max(0.0, Double(gesture.location.x / geo.size.width)))
                                    dragFraction = frac
                                    media.seek(to: frac * track.trackDuration)
                                    DispatchQueue.main.asyncAfter(deadline: .now() + 0.3) {
                                        isDragging = false
                                    }
                                }
                        )
                    }
                    .frame(height: 12)

                    HStack {
                        let currentSec = isDragging ? dragFraction * track.trackDuration : track.playerPosition
                        Text(formatTime(currentSec))
                            .font(.system(size: 9, weight: .medium, design: .monospaced))
                            .foregroundColor(.gray)

                        Spacer()

                        Text(track.hasSeekableTimeline ? formatTime(track.trackDuration) : "CANLI")
                            .font(.system(size: 9, weight: .medium, design: .monospaced))
                            .foregroundColor(.gray)
                    }
                }

                if let notice = media.controlNotice {
                    Label(notice, systemImage: "exclamationmark.triangle.fill")
                        .font(.system(size: 9, weight: .medium))
                        .foregroundColor(.orange)
                        .lineLimit(2)
                        .frame(maxWidth: .infinity, alignment: .leading)
                }

                // Bottom Row: Playback Controls
                HStack(spacing: 32) {
                    transportButton("backward.fill", label: "Önceki", action: media.previousTrack)

                    Button(action: media.togglePlayPause) {
                        Image(systemName: track.isPlaying ? "pause.circle.fill" : "play.circle.fill")
                            .font(.system(size: 34))
                            .foregroundColor(.white)
                    }
                    .buttonStyle(.plain)
                    .help(track.isPlaying ? "Duraklat" : "Oynat")

                    transportButton("forward.fill", label: "Sonraki", action: media.nextTrack)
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
            if appName == "YouTube" {
                Image(systemName: "play.rectangle.fill")
                    .font(.system(size: 24))
                    .foregroundColor(.red)
            } else if appName == "Spotify" {
                Image(systemName: "waveform.circle.fill")
                    .font(.system(size: 24))
                    .foregroundColor(.green)
            } else {
                Image(systemName: "music.note")
                    .font(.system(size: 24))
                    .foregroundColor(.pink)
            }
        }
    }

    private func themeColor(for appName: String) -> Color {
        if appName == "YouTube" {
            return .red
        } else if appName == "Spotify" {
            return .green
        } else {
            return .pink
        }
    }

    private func formatTime(_ seconds: Double) -> String {
        guard !seconds.isNaN && !seconds.isInfinite && seconds >= 0 else { return "0:00" }
        let total = Int(seconds)
        let m = total / 60
        let s = total % 60
        return String(format: "%d:%02d", m, s)
    }

    private func transportButton(_ symbol: String, label: String, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Image(systemName: symbol)
                .font(.system(size: 16))
                .foregroundColor(.white)
                .padding(10)
                .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .help(label)
        .accessibilityLabel(label)
    }
}
