/// In `openWide` a shaken drag lands in the wormhole wherever it is released.
public enum WormholeState: Equatable, Sendable { case dormant, attentive, openDrop, openWide, openPick, draggingOut }

public enum WormholeEvent: Sendable {
    case dragBegan, dragEnteredNotch, dragExitedNotch, dragShaken, dragEnded
    case hoverDwelled, hotKey, close, pointerLeft
    case dragOutBegan, dragOutEnded
}

public func reduce(_ state: WormholeState, _ event: WormholeEvent) -> WormholeState {
    switch (state, event) {
    case (.dormant, .dragBegan), (.openPick, .dragBegan): .attentive
    case (.attentive, .dragEnteredNotch): .openDrop
    case (.openDrop, .dragExitedNotch): .attentive
    case (.attentive, .dragShaken): .openWide
    case (.openWide, .dragShaken): .attentive
    case (.attentive, .dragEnded), (.openDrop, .dragEnded), (.openWide, .dragEnded): .dormant
    case (.dormant, .hoverDwelled), (.dormant, .hotKey): .openPick
    case (.openPick, .hotKey), (.openPick, .close), (.openPick, .pointerLeft): .dormant
    case (.openPick, .dragOutBegan): .draggingOut
    case (.draggingOut, .dragOutEnded): .dormant
    case (.attentive, .close), (.openDrop, .close), (.openWide, .close): .dormant
    default: state
    }
}
