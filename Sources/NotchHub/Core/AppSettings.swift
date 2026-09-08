import Foundation
import Combine

public enum NotchStyle: String, CaseIterable, Identifiable {
    case underNotch
    case hiddenInNotch
    case wings

    public var id: String { rawValue }

    public var title: String {
        switch self {
        case .underNotch:
            return "Çentik Altı Damla (Önerilen)"
        case .hiddenInNotch:
            return "Tamamen Çentiğe Sakla (Gizli Mod)"
        case .wings:
            return "İki Yana Kulaklar (Geniş)"
        }
    }

    public var symbolName: String {
        switch self {
        case .underNotch: return "drop.fill"
        case .hiddenInNotch: return "eye.slash.fill"
        case .wings: return "headphones"
        }
    }
}

public enum DisplayTarget: String, CaseIterable, Identifiable {
    case automatic
    case builtIn
    case pointer

    public var id: String { rawValue }

    public var title: String {
        switch self {
        case .automatic: return "macOS ana ekranı"
        case .builtIn: return "MacBook’un dahili ekranı"
        case .pointer: return "İmlecin bulunduğu ekran"
        }
    }
}

public final class AppSettings: ObservableObject {
    public static let shared = AppSettings()

    private enum Key {
        static let notchStyle = "notchStyle"
        static let displayTarget = "displayTarget"
        static let mediaControlsEnabled = "mediaControlsEnabled"
        static let volumeHUDEnabled = "volumeHUDEnabled"
        static let fileShelfEnabled = "fileShelfEnabled"
        static let persistShelf = "persistShelf"
    }

    @Published public var notchStyle: NotchStyle {
        didSet { defaults.set(notchStyle.rawValue, forKey: Key.notchStyle) }
    }

    @Published public var displayTarget: DisplayTarget {
        didSet { defaults.set(displayTarget.rawValue, forKey: Key.displayTarget) }
    }

    @Published public var mediaControlsEnabled: Bool {
        didSet { defaults.set(mediaControlsEnabled, forKey: Key.mediaControlsEnabled) }
    }

    @Published public var volumeHUDEnabled: Bool {
        didSet { defaults.set(volumeHUDEnabled, forKey: Key.volumeHUDEnabled) }
    }

    @Published public var fileShelfEnabled: Bool {
        didSet { defaults.set(fileShelfEnabled, forKey: Key.fileShelfEnabled) }
    }

    @Published public var persistShelf: Bool {
        didSet { defaults.set(persistShelf, forKey: Key.persistShelf) }
    }

    private let defaults: UserDefaults

    private init(defaults: UserDefaults = .standard) {
        self.defaults = defaults

        if let saved = defaults.string(forKey: Key.notchStyle),
           let style = NotchStyle(rawValue: saved) {
            self.notchStyle = style
        } else {
            self.notchStyle = .underNotch
        }

        if let saved = defaults.string(forKey: Key.displayTarget),
           let target = DisplayTarget(rawValue: saved) {
            self.displayTarget = target
        } else {
            self.displayTarget = .automatic
        }

        self.mediaControlsEnabled = defaults.object(forKey: Key.mediaControlsEnabled) as? Bool ?? true
        self.volumeHUDEnabled = defaults.object(forKey: Key.volumeHUDEnabled) as? Bool ?? true
        self.fileShelfEnabled = defaults.object(forKey: Key.fileShelfEnabled) as? Bool ?? true
        self.persistShelf = defaults.object(forKey: Key.persistShelf) as? Bool ?? true
    }

    public func restoreDefaults() {
        notchStyle = .underNotch
        displayTarget = .automatic
        mediaControlsEnabled = true
        volumeHUDEnabled = true
        fileShelfEnabled = true
        persistShelf = true
    }
}
