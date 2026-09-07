import SwiftUI
import UniformTypeIdentifiers

public struct IslandContainerView: View {
    @ObservedObject var detector = NotchDetector.shared
    @ObservedObject var media = MediaManager.shared
    @ObservedObject var shelf = ShelfManager.shared
    @ObservedObject var settings = AppSettings.shared

    @State private var mode: IslandMode = .compact
    @State private var isHovered: Bool = false
    @State private var isDropTargeted: Bool = false
    @State private var hudDismissWorkItem: DispatchWorkItem?
    @State private var hoverExitWorkItem: DispatchWorkItem?

    let onSizeChanged: (CGSize) -> Void

    public init(onSizeChanged: @escaping (CGSize) -> Void) {
        self.onSizeChanged = onSizeChanged
    }

    // Dynamic Island Dimensions
    private var targetWidth: CGFloat {
        switch mode {
        case .compact:
            switch settings.notchStyle {
            case .hiddenInNotch:
                // Tamamen çentik arkasına gizlenir
                return detector.notchWidth

            case .underNotch:
                // Çentik genişliğinde kalır, aşağı sarkar
                return detector.notchWidth

            case .wings:
                // İki yana minik kulaklar açar
                let notchGap = detector.hasPhysicalNotch ? detector.notchWidth + 12 : 20
                if media.currentTrack != nil || !shelf.items.isEmpty {
                    return 32 + notchGap + 32 + 12
                } else {
                    return detector.notchWidth
                }
            }

        case .expandedMedia:
            return 350
        case .volumeHUD:
            return 210
        case .fileShelf:
            return 340
        }
    }

    private var targetHeight: CGFloat {
        let notchPad = detector.hasPhysicalNotch ? detector.notchHeight : 0
        switch mode {
        case .compact:
            switch settings.notchStyle {
            case .hiddenInNotch:
                // Asla çentikten aşağı taşmaz, tamamen çentik arkasında gizlenir
                return detector.notchHeight

            case .underNotch:
                if media.currentTrack != nil || !shelf.items.isEmpty {
                    return notchPad + 28
                } else {
                    return detector.notchHeight
                }

            case .wings:
                return detector.notchHeight + 2
            }

        case .expandedMedia:
            return notchPad + 180
        case .volumeHUD:
            return notchPad + 44
        case .fileShelf:
            return notchPad + 130
        }
    }

    private var targetCornerRadius: CGFloat {
        switch mode {
        case .compact:
            return 14
        default:
            return 24
        }
    }

    public var body: some View {
        ZStack(alignment: .top) {
            // OLED Deep Black Pill Container
            RoundedRectangle(cornerRadius: targetCornerRadius, style: .continuous)
                .fill(Color.black)
                .overlay(
                    RoundedRectangle(cornerRadius: targetCornerRadius, style: .continuous)
                        .stroke(Color.white.opacity(0.12), lineWidth: 0.8)
                )
                .shadow(
                    color: Color.black.opacity(mode == .compact ? (settings.notchStyle == .hiddenInNotch ? 0 : 0.25) : 0.6),
                    radius: mode == .compact ? 4 : 16,
                    y: mode == .compact ? 2 : 8
                )

            // Content inside the Dynamic Island
            Group {
                switch mode {
                case .compact:
                    CompactIslandView()
                        .frame(maxWidth: .infinity, maxHeight: .infinity)
                case .expandedMedia:
                    ExpandedMediaView()
                case .volumeHUD(let level):
                    VolumeHUDView(volume: level)
                        .padding(.top, detector.hasPhysicalNotch ? detector.notchHeight : 0)
                case .fileShelf:
                    FileShelfView {
                        shelf.clearAll()
                        withAnimation(.spring(response: 0.35, dampingFraction: 0.75)) {
                            mode = .compact
                        }
                    }
                }
            }
            .transition(.opacity.combined(with: .scale(scale: 0.96)))
        }
        .frame(width: targetWidth, height: targetHeight)
        .contentShape(Rectangle())

        // MARK: - Cursor Hover & Auto-Retract
        .onHover { hovering in
            isHovered = hovering
            if hovering {
                hoverExitWorkItem?.cancel()
                if mode == .compact {
                    withAnimation(.spring(response: 0.35, dampingFraction: 0.75)) {
                        if !shelf.items.isEmpty {
                            mode = .fileShelf
                        } else if media.currentTrack != nil {
                            mode = .expandedMedia
                        }
                    }
                }
            } else {
                // When cursor leaves the island, shrink back to compact!
                let work = DispatchWorkItem {
                    if mode == .expandedMedia || mode == .fileShelf {
                        withAnimation(.spring(response: 0.35, dampingFraction: 0.75)) {
                            mode = .compact
                        }
                    }
                }
                hoverExitWorkItem = work
                DispatchQueue.main.asyncAfter(deadline: .now() + 0.5, execute: work)
            }
        }

        // MARK: - Drag & Drop Handling
        .onDrop(of: [.fileURL], isTargeted: $isDropTargeted) { providers in
            handleDroppedFiles(providers: providers)
            return true
        }
        .onChange(of: isDropTargeted) { _, targeted in
            if targeted {
                hoverExitWorkItem?.cancel()
                withAnimation(.spring(response: 0.35, dampingFraction: 0.75)) {
                    mode = .fileShelf
                }
            } else {
                // Dragged away without dropping: shrink back if not hovering
                let work = DispatchWorkItem {
                    if mode == .fileShelf && !isHovered {
                        withAnimation(.spring(response: 0.35, dampingFraction: 0.75)) {
                            mode = .compact
                        }
                    }
                }
                hoverExitWorkItem = work
                DispatchQueue.main.asyncAfter(deadline: .now() + 0.6, execute: work)
            }
        }

        // MARK: - System Volume Listener
        .onAppear {
            setupVolumeHUDListener()
            onSizeChanged(CGSize(width: targetWidth, height: targetHeight))
        }
        .onChange(of: targetWidth) { _, _ in
            onSizeChanged(CGSize(width: targetWidth, height: targetHeight))
        }
        .onChange(of: targetHeight) { _, _ in
            onSizeChanged(CGSize(width: targetWidth, height: targetHeight))
        }
        .onChange(of: media.currentTrack) { _, _ in
            onSizeChanged(CGSize(width: targetWidth, height: targetHeight))
        }
        .onChange(of: settings.notchStyle) { _, _ in
            withAnimation(.spring(response: 0.35, dampingFraction: 0.75)) {
                onSizeChanged(CGSize(width: targetWidth, height: targetHeight))
            }
        }
    }

    private func setupVolumeHUDListener() {
        AudioHUDObserver.shared.onVolumeChanged = { newVolume in
            hudDismissWorkItem?.cancel()
            withAnimation(.spring(response: 0.32, dampingFraction: 0.78)) {
                mode = .volumeHUD(level: newVolume)
            }

            let work = DispatchWorkItem {
                withAnimation(.spring(response: 0.35, dampingFraction: 0.75)) {
                    mode = .compact
                }
            }
            hudDismissWorkItem = work
            DispatchQueue.main.asyncAfter(deadline: .now() + 1.8, execute: work)
        }
    }

    private func handleDroppedFiles(providers: [NSItemProvider]) {
        var urls: [URL] = []
        let group = DispatchGroup()

        for provider in providers {
            group.enter()
            provider.loadItem(forTypeIdentifier: UTType.fileURL.identifier, options: nil) { item, _ in
                defer { group.leave() }
                if let data = item as? Data, let url = URL(dataRepresentation: data, relativeTo: nil) {
                    urls.append(url)
                } else if let url = item as? URL {
                    urls.append(url)
                }
            }
        }

        group.notify(queue: .main) {
            shelf.addFiles(urls: urls)
            withAnimation(.spring(response: 0.35, dampingFraction: 0.75)) {
                mode = .fileShelf
            }
        }
    }
}
