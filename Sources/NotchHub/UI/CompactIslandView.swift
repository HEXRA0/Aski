import SwiftUI

public struct CompactIslandView: View {
    @ObservedObject var detector = NotchDetector.shared
    @ObservedObject var media = MediaManager.shared
    @ObservedObject var shelf = ShelfManager.shared

    public init() {}

    // Minimalist wings: only tiny icon on the left, equalizer on the right
    private var wingWidth: CGFloat {
        return 32
    }

    private var notchGapWidth: CGFloat {
        if detector.hasPhysicalNotch {
            return detector.notchWidth + 12
        } else {
            return 20
        }
    }

    public var body: some View {
        HStack(spacing: 0) {
            if let track = media.currentTrack, !track.title.isEmpty {
                // MARK: - Left Wing: ONLY Album Art / App Icon
                HStack {
                    if let artUrl = track.artworkURL, let url = URL(string: artUrl) {
                        AsyncImage(url: url) { phase in
                            switch phase {
                            case .success(let image):
                                image.resizable().scaledToFill()
                            default:
                                fallbackIcon(appName: track.appName)
                            }
                        }
                        .frame(width: 18, height: 18)
                        .clipShape(RoundedRectangle(cornerRadius: 4.5))
                    } else {
                        fallbackIcon(appName: track.appName)
                    }
                }
                .frame(width: wingWidth, alignment: .center)
                .padding(.leading, 6)

                // MARK: - Center Gap: Sits directly under the physical notch
                Spacer()
                    .frame(width: notchGapWidth)

                // MARK: - Right Wing: ONLY Mini Waveform Equalizer
                HStack {
                    MiniWaveformView(
                        isPlaying: track.isPlaying,
                        color: track.appName == "Spotify" ? .green : .pink
                    )
                }
                .frame(width: wingWidth, alignment: .center)
                .padding(.trailing, 6)

            } else if !shelf.items.isEmpty {
                // Shelf files indicator in compact mode
                HStack {
                    Image(systemName: "tray.fill")
                        .font(.system(size: 11))
                        .foregroundColor(.blue)
                }
                .frame(width: wingWidth, alignment: .center)
                .padding(.leading, 6)

                Spacer()
                    .frame(width: notchGapWidth)

                HStack {
                    Text("\(shelf.items.count)")
                        .font(.system(size: 11, weight: .bold, design: .rounded))
                        .foregroundColor(.blue)
                }
                .frame(width: wingWidth, alignment: .center)
                .padding(.trailing, 6)

            } else {
                // Idle state: perfectly matches physical notch
                Spacer()
            }
        }
    }

    private func fallbackIcon(appName: String) -> some View {
        Image(systemName: appName == "Spotify" ? "waveform.circle.fill" : "music.note")
            .font(.system(size: 13))
            .foregroundColor(appName == "Spotify" ? .green : .pink)
    }
}
