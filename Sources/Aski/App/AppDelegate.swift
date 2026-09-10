import AppKit
import Combine
import SwiftUI

public final class AppDelegate: NSObject, NSApplicationDelegate, NSMenuDelegate {
    private var statusItem: NSStatusItem?
    private var statusMenu: NSMenu?
    private var displayTrackingTimer: Timer?
    private var cancellables = Set<AnyCancellable>()

    public func applicationDidFinishLaunching(_ notification: Notification) {
        NSApplication.shared.setActivationPolicy(.accessory)
        setupStatusItem()
        setupSettingsObservers()

        IslandWindowController.shared.showWindow()
        applyMediaSetting(AppSettings.shared.mediaControlsEnabled)
        applyVolumeHUDSetting(AppSettings.shared.volumeHUDEnabled)
        applyDisplaySetting(AppSettings.shared.displayTarget)
    }

    public func applicationWillTerminate(_ notification: Notification) {
        MediaManager.shared.stopPolling(clearTrack: false)
        AudioHUDObserver.shared.stop()
        displayTrackingTimer?.invalidate()
    }

    private func setupStatusItem() {
        let item = NSStatusBar.system.statusItem(withLength: NSStatusItem.variableLength)
        if let button = item.button {
            button.image = NSImage(systemSymbolName: "capsule.fill", accessibilityDescription: "Askı")
            button.toolTip = "Askı"
        }
        statusItem = item
        let menu = NSMenu(title: "Askı")
        menu.delegate = self
        statusMenu = menu
        item.menu = menu
        populateMenu(menu)
    }

    public func menuNeedsUpdate(_ menu: NSMenu) {
        populateMenu(menu)
    }

    private func populateMenu(_ menu: NSMenu) {
        let settings = AppSettings.shared
        menu.removeAllItems()
        menu.autoenablesItems = false

        let titleItem = NSMenuItem(title: "Askı", action: nil, keyEquivalent: "")
        titleItem.isEnabled = false
        menu.addItem(titleItem)
        menu.addItem(.separator())

        menu.addItem(header("ÖZELLİKLER"))
        menu.addItem(toggleItem("Medya denetimleri", state: settings.mediaControlsEnabled, action: #selector(toggleMediaControls)))
        menu.addItem(toggleItem("Ses düzeyi göstergesi", state: settings.volumeHUDEnabled, action: #selector(toggleVolumeHUD)))
        menu.addItem(toggleItem("Dosya rafı", state: settings.fileShelfEnabled, action: #selector(toggleFileShelf)))
        menu.addItem(toggleItem("Dosya rafını yeniden açılışta koru", state: settings.persistShelf, action: #selector(toggleShelfPersistence)))

        menu.addItem(.separator())
        let styleMenu = NSMenu(title: "Görünüm")
        for style in NotchStyle.allCases {
            let item = NSMenuItem(title: style.title, action: #selector(selectNotchStyle(_:)), keyEquivalent: "")
            item.target = self
            item.representedObject = style.rawValue
            item.state = settings.notchStyle == style ? .on : .off
            item.isEnabled = true
            styleMenu.addItem(item)
        }
        let styleParent = NSMenuItem(title: "Görünüm", action: nil, keyEquivalent: "")
        styleParent.submenu = styleMenu
        styleParent.isEnabled = true
        menu.addItem(styleParent)

        let displayMenu = NSMenu(title: "Adanın gösterileceği ekran")
        for target in DisplayTarget.allCases {
            let item = NSMenuItem(title: target.title, action: #selector(selectDisplayTarget(_:)), keyEquivalent: "")
            item.target = self
            item.representedObject = target.rawValue
            item.state = settings.displayTarget == target ? .on : .off
            item.isEnabled = true
            displayMenu.addItem(item)
        }
        let displayParent = NSMenuItem(title: "Ada konumu: \(NotchDetector.shared.screenName)", action: nil, keyEquivalent: "")
        displayParent.submenu = displayMenu
        displayParent.isEnabled = true
        menu.addItem(displayParent)

        menu.addItem(toggleItem("Girişte başlat", state: LaunchAtLoginManager.shared.isEnabled, action: #selector(toggleLaunchAtLogin)))

        menu.addItem(.separator())
        menu.addItem(actionItem("Şimdi çalıyor bilgisini yenile", action: #selector(refreshMedia), key: "r"))
        menu.addItem(actionItem("YouTube denetimini etkinleştir (gerekli)…", action: #selector(showYouTubeSetup)))

        let clearShelf = actionItem("Dosya rafını temizle", action: #selector(clearShelf))
        clearShelf.isEnabled = !ShelfManager.shared.items.isEmpty
        menu.addItem(clearShelf)

        menu.addItem(.separator())
        menu.addItem(actionItem("GitHub sayfasını aç", action: #selector(openProjectPage)))
        menu.addItem(actionItem("Varsayılan ayarlara dön", action: #selector(restoreDefaults)))
        menu.addItem(actionItem("Askı’dan Çık", action: #selector(quitApp), key: "q"))

    }

    private func header(_ title: String) -> NSMenuItem {
        let item = NSMenuItem(title: title, action: nil, keyEquivalent: "")
        item.isEnabled = false
        return item
    }

    private func actionItem(_ title: String, action: Selector, key: String = "") -> NSMenuItem {
        let item = NSMenuItem(title: title, action: action, keyEquivalent: key)
        item.target = self
        item.isEnabled = true
        return item
    }

    private func toggleItem(_ title: String, state: Bool, action: Selector) -> NSMenuItem {
        let item = actionItem(title, action: action)
        item.state = state ? .on : .off
        return item
    }

    private func setupSettingsObservers() {
        AppSettings.shared.$displayTarget
            .dropFirst()
            .sink { [weak self] target in self?.applyDisplaySetting(target) }
            .store(in: &cancellables)

        AppSettings.shared.$mediaControlsEnabled
            .dropFirst()
            .sink { [weak self] enabled in self?.applyMediaSetting(enabled) }
            .store(in: &cancellables)

        AppSettings.shared.$volumeHUDEnabled
            .dropFirst()
            .sink { [weak self] enabled in self?.applyVolumeHUDSetting(enabled) }
            .store(in: &cancellables)

        AppSettings.shared.$persistShelf
            .dropFirst()
            .sink { _ in ShelfManager.shared.handlePersistenceSettingChanged() }
            .store(in: &cancellables)
    }

    private func applyMediaSetting(_ enabled: Bool) {
        if enabled {
            MediaManager.shared.startPolling()
        } else {
            MediaManager.shared.stopPolling()
        }
    }

    private func applyVolumeHUDSetting(_ enabled: Bool) {
        if enabled {
            AudioHUDObserver.shared.start()
        } else {
            AudioHUDObserver.shared.stop()
        }
    }

    private func applyDisplaySetting(_ target: DisplayTarget) {
        displayTrackingTimer?.invalidate()
        displayTrackingTimer = nil
        NotchDetector.shared.updateNotchGeometry()
        IslandWindowController.shared.reposition()

        guard target == .pointer else { return }
        let timer = Timer(timeInterval: 0.75, repeats: true) { _ in
            let previousFrame = NotchDetector.shared.screenFrame
            NotchDetector.shared.updateNotchGeometry()
            if NotchDetector.shared.screenFrame != previousFrame {
                IslandWindowController.shared.reposition()
            }
        }
        RunLoop.main.add(timer, forMode: .common)
        displayTrackingTimer = timer
    }

    @objc private func selectNotchStyle(_ sender: NSMenuItem) {
        guard let rawValue = sender.representedObject as? String,
              let style = NotchStyle(rawValue: rawValue) else { return }
        AppSettings.shared.notchStyle = style
    }

    @objc private func selectDisplayTarget(_ sender: NSMenuItem) {
        guard let rawValue = sender.representedObject as? String,
              let target = DisplayTarget(rawValue: rawValue) else { return }
        AppSettings.shared.displayTarget = target
    }

    @objc private func toggleMediaControls() {
        AppSettings.shared.mediaControlsEnabled.toggle()
    }

    @objc private func toggleVolumeHUD() {
        AppSettings.shared.volumeHUDEnabled.toggle()
    }

    @objc private func toggleFileShelf() {
        AppSettings.shared.fileShelfEnabled.toggle()
    }

    @objc private func toggleShelfPersistence() {
        AppSettings.shared.persistShelf.toggle()
    }

    @objc private func toggleLaunchAtLogin() {
        let manager = LaunchAtLoginManager.shared
        manager.setEnabled(!manager.isEnabled)
    }

    @objc private func refreshMedia() {
        MediaManager.shared.pollNowPlaying()
    }

    @objc private func showYouTubeSetup() {
        NSApplication.shared.activate(ignoringOtherApps: true)
        let alert = NSAlert()
        alert.messageText = "Chrome’da YouTube denetimini etkinleştir"
        alert.informativeText = "Fiziksel medya tuşları güvenilir donanım girdisidir; uygulamaların ürettiği benzer olayları macOS engelleyebilir. Askı düğmeleri için Chrome menüsünden Görünüm → Geliştirici → Apple Events'ten JavaScript'e izin ver seçeneğini bir kez aç."
        alert.alertStyle = .informational
        alert.addButton(withTitle: "Tamam")
        alert.runModal()
    }

    @objc private func clearShelf() {
        ShelfManager.shared.clearAll()
    }

    @objc private func openProjectPage() {
        guard let projectURL = URL(string: "https://github.com/HEXRA0/Aski") else { return }
        NSWorkspace.shared.open(projectURL)
    }

    @objc private func restoreDefaults() {
        AppSettings.shared.restoreDefaults()
    }

    @objc private func quitApp() {
        NSApplication.shared.terminate(nil)
    }
}
