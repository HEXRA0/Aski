import AppKit
import Combine
import QuickLookThumbnailing

public struct ShelfItem: Identifiable, Equatable {
    public let id: UUID
    public let url: URL
    public let name: String
    public var thumbnail: NSImage?
    public let icon: NSImage
    public let sizeString: String
    public let isImage: Bool

    public init(url: URL, thumbnail: NSImage? = nil) {
        self.id = UUID()
        self.url = url
        self.name = url.lastPathComponent
        self.icon = NSWorkspace.shared.icon(forFile: url.path)
        self.thumbnail = thumbnail

        let ext = url.pathExtension.lowercased()
        self.isImage = ["png", "jpg", "jpeg", "webp", "gif", "heic", "tiff", "svg", "icns"].contains(ext)

        // Calculate file size
        if let attrs = try? FileManager.default.attributesOfItem(atPath: url.path),
           let bytes = attrs[.size] as? Int64 {
            let bcf = ByteCountFormatter()
            bcf.allowedUnits = [.useAll]
            bcf.countStyle = .file
            self.sizeString = bcf.string(fromByteCount: bytes)
        } else {
            self.sizeString = ""
        }
    }
}

public final class ShelfManager: ObservableObject {
    public static let shared = ShelfManager()

    @Published public private(set) var items: [ShelfItem] = []
    @Published public private(set) var lastError: String?

    public let maximumItemCount = 30
    private let persistedPathsKey = "fileShelf.persistedPaths"

    private init() {
        restorePersistedItems()
    }

    public func addFiles(urls: [URL]) {
        dispatchPrecondition(condition: .onQueue(.main))
        lastError = nil

        for originalURL in urls {
            guard items.count < maximumItemCount else {
                lastError = "Raf en fazla \(maximumItemCount) öğe tutabilir."
                break
            }

            let url = originalURL.standardizedFileURL
            guard url.isFileURL, FileManager.default.fileExists(atPath: url.path) else {
                lastError = "Dosya artık mevcut değil: \(originalURL.lastPathComponent)"
                continue
            }

            if !items.contains(where: { $0.url.standardizedFileURL == url }) {
                // Always use a small thumbnail: loading full-size photos here blocked the UI
                // and kept every original in memory for a 52-point preview.
                let newItem = ShelfItem(url: url)
                items.append(newItem)
                generateThumbnail(for: newItem)
            }
        }
        persistItemsIfNeeded()
    }

    private func generateThumbnail(for item: ShelfItem) {
        let size = CGSize(width: 128, height: 128)
        let scale = NSScreen.main?.backingScaleFactor ?? 2.0
        let request = QLThumbnailGenerator.Request(
            fileAt: item.url,
            size: size,
            scale: scale,
            representationTypes: .thumbnail
        )

        QLThumbnailGenerator.shared.generateBestRepresentation(for: request) { [weak self] rep, error in
            guard let self = self, let cgImage = rep?.cgImage, error == nil else { return }
            // Keep the real aspect ratio; a fixed square size stretched portrait documents.
            let thumb = NSImage(
                cgImage: cgImage,
                size: NSSize(width: CGFloat(cgImage.width) / scale, height: CGFloat(cgImage.height) / scale)
            )

            DispatchQueue.main.async {
                if let idx = self.items.firstIndex(where: { $0.id == item.id }) {
                    var updated = self.items[idx]
                    updated.thumbnail = thumb
                    self.items[idx] = updated
                }
            }
        }
    }

    public func removeItem(id: UUID) {
        items.removeAll(where: { $0.id == id })
        persistItemsIfNeeded()
    }

    public func clearAll() {
        items.removeAll()
        persistItemsIfNeeded()
    }

    public func removeMissingItems() {
        items.removeAll { !FileManager.default.fileExists(atPath: $0.url.path) }
        persistItemsIfNeeded()
    }

    public func open(_ item: ShelfItem) {
        guard FileManager.default.fileExists(atPath: item.url.path) else {
            lastError = "Dosya artık mevcut değil: \(item.name)"
            removeItem(id: item.id)
            return
        }
        NSWorkspace.shared.open(item.url)
    }

    public func revealInFinder(_ item: ShelfItem) {
        NSWorkspace.shared.activateFileViewerSelecting([item.url])
    }

    public func copyPath(_ item: ShelfItem) {
        NSPasteboard.general.clearContents()
        NSPasteboard.general.setString(item.url.path, forType: .string)
    }

    public func handlePersistenceSettingChanged() {
        if AppSettings.shared.persistShelf {
            persistItemsIfNeeded()
        } else {
            UserDefaults.standard.removeObject(forKey: persistedPathsKey)
        }
    }

    private func restorePersistedItems() {
        guard AppSettings.shared.persistShelf,
              let paths = UserDefaults.standard.stringArray(forKey: persistedPathsKey) else { return }
        let urls = paths.map { URL(fileURLWithPath: $0) }
        DispatchQueue.main.async { [weak self] in
            self?.addFiles(urls: urls)
        }
    }

    private func persistItemsIfNeeded() {
        guard AppSettings.shared.persistShelf else { return }
        UserDefaults.standard.set(items.map(\.url.path), forKey: persistedPathsKey)
    }
}
