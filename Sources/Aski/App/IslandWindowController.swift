import AppKit
import SwiftUI

public final class IslandWindowController: NSObject {
    public static let shared = IslandWindowController()

    private var panel: NSPanel?
    private var hostingView: NSHostingView<IslandContainerView>?
    private var currentSize: CGSize = CGSize(width: 200, height: 34)

    private override init() {
        super.init()
    }

    public func showWindow() {
        if panel != nil {
            panel?.orderFrontRegardless()
            return
        }

        let detector = NotchDetector.shared
        detector.updateNotchGeometry()

        self.currentSize = CGSize(width: detector.notchWidth, height: detector.notchHeight)
        let initialFrame = detector.islandWindowFrame(width: currentSize.width, height: currentSize.height)

        let newPanel = NSPanel(
            contentRect: initialFrame,
            styleMask: [.borderless, .nonactivatingPanel],
            backing: .buffered,
            defer: false
        )

        newPanel.isOpaque = false
        newPanel.backgroundColor = .clear
        newPanel.hasShadow = false
        newPanel.isReleasedWhenClosed = false
        newPanel.becomesKeyOnlyIfNeeded = true
        newPanel.acceptsMouseMovedEvents = true
        newPanel.level = .statusBar + 2
        newPanel.collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary, .stationary, .ignoresCycle]
        newPanel.isMovable = false
        newPanel.isMovableByWindowBackground = false
        newPanel.hidesOnDeactivate = false
        newPanel.titleVisibility = .hidden
        newPanel.titlebarAppearsTransparent = true

        let container = IslandContainerView { [weak self] newSize in
            self?.updateWindowSize(newSize: newSize)
        }

        let host = NSHostingView(rootView: container)
        host.frame = NSRect(origin: .zero, size: initialFrame.size)
        host.autoresizingMask = [.width, .height]

        newPanel.contentView = host
        self.hostingView = host
        self.panel = newPanel

        newPanel.orderFrontRegardless()

        // Re-center if display layout changes
        NotificationCenter.default.addObserver(
            self,
            selector: #selector(handleScreenChanged),
            name: NSApplication.didChangeScreenParametersNotification,
            object: nil
        )

        // Ensure window stays visible above all apps when user switches focus or spaces
        NSWorkspace.shared.notificationCenter.addObserver(
            self,
            selector: #selector(handleWorkspaceActivity),
            name: NSWorkspace.didActivateApplicationNotification,
            object: nil
        )
        NSWorkspace.shared.notificationCenter.addObserver(
            self,
            selector: #selector(handleWorkspaceActivity),
            name: NSWorkspace.activeSpaceDidChangeNotification,
            object: nil
        )
    }

    public func updateWindowSize(newSize: CGSize) {
        DispatchQueue.main.async { [weak self] in
            guard let self = self, let panel = self.panel else { return }
            let detector = NotchDetector.shared
            let maximumWidth = max(160, detector.screenFrame.width - 24)
            let safeSize = CGSize(
                width: min(maximumWidth, max(1, newSize.width)),
                height: max(1, newSize.height)
            )
            self.currentSize = safeSize
            let targetFrame = detector.islandWindowFrame(width: safeSize.width, height: safeSize.height)

            // Animate panel frame smoothly
            NSAnimationContext.runAnimationGroup { context in
                context.duration = 0.28
                context.timingFunction = CAMediaTimingFunction(name: .easeInEaseOut)
                panel.animator().setFrame(targetFrame, display: true)
            }
            panel.orderFrontRegardless()
        }
    }

    public func reposition() {
        updateWindowSize(newSize: currentSize)
    }

    @objc private func handleScreenChanged() {
        DispatchQueue.main.async { [weak self] in
            guard let self = self else { return }
            NotchDetector.shared.updateNotchGeometry()
            self.updateWindowSize(newSize: self.currentSize)
        }
    }

    @objc private func handleWorkspaceActivity() {
        DispatchQueue.main.async { [weak self] in
            self?.panel?.orderFrontRegardless()
        }
    }
}
