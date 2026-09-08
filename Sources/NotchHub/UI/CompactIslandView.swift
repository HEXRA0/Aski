import SwiftUI

public struct CompactIslandView: View {
    @ObservedObject var detector = NotchDetector.shared
    @ObservedObject var media = MediaManager.shared
    @ObservedObject var shelf = ShelfManager.shared
    @ObservedObject var settings = AppSettings.shared

    public init() {}

    public var body: some View {
        Group {
            switch settings.notchStyle {
            case .hiddenInNotch:
                // Tamamen Çentiğe Sakla: Kompakt modda çentik arkasında %100 gizli kalır
                Color.clear

            case .underNotch:
                // Çentik Altı Damla: 28 piksel aşağı sarkan şık çene
                underNotchView

            case .wings:
                // İki Yana Kulaklar: Sol kulakta albüm kapağı, sağ kulakta ritim dalgası
                wingsView
            }
        }
    }

    // MARK: - Under-Notch Chin (Sits safely below the menu bar)
    private var underNotchView: some View {
        VStack(spacing: 0) {
            if detector.hasPhysicalNotch {
                Color.clear
                    .frame(height: detector.notchHeight)
            }

            if settings.mediaControlsEnabled, media.isAnyMediaPlaying,
               let track = media.currentTrack, track.isPlaying, !track.title.isEmpty {
                HStack(spacing: 8) {
                    if let artData = track.artworkData, let nsImg = NSImage(data: artData) {
                        Image(nsImage: nsImg)
                            .resizable()
                            .scaledToFill()
                            .frame(width: 17, height: 17)
                            .clipShape(RoundedRectangle(cornerRadius: 4.5))
                    } else if let artUrl = track.artworkURL, let url = URL(string: artUrl) {
                        AsyncImage(url: url) { phase in
                            switch phase {
                            case .success(let image):
                                image.resizable().scaledToFill()
                            default:
                                fallbackIcon(appName: track.appName)
                            }
                        }
                        .frame(width: 17, height: 17)
                        .clipShape(RoundedRectangle(cornerRadius: 4.5))
                    } else {
                        fallbackIcon(appName: track.appName)
                    }

                    Text(track.title)
                        .font(.system(size: 11, weight: .semibold))
                        .foregroundColor(.white)
                        .lineLimit(1)
                        .truncationMode(.tail)

                    Spacer(minLength: 4)

                    MiniWaveformView(
                        isPlaying: track.isPlaying,
                        color: themeColor(for: track.appName)
                    )
                }
                .padding(.horizontal, 10)
                .frame(height: 28)
                .contentShape(Rectangle())
                .onTapGesture {
                    media.openPlayingApp()
                }
                .help("Open \(track.appName)")

            } else if settings.fileShelfEnabled, !shelf.items.isEmpty {
                HStack(spacing: 6) {
                    Image(systemName: "tray.fill")
                        .font(.system(size: 11))
                        .foregroundColor(.blue)

                    Text("\(shelf.items.count) file\(shelf.items.count > 1 ? "s" : "")")
                        .font(.system(size: 11, weight: .semibold))
                        .foregroundColor(.white)

                    Spacer()

                    Image(systemName: "arrow.down.circle.fill")
                        .font(.system(size: 12))
                        .foregroundColor(.blue)
                }
                .padding(.horizontal, 10)
                .frame(height: 28)

            } else {
                Spacer()
            }
        }
    }

    // MARK: - Wings View (Minimal ears peeking out from the notch)
    private var wingsView: some View {
        let notchGap = detector.hasPhysicalNotch ? detector.notchWidth + 12 : 20
        return HStack(spacing: 0) {
            if settings.mediaControlsEnabled, media.isAnyMediaPlaying,
               let track = media.currentTrack, track.isPlaying, !track.title.isEmpty {
                HStack {
                    if let artData = track.artworkData, let nsImg = NSImage(data: artData) {
                        Image(nsImage: nsImg)
                            .resizable()
                            .scaledToFill()
                            .frame(width: 18, height: 18)
                            .clipShape(RoundedRectangle(cornerRadius: 4.5))
                    } else if let artUrl = track.artworkURL, let url = URL(string: artUrl) {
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
                .frame(width: 32, alignment: .center)
                .padding(.leading, 6)
                .contentShape(Rectangle())
                .onTapGesture {
                    media.openPlayingApp()
                }
                .help("Open \(track.appName)")

                Spacer().frame(width: notchGap)

                HStack {
                    MiniWaveformView(
                        isPlaying: track.isPlaying,
                        color: themeColor(for: track.appName)
                    )
                }
                .frame(width: 32, alignment: .center)
                .padding(.trailing, 6)

            } else if settings.fileShelfEnabled, !shelf.items.isEmpty {
                HStack {
                    Image(systemName: "tray.full.fill")
                        .font(.system(size: 13, weight: .semibold))
                        .foregroundColor(.blue)
                }
                .frame(width: 32)
                .padding(.leading, 6)

                Spacer().frame(width: notchGap)

                Text("\(shelf.items.count)")
                    .font(.system(size: 11, weight: .bold, design: .rounded))
                    .foregroundColor(.white)
                    .frame(width: 32)
                    .padding(.trailing, 6)
            } else {
                Spacer()
            }
        }
    }

    private func fallbackIcon(appName: String) -> some View {
        Group {
            if appName == "YouTube" {
                Image(systemName: "play.rectangle.fill")
                    .font(.system(size: 13))
                    .foregroundColor(.red)
            } else if appName == "Spotify" {
                Image(systemName: "waveform.circle.fill")
                    .font(.system(size: 13))
                    .foregroundColor(.green)
            } else {
                Image(systemName: "music.note")
                    .font(.system(size: 13))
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
}
