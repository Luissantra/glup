import Testing
@testable import WormholeCore

struct WormholeStateTests {
    struct Transition: Sendable, CustomTestStringConvertible {
        let from: WormholeState
        let event: WormholeEvent
        let to: WormholeState
        var testDescription: String { "\(from) + \(event) -> \(to)" }
    }

    static let transitions: [Transition] = [
        .init(from: .dormant, event: .dragBegan, to: .attentive),
        .init(from: .openPick, event: .dragBegan, to: .attentive),
        .init(from: .attentive, event: .dragEnteredNotch, to: .openDrop),
        .init(from: .openDrop, event: .dragExitedNotch, to: .attentive),
        .init(from: .attentive, event: .dragEnded, to: .dormant),
        .init(from: .openDrop, event: .dragEnded, to: .dormant),
        .init(from: .dormant, event: .hoverDwelled, to: .openPick),
        .init(from: .dormant, event: .hotKey, to: .openPick),
        .init(from: .openPick, event: .hotKey, to: .dormant),
        .init(from: .openPick, event: .close, to: .dormant),
        .init(from: .openPick, event: .pointerLeft, to: .dormant),
        .init(from: .openPick, event: .dragOutBegan, to: .draggingOut),
        .init(from: .draggingOut, event: .dragOutEnded, to: .dormant),
        .init(from: .attentive, event: .dragShaken, to: .openWide),
        .init(from: .openWide, event: .dragShaken, to: .attentive),
        .init(from: .openWide, event: .dragExitedNotch, to: .openWide),
        .init(from: .openWide, event: .dragEnded, to: .dormant),
        .init(from: .attentive, event: .dragEnteredHole, to: .overHole),
        .init(from: .overHole, event: .dragExitedHole, to: .attentive),
        .init(from: .overHole, event: .dragShaken, to: .attentive),
        .init(from: .overHole, event: .dragEnded, to: .dormant),
        .init(from: .overHole, event: .close, to: .dormant),
        .init(from: .dormant, event: .dragEnteredHole, to: .dormant),
        .init(from: .attentive, event: .close, to: .dormant),
        .init(from: .openDrop, event: .close, to: .dormant),
    ]

    @Test(arguments: transitions)
    func table(_ t: Transition) {
        #expect(reduce(t.from, t.event) == t.to)
    }

    @Test func ownDragOutIgnoresGlobalDragBegan() {
        #expect(reduce(.draggingOut, .dragBegan) == .draggingOut)
    }

    @Test func pointerLeftDuringDragOutDoesNotClose() {
        #expect(reduce(.draggingOut, .pointerLeft) == .draggingOut)
    }

    @Test func hoverWhileDropOpenIgnored() {
        #expect(reduce(.openDrop, .hoverDwelled) == .openDrop)
    }
}
