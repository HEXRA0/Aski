import AppKit
import SwiftUI

public final class AppDelegate: NSObject, NSApplicationDelegate {
    private var statusItem: NSStatusItem?

    public func applicationDidFinishLaunching(_ notification: Notification) {
        // Launch Dynamic Island window
        IslandWindowController.shared.showWindow()

        // Setup unobtrusive menu bar status item
        setupStatusItem()
    }

    private func setupStatusItem() {
        statusItem = NSStatusBar.system.statusItem(withLength: NSStatusItem.variableLength)
        if let button = statusItem?.button {
            button.image = NSImage(systemSymbolName: "circle.circle.fill", accessibilityDescription: "NotchHub")
        }

        let menu = NSMenu()

        let titleItem = NSMenuItem(title: "NotchHub (Dynamic Island)", action: nil, keyEquivalent: "")
        titleItem.isEnabled = false
        menu.addItem(titleItem)

        menu.addItem(NSMenuItem.separator())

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
