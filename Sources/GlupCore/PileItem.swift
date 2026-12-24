import Foundation

/// One file of the pile, kept by reference.
public struct FileRef: Codable, Identifiable, Equatable, Sendable {
    public let id: UUID
    public var bookmark: Data
    /// Path when it entered, for display name and dedupe.
    public let path: String

    public init(id: UUID = UUID(), bookmark: Data, path: String) {
        self.id = id
        self.bookmark = bookmark
        self.path = path
    }

    public var displayName: String { (path as NSString).lastPathComponent }
}

/// What entered the pile in one go; takes one slot.
public struct PileItem: Codable, Identifiable, Equatable, Sendable {
    public enum Kind: Codable, Equatable, Sendable {
        case files([FileRef])                     // never empty
        case text(String)
        case image(fileName: String)              // PNG in PileStore.imagesDirectory
    }

    public let id: UUID
    public var kind: Kind
    /// Came in by itself from the screenshots folder.
    public var isScreenshot = false

    public init(id: UUID = UUID(), kind: Kind) {
        self.id = id
        self.kind = kind
    }

    /// Piles saved by earlier versions lack the mark.
    public init(from decoder: any Decoder) throws {
        let values = try decoder.container(keyedBy: CodingKeys.self)
        id = try values.decode(UUID.self, forKey: .id)
        kind = try values.decode(Kind.self, forKey: .kind)
        isScreenshot = try values.decodeIfPresent(Bool.self, forKey: .isScreenshot) ?? false
    }

    /// Empty for text and images.
    public var files: [FileRef] {
        if case .files(let files) = kind { files } else { [] }
    }

    public var isGroup: Bool { files.count > 1 }

    public var displayName: String {
        switch kind {
        case .files(let files): files.count == 1 ? files[0].displayName : String(localized: "\(files.count) files")
        case .text(let text): String(text.prefix(40))
        case .image: String(localized: "Image")
        }
    }
}
