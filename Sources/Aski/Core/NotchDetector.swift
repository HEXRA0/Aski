import AppKit
import Combine

public final class NotchDetector: ObservableObject {
    public static let shared = NotchDetector()

    @Published public private(set) var hasPhysicalNotch: Bool = false
    @Published public private(set) var notchWidth: CGFloat = 200.0
    @Published public private(set) var notchHeight: CGFloat = 34.0
    @Published public private(set) var screenFrame: NSRect = .zero
    @Published public private(set) var screenName: String = ""

    private init() {
        updateNotchGeometry()
        NotificationCenter.default.addObserver(
            self,
            selector: #selector(handleScreenChange),
            name: NSApplication.didChangeScreenParametersNotification,
            object: nil
        )
    }

    @objc private func handleScreenChange() {
        DispatchQueue.main.async { [weak self] in
            self?.updateNotchGeometry()
        }
    }

    public func updateNotchGeometry() {
        guard let screen = selectedScreen() else { return }
        self.screenFrame = screen.frame
        self.screenName = screen.localizedName

        if let topLeft = screen.auxiliaryTopLeftArea,
           let topRight = screen.auxiliaryTopRightArea,
           topRight.minX > topLeft.maxX,
           screen.safeAreaInsets.top > 0 {
            self.hasPhysicalNotch = true
            self.notchWidth = topRight.minX - topLeft.maxX
            self.notchHeight = max(32.0, screen.safeAreaInsets.top)
        } else {
            // Screen without physical notch (M1 MacBook Air or external monitor)
            self.hasPhysicalNotch = false
            self.notchWidth = 160.0
            self.notchHeight = 32.0
        }
    }

    /// Calculates the origin and frame for the Island window at the top of the main screen
    public func islandWindowFrame(width: CGFloat, height: CGFloat) -> NSRect {
        let screenRect: NSRect
        if screenFrame != .zero {
            screenRect = screenFrame
        } else if let screen = selectedScreen() {
            screenRect = screen.frame
        } else {
            return NSRect(x: 0, y: 0, width: width, height: height)
        }
        let x = screenRect.origin.x + (screenRect.width - width) / 2.0
        // Window is positioned flush with the top edge of the screen
        let y = screenRect.origin.y + screenRect.height - height

        return NSRect(x: x, y: y, width: width, height: height)
    }

    private func selectedScreen() -> NSScreen? {
        let screens = NSScreen.screens
        guard !screens.isEmpty else { return NSScreen.main }

        switch AppSettings.shared.displayTarget {
        case .automatic:
            // NSScreen.main is the focused screen; the primary display is always first.
            return screens.first
        case .builtIn:
            return screens.first(where: { $0.safeAreaInsets.top > 0 }) ?? NSScreen.main ?? screens.first
        case .pointer:
            let pointer = NSEvent.mouseLocation
            return screens.first(where: { NSMouseInRect(pointer, $0.frame, false) }) ?? NSScreen.main ?? screens.first
        }
    }
}
