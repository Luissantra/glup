import SwiftUI
import WormholeCore

/// A setting: its key in `UserDefaults` and its factory value, shared by the views that bind it and the code that reads it.
struct Pref<Value: Sendable>: Sendable {
    let key: String
    let initial: Value

    var value: Value { UserDefaults.standard.object(forKey: key) as? Value ?? initial }
}

extension Pref<Bool> {
    static let showMenuBarIcon = Pref(key: "showMenuBarIcon", initial: true)
    /// Appear only on the screen with a notch, if there is one.
    static let notchScreenOnly = Pref(key: "notchScreenOnly", initial: false)
    static let hoverOpens = Pref(key: "hoverOpens", initial: true)
    static let leansTowardCursor = Pref(key: "leansTowardCursor", initial: true)
    static let shakeToDrop = Pref(key: "shakeToDrop", initial: true)
    /// What is dropped in the hole by the cursor is seen falling in.
    static let holeSwallows = Pref(key: "holeSwallows", initial: true)
    /// The drop a shake opens is black, as the notch, instead of white.
    static let blackDrop = Pref(key: "blackDrop", initial: false)
    /// What is taken out or copied stays in the pile.
    static let keepsTaken = Pref(key: "keepsTaken", initial: false)
    static let showsCounter = Pref(key: "showsCounter", initial: true)
}

extension Pref<Double> {
    /// How long the cursor rests on the notch before it opens, in seconds.
    static let hoverDelay = Pref(key: "hoverDelay", initial: 0.15)
    static let glowIntensity = Pref(key: "glowIntensity", initial: 1)
}

extension Pref<Int> {
    static let capacity = Pref(key: "capacity", initial: 5)
    static let capacities = [5, 10, 20]
    /// A `ShakeDetector.Sensitivity`.
    static let shakeSensitivity = Pref(key: "shakeSensitivity", initial: ShakeDetector.Sensitivity.normal.rawValue)
}

extension AppStorage {
    init(_ pref: Pref<Bool>) where Value == Bool { self.init(wrappedValue: pref.initial, pref.key) }
    init(_ pref: Pref<Double>) where Value == Double { self.init(wrappedValue: pref.initial, pref.key) }
    init(_ pref: Pref<Int>) where Value == Int { self.init(wrappedValue: pref.initial, pref.key) }
}
