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

    private init() {}

    public func addFiles(urls: [URL]) {
        for url in urls {
            if !items.contains(where: { $0.url == url }) {
                var newItem = ShelfItem(url: url)

                // 1. Direct image loading for instantaneous preview
                if newItem.isImage, let directImg = NSImage(contentsOf: url) {
                    newItem.thumbnail = directImg
                    items.append(newItem)
                } else {
                    items.append(newItem)
                    // 2. Asynchronous QuickLook thumbnail generator for PDFs, Videos, Documents
                    generateThumbnail(for: newItem)
                }
            }
        }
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
            let thumb = NSImage(cgImage: cgImage, size: size)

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
    }

    public func clearAll() {
        items.removeAll()
    }
}
