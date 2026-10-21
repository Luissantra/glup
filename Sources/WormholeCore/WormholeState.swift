public enum WormholeState: Equatable, Sendable { case dormant, attentive, openDrop, openPick, draggingOut }

public enum WormholeEvent: Sendable {
    case dragBegan, dragEnteredNotch, dragExitedNotch, dragEnded
    case hoverDwelled, hotKey, close, pointerLeft
    case dragOutBegan, dragOutEnded
}

public func reduce(_ state: WormholeState, _ event: WormholeEvent) -> WormholeState {
    switch (state, event) {
    case (.dormant, .dragBegan), (.openPick, .dragBegan): .attentive
    case (.attentive, .dragEnteredNotch): .openDrop
    case (.openDrop, .dragExitedNotch): .attentive
    case (.attentive, .dragEnded), (.openDrop, .dragEnded): .dormant
    case (.dormant, .hoverDwelled), (.dormant, .hotKey): .openPick
    case (.openPick, .hotKey), (.openPick, .close), (.openPick, .pointerLeft): .dormant
    case (.openPick, .dragOutBegan): .draggingOut
    case (.draggingOut, .dragOutEnded): .dormant
    case (.attentive, .close), (.openDrop, .close): .dormant
    default: state
    }
}
