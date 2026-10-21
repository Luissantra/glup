import Foundation

public struct PileItem: Codable, Identifiable, Equatable, Sendable {
    public enum Kind: Codable, Equatable, Sendable {
        case file(bookmark: Data, path: String)   // path = path at creation, for display name and dedupe
        case text(String)
        case image(fileName: String)              // PNG in PileStore.imagesDirectory
    }

    public let id: UUID
    public var kind: Kind

    public init(id: UUID = UUID(), kind: Kind) {
        self.id = id
        self.kind = kind
    }

    public var displayName: String {
        switch kind {
        case .file(_, let path): (path as NSString).lastPathComponent
        case .text(let text): String(text.prefix(40))
        case .image: "Imagen"
        }
    }
}
