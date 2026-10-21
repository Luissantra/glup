import AppKit
import QuickLookThumbnailing
import SwiftUI
import WormholeCore

/// One pile item in the open capsule: 56 pt thumbnail, name below, × on hover.
struct ItemTile: View {
    static let side: CGFloat = 56

    let item: PileItem
    /// File to thumbnail: the resolved file or the stored PNG; nil for text and missing files.
    let url: URL?
    let isSelected: Bool
    let isMissing: Bool
    let onDiscard: () -> Void

    @State private var thumbnail: NSImage?
    @State private var isHovering = false
    @Environment(\.displayScale) private var displayScale

    var body: some View {
        VStack(spacing: 4) {
            preview
                .frame(width: Self.side, height: Self.side)
                .clipShape(RoundedRectangle(cornerRadius: 8))
                .overlay {
                    if isSelected { RoundedRectangle(cornerRadius: 8).stroke(.white.opacity(0.85), lineWidth: 1) }
                }
                .overlay(alignment: .topTrailing) {
                    if isHovering {
                        Button(action: onDiscard) {
                            Image(systemName: "xmark.circle.fill")
                                .symbolRenderingMode(.palette)
                                .foregroundStyle(.white.opacity(0.85), .black)
                        }
                        .buttonStyle(.plain)
                        .offset(x: 6, y: -6)
                    }
                }
            Text(isMissing ? "No encontrado" : item.displayName)
                .font(.caption2)
                .lineLimit(1)
                .minimumScaleFactor(isMissing ? 0.8 : 1)  // "No encontrado" fits whole; names truncate
                .truncationMode(.middle)
                .frame(width: Self.side + 8)
        }
        .foregroundStyle(.white.opacity(0.85))
        .opacity(isMissing ? 0.35 : 1)
        .onHover { isHovering = $0 }
        .task(id: url) {
            thumbnail = nil
            if let url { thumbnail = await Self.thumbnail(for: url, scale: displayScale) }
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(item.displayName)
        .accessibilityValue(isMissing ? "No encontrado" : "")
        .accessibilityAddTraits(isSelected ? .isSelected : [])
        .accessibilityAction(named: "Descartar", onDiscard)
    }

    @ViewBuilder private var preview: some View {
        if let thumbnail {
            Image(nsImage: thumbnail).resizable().scaledToFit()
        } else {
            Image(systemName: placeholderSymbol)
                .font(.system(size: 24))
                .frame(maxWidth: .infinity, maxHeight: .infinity)
                .background(.white.opacity(0.08))
        }
    }

    private var placeholderSymbol: String {
        switch item.kind {
        case .file: "doc"
        case .image: "photo"
        case .text: "text.alignleft"
        }
    }

    private static func thumbnail(for url: URL, scale: CGFloat) async -> NSImage? {
        // Needed for bookmarked files; a no-op returning false for the app's own stored PNGs.
        let scoped = url.startAccessingSecurityScopedResource()
        defer { if scoped { url.stopAccessingSecurityScopedResource() } }
        let request = QLThumbnailGenerator.Request(fileAt: url, size: CGSize(width: side, height: side),
                                                   scale: scale, representationTypes: .all)
        return try? await QLThumbnailGenerator.shared.generateBestRepresentation(for: request).nsImage
    }
}
