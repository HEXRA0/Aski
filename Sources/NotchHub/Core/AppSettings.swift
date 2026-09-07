import Foundation
import Combine

public enum NotchStyle: String, CaseIterable, Identifiable {
    case underNotch = "underNotch"         // Çentik Altı Damla (Menüleri kapatmaz, 28pt sarkar)
    case hiddenInNotch = "hiddenInNotch"   // Tamamen Çentiğe Sakla (Kompaktken tamamen gizli)
    case wings = "wings"                   // İki Yana Kulaklar (iOS Stili)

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
}

public final class AppSettings: ObservableObject {
    public static let shared = AppSettings()

    @Published public var notchStyle: NotchStyle {
        didSet {
            UserDefaults.standard.set(notchStyle.rawValue, forKey: "notchStyle")
        }
    }

    private init() {
        if let saved = UserDefaults.standard.string(forKey: "notchStyle"),
           let style = NotchStyle(rawValue: saved) {
            self.notchStyle = style
        } else {
            self.notchStyle = .underNotch
        }
    }
}
