import SwiftUI

public struct FileShelfView: View {
    @ObservedObject var detector = NotchDetector.shared
    @ObservedObject var shelf = ShelfManager.shared
    let onClear: () -> Void

    @State private var hoveredItemId: UUID?

    public var body: some View {
        VStack(spacing: 10) {
            // Header Row: Title, Item Count, Clear Button
            HStack {
                Image(systemName: "tray.and.arrow.down.fill")
                    .foregroundColor(.blue)
                    .font(.system(size: 13, weight: .semibold))

                Text("Dosya Rafı")
                    .font(.system(size: 12, weight: .bold))
                    .foregroundColor(.white)

                Text("(\(shelf.items.count))")
                    .font(.system(size: 11, weight: .medium))
                    .foregroundColor(.gray)

                Spacer()

                if !shelf.items.isEmpty {
                    Button(action: onClear) {
                        Text("Tümünü Temizle")
                            .font(.system(size: 10, weight: .semibold))
                            .foregroundColor(.red.opacity(0.85))
                            .padding(.horizontal, 6)
                            .padding(.vertical, 2)
                            .background(Capsule().fill(Color.red.opacity(0.15)))
                    }
                    .buttonStyle(.plain)
                }
            }

            // Body: Empty Placeholder or File Preview Cards
            if shelf.items.isEmpty {
                VStack(spacing: 6) {
                    Image(systemName: "arrow.down.doc.fill")
                        .font(.system(size: 22))
                        .foregroundColor(.gray.opacity(0.7))
                    Text("Dosyaları geçici olarak tutmak için buraya bırak")
                        .font(.system(size: 11, weight: .medium))
                        .foregroundColor(.gray)
                }
                .frame(maxWidth: .infinity)
                .padding(.vertical, 12)
            } else {
                ScrollView(.horizontal, showsIndicators: false) {
                    HStack(spacing: 12) {
                        ForEach(shelf.items) { item in
                            VStack(spacing: 4) {
                                ZStack(alignment: .topTrailing) {
                                    // High-resolution Thumbnail / Preview Box
                                    Group {
                                        if let thumb = item.thumbnail {
                                            Image(nsImage: thumb)
                                                .resizable()
                                                .scaledToFill()
                                        } else {
                                            ZStack {
                                                Color.white.opacity(0.08)
                                                Image(nsImage: item.icon)
                                                    .resizable()
                                                    .frame(width: 32, height: 32)
                                            }
                                        }
                                    }
                                    .frame(width: 52, height: 52)
                                    .clipShape(RoundedRectangle(cornerRadius: 10))
                                    .overlay(
                                        RoundedRectangle(cornerRadius: 10)
                                            .stroke(Color.white.opacity(0.2), lineWidth: 0.8)
                                    )
                                    .shadow(color: .black.opacity(0.3), radius: 3, y: 1)

                                    // Remove Single Item Button on Hover
                                    if hoveredItemId == item.id {
                                        Button(action: {
                                            shelf.removeItem(id: item.id)
                                        }) {
                                            Image(systemName: "xmark.circle.fill")
                                                .font(.system(size: 14))
                                                .foregroundColor(.white)
                                                .background(Circle().fill(Color.black.opacity(0.8)))
                                        }
                                        .buttonStyle(.plain)
                                        .offset(x: 4, y: -4)
                                    }
                                }
                                .onHover { isHov in
                                    hoveredItemId = isHov ? item.id : nil
                                }

                                // File Name
                                Text(item.name)
                                    .font(.system(size: 9, weight: .medium))
                                    .foregroundColor(.white)
                                    .lineLimit(1)
                                    .truncationMode(.middle)
                                    .frame(width: 56)

                                // File Size
                                if !item.sizeString.isEmpty {
                                    Text(item.sizeString)
                                        .font(.system(size: 8, design: .monospaced))
                                        .foregroundColor(.gray)
                                }
                            }
                            // Allows dragging the file out to Finder, Mail, Discord, etc.
                            .onDrag {
                                NSItemProvider(object: item.url as NSURL)
                            }
                            .onTapGesture(count: 2) {
                                shelf.open(item)
                            }
                            .contextMenu {
                                Button("Aç") { shelf.open(item) }
                                Button("Finder’da Göster") { shelf.revealInFinder(item) }
                                Button("Yolu Kopyala") { shelf.copyPath(item) }
                                Divider()
                                Button("Raftan Kaldır", role: .destructive) {
                                    shelf.removeItem(id: item.id)
                                }
                            }
                            .help("Çift tıklayarak aç; sürükleyerek başka uygulamaya taşı")
                        }
                    }
                    .padding(.horizontal, 4)
                    .padding(.vertical, 2)
                }
            }

            if let error = shelf.lastError {
                Text(error)
                    .font(.system(size: 9, weight: .medium))
                    .foregroundColor(.orange)
                    .lineLimit(1)
                    .frame(maxWidth: .infinity, alignment: .leading)
            }
        }
        .padding(.horizontal, 16)
        .padding(.top, detector.hasPhysicalNotch ? detector.notchHeight + 8 : 12)
        .padding(.bottom, 12)
    }
}
