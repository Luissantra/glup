import CoreGraphics

/// Sizes and distances, in points, that the user can change in Settings. The initial values are the factory ones.
public struct Metrics: Equatable, Sendable {
    /// How much the notch at rest outgrows the physical one.
    public var restWidth: CGFloat = 0
    public var restHeight: CGFloat = 0
    /// Of the open capsule, tiles included; 1 is the factory size.
    public var scale: CGFloat = 1
    /// Tiles that fit in the open capsule without scrolling.
    public var visibleTiles: CGFloat = 5
    /// Distance from the notch at which a drag starts pulling it.
    public var pullReach: CGFloat = 500
    /// How far below the top edge of the screen a drag opens the hole.
    public var catchHeight: CGFloat = 80
    /// Distance at which the notch starts leaning toward the bare cursor.
    public var leanReach: CGFloat = 140
    /// How far around the notch the cursor opens the pile.
    public var hoverMargin: CGFloat = 0
    /// How far from the capsule the cursor closes it.
    public var closeMargin: CGFloat = 0

    public init() {}

    /// One of the values, as Settings shows and stores it.
    public struct Field: Identifiable, Sendable {
        public let key: String
        public let title: String
        public let path: WritableKeyPath<Metrics, CGFloat> & Sendable
        public let range: ClosedRange<Double>
        public let step: Double
        public var id: String { key }
        public var initial: Double { Metrics()[keyPath: path] }
    }

    public static let rest = [
        Field(key: "restWidth", title: String(localized: "Extra width"), path: \.restWidth, range: 0...120, step: 2),
        Field(key: "restHeight", title: String(localized: "Extra height"), path: \.restHeight, range: 0...24, step: 1),
    ]
    public static let open = [
        Field(key: "openScale", title: String(localized: "Size"), path: \.scale, range: 0.8...1.5, step: 0.05),
        Field(key: "visibleTiles", title: String(localized: "Visible thumbnails"), path: \.visibleTiles, range: 3...8, step: 1),
    ]
    public static let distances = [
        Field(key: "pullReach", title: String(localized: "Stretch toward what you drag"), path: \.pullReach, range: 100...1000, step: 10),
        Field(key: "catchHeight", title: String(localized: "Open to receive it"), path: \.catchHeight, range: 40...200, step: 5),
        Field(key: "leanReach", title: String(localized: "Lean toward the pointer"), path: \.leanReach, range: 40...400, step: 10),
        Field(key: "hoverMargin", title: String(localized: "Margin to open on hover"), path: \.hoverMargin, range: 0...60, step: 2),
        Field(key: "closeMargin", title: String(localized: "Margin before closing"), path: \.closeMargin, range: 0...80, step: 2),
    ]
    public static let fields = rest + open + distances

    /// Reads each field with `stored`, by its key. What is missing keeps its factory value; what is out of range is
    /// brought into it.
    public init(stored: (String) -> Double?) {
        for field in Self.fields {
            guard let value = stored(field.key), !value.isNaN else { continue }
            self[keyPath: field.path] = min(max(value, field.range.lowerBound), field.range.upperBound)
        }
    }
}
