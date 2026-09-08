import SwiftUI
import UniformTypeIdentifiers

public struct IslandContainerView: View {
    @ObservedObject private var detector = NotchDetector.shared
    @ObservedObject private var media = MediaManager.shared
    @ObservedObject private var shelf = ShelfManager.shared
    @ObservedObject private var settings = AppSettings.shared

    @State private var mode: IslandMode = .compact
    @State private var isHovered = false
    @State private var isDropTargeted = false
    @State private var hudDismissWorkItem: DispatchWorkItem?
    @State private var hoverExitWorkItem: DispatchWorkItem?

    let onSizeChanged: (CGSize) -> Void

    public init(onSizeChanged: @escaping (CGSize) -> Void) {
        self.onSizeChanged = onSizeChanged
    }

    private var targetSize: CGSize {
        CGSize(width: targetWidth, height: targetHeight)
    }

    private var targetWidth: CGFloat {
        switch mode {
        case .compact:
            switch settings.notchStyle {
            case .hiddenInNotch, .underNotch:
                return detector.notchWidth
            case .wings:
                let notchGap = detector.hasPhysicalNotch ? detector.notchWidth + 12 : 20
                return hasCompactContent ? 32 + notchGap + 32 + 12 : detector.notchWidth
            }
        case .expandedMedia:
            return 370
        case .volumeHUD:
            return 270
        case .fileShelf:
            return 380
        }
    }

    private var targetHeight: CGFloat {
        let notchPadding = detector.hasPhysicalNotch ? detector.notchHeight : 0
        switch mode {
        case .compact:
            switch settings.notchStyle {
            case .hiddenInNotch:
                return detector.notchHeight
            case .underNotch:
                return hasCompactContent ? notchPadding + 30 : detector.notchHeight
            case .wings:
                return detector.notchHeight + 2
            }
        case .expandedMedia:
            return notchPadding + (media.controlNotice == nil ? 188 : 214)
        case .volumeHUD:
            return notchPadding + 50
        case .fileShelf:
            return notchPadding + 148
        }
    }

    private var hasCompactContent: Bool {
        (settings.mediaControlsEnabled && media.isAnyMediaPlaying)
            || (settings.fileShelfEnabled && !shelf.items.isEmpty)
    }

    private var targetCornerRadius: CGFloat {
        mode == .compact ? 14 : 24
    }

    public var body: some View {
        ZStack(alignment: .top) {
            RoundedRectangle(cornerRadius: targetCornerRadius, style: .continuous)
                .fill(Color.black)
                .overlay(
                    RoundedRectangle(cornerRadius: targetCornerRadius, style: .continuous)
                        .stroke(isDropTargeted ? Color.blue.opacity(0.9) : Color.white.opacity(0.12), lineWidth: isDropTargeted ? 1.5 : 0.8)
                )
                .shadow(
                    color: Color.black.opacity(mode == .compact && settings.notchStyle == .hiddenInNotch ? 0 : (mode == .compact ? 0.25 : 0.6)),
                    radius: mode == .compact ? 4 : 16,
                    y: mode == .compact ? 2 : 8
                )

            Group {
                switch mode {
                case .compact:
                    CompactIslandView()
                        .frame(maxWidth: .infinity, maxHeight: .infinity)
                case .expandedMedia:
                    ExpandedMediaView()
                case .volumeHUD(let state):
                    VolumeHUDView(state: state)
                        .padding(.top, detector.hasPhysicalNotch ? detector.notchHeight : 0)
                case .fileShelf:
                    FileShelfView {
                        shelf.clearAll()
                        collapse()
                    }
                }
            }
            .transition(.opacity.combined(with: .scale(scale: 0.97, anchor: .top)))
        }
        .frame(width: targetWidth, height: targetHeight)
        .contentShape(Rectangle())
        .accessibilityElement(children: .contain)
        .onHover(perform: handleHover)
        .onDrop(of: [.fileURL], isTargeted: $isDropTargeted, perform: handleDroppedFiles)
        .onChange(of: isDropTargeted) { _, targeted in
            if targeted, settings.fileShelfEnabled {
                hoverExitWorkItem?.cancel()
                setMode(.fileShelf)
            } else if !targeted, mode == .fileShelf, !isHovered, shelf.items.isEmpty {
                scheduleCollapse(after: 0.6)
            }
        }
        .onAppear {
            setupVolumeHUDListener()
            onSizeChanged(targetSize)
        }
        .onDisappear {
            hudDismissWorkItem?.cancel()
            hoverExitWorkItem?.cancel()
            AudioHUDObserver.shared.onVolumeChanged = nil
        }
        .onChange(of: targetSize) { _, size in
            onSizeChanged(size)
        }
        .onChange(of: settings.fileShelfEnabled) { _, enabled in
            if !enabled, mode == .fileShelf { moveToAvailableContentOrCollapse() }
        }
        .onChange(of: settings.mediaControlsEnabled) { _, enabled in
            if !enabled, mode == .expandedMedia { moveToAvailableContentOrCollapse() }
        }
        .onChange(of: media.isAnyMediaPlaying) { _, isPlaying in
            if !isPlaying, mode == .expandedMedia {
                moveToAvailableContentOrCollapse()
            } else if isPlaying, isHovered, mode == .compact {
                moveToAvailableContentOrCollapse()
            }
        }
        .onChange(of: shelf.items.isEmpty) { _, isEmpty in
            if isEmpty, mode == .fileShelf, !isDropTargeted {
                moveToAvailableContentOrCollapse()
            } else if !isEmpty, isHovered, mode == .compact {
                moveToAvailableContentOrCollapse()
            }
        }
    }

    private func handleHover(_ hovering: Bool) {
        isHovered = hovering
        if hovering {
            hoverExitWorkItem?.cancel()
            guard mode == .compact, let expandedMode = preferredExpandedMode() else { return }
            setMode(expandedMode)
        } else if mode != .compact && !isDropTargeted {
            scheduleCollapse(after: 0.55)
        }
    }

    private func preferredExpandedMode() -> IslandMode? {
        IslandPresentationPolicy.preferredExpandedMode(
            mediaControlsEnabled: settings.mediaControlsEnabled,
            isMediaPlaying: media.isAnyMediaPlaying,
            fileShelfEnabled: settings.fileShelfEnabled,
            hasShelfItems: !shelf.items.isEmpty
        )
    }

    private func moveToAvailableContentOrCollapse() {
        if isHovered, let expandedMode = preferredExpandedMode() {
            setMode(expandedMode)
        } else {
            collapse()
        }
    }

    private func setMode(_ newMode: IslandMode) {
        withAnimation(.spring(response: 0.34, dampingFraction: 0.8)) {
            mode = newMode
        }
    }

    private func collapse() {
        setMode(.compact)
    }

    private func scheduleCollapse(after delay: TimeInterval) {
        hoverExitWorkItem?.cancel()
        let work = DispatchWorkItem {
            guard !isHovered, !isDropTargeted else { return }
            collapse()
        }
        hoverExitWorkItem = work
        DispatchQueue.main.asyncAfter(deadline: .now() + delay, execute: work)
    }

    private func setupVolumeHUDListener() {
        AudioHUDObserver.shared.onVolumeChanged = { state in
            guard settings.volumeHUDEnabled else { return }
            hudDismissWorkItem?.cancel()
            setMode(.volumeHUD(state: state))

            let work = DispatchWorkItem {
                setMode(isHovered ? (preferredExpandedMode() ?? .compact) : .compact)
            }
            hudDismissWorkItem = work
            DispatchQueue.main.asyncAfter(deadline: .now() + 1.8, execute: work)
        }
    }

    private func handleDroppedFiles(providers: [NSItemProvider]) -> Bool {
        guard settings.fileShelfEnabled else { return false }

        let collector = LockedURLCollector()
        let group = DispatchGroup()

        for provider in providers where provider.hasItemConformingToTypeIdentifier(UTType.fileURL.identifier) {
            group.enter()
            provider.loadItem(forTypeIdentifier: UTType.fileURL.identifier, options: nil) { item, _ in
                defer { group.leave() }
                if let data = item as? Data, let url = URL(dataRepresentation: data, relativeTo: nil) {
                    collector.append(url)
                } else if let url = item as? URL {
                    collector.append(url)
                } else if let url = item as? NSURL {
                    collector.append(url as URL)
                }
            }
        }

        group.notify(queue: .main) {
            shelf.addFiles(urls: collector.values)
            setMode(.fileShelf)
        }
        return true
    }
}

private final class LockedURLCollector: @unchecked Sendable {
    private let lock = NSLock()
    private var urls: [URL] = []

    func append(_ url: URL) {
        lock.lock()
        urls.append(url)
        lock.unlock()
    }

    var values: [URL] {
        lock.lock()
        defer { lock.unlock() }
        return urls
    }
}
