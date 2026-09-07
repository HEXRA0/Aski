import AppKit
import SwiftUI

public final class AppDelegate: NSObject, NSApplicationDelegate {
    private var statusItem: NSStatusItem?

    public func applicationDidFinishLaunching(_ notification: Notification) {
        // Launch Dynamic Island window
        IslandWindowController.shared.showWindow()

        // Explicitly start media polling on main thread
        MediaManager.shared.startPolling()

        // Setup unobtrusive menu bar status item
        setupStatusItem()
    }

    private func setupStatusItem() {
        statusItem = NSStatusBar.system.statusItem(withLength: NSStatusItem.variableLength)
        if let button = statusItem?.button {
            button.image = NSImage(systemSymbolName: "circle.circle.fill", accessibilityDescription: "NotchHub")
        }

        updateMenu()
    }

    private func updateMenu() {
        let menu = NSMenu()

        let titleItem = NSMenuItem(title: "NotchHub (Dynamic Island)", action: nil, keyEquivalent: "")
        titleItem.isEnabled = false
        menu.addItem(titleItem)

        menu.addItem(NSMenuItem.separator())

        // MARK: - Notch Style Settings
        let styleHeader = NSMenuItem(title: "Görünüm Stili:", action: nil, keyEquivalent: "")
        styleHeader.isEnabled = false
        menu.addItem(styleHeader)

        let currentStyle = AppSettings.shared.notchStyle

        let underNotchItem = NSMenuItem(title: "  💧 Çentik Altı Damla (Önerilen)", action: #selector(selectUnderNotch), keyEquivalent: "")
        underNotchItem.target = self
        underNotchItem.state = (currentStyle == .underNotch) ? .on : .off
        menu.addItem(underNotchItem)

        let hiddenItem = NSMenuItem(title: "  🙈 Tamamen Çentiğe Sakla (Gizli Mod)", action: #selector(selectHidden), keyEquivalent: "")
        hiddenItem.target = self
        hiddenItem.state = (currentStyle == .hiddenInNotch) ? .on : .off
        menu.addItem(hiddenItem)

        let wingsItem = NSMenuItem(title: "  🎧 İki Yana Kulaklar (iOS Stili)", action: #selector(selectWings), keyEquivalent: "")
        wingsItem.target = self
        wingsItem.state = (currentStyle == .wings) ? .on : .off
        menu.addItem(wingsItem)

        menu.addItem(NSMenuItem.separator())

        // MARK: - Testing Shortcuts
        let testMediaItem = NSMenuItem(title: "🎵 Simüle Et: Müzik Çalıyor", action: #selector(simulateMusic), keyEquivalent: "1")
        testMediaItem.target = self
        menu.addItem(testMediaItem)

        let testVolumeItem = NSMenuItem(title: "🔊 Simüle Et: Ses Değişimi", action: #selector(simulateVolume), keyEquivalent: "2")
        testVolumeItem.target = self
        menu.addItem(testVolumeItem)

        menu.addItem(NSMenuItem.separator())

        let quitItem = NSMenuItem(title: "Quit NotchHub", action: #selector(quitApp), keyEquivalent: "q")
        quitItem.target = self
        menu.addItem(quitItem)

        statusItem?.menu = menu
    }

    @objc private func selectUnderNotch() {
        AppSettings.shared.notchStyle = .underNotch
        updateMenu()
    }

    @objc private func selectHidden() {
        AppSettings.shared.notchStyle = .hiddenInNotch
        updateMenu()
    }

    @objc private func selectWings() {
        AppSettings.shared.notchStyle = .wings
        updateMenu()
    }

    @objc private func simulateMusic() {
        MediaManager.shared.pollNowPlaying()
    }

    @objc private func simulateVolume() {
        AudioHUDObserver.shared.onVolumeChanged?(0.75)
    }

    @objc private func quitApp() {
        NSApplication.shared.terminate(nil)
    }
}
