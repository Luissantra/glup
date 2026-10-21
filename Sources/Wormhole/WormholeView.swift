import SwiftUI
import WormholeCore

/// Placeholder: a black shape that is the notch size when dormant and `openSize` when open. Real visuals come later.
struct WormholeView: View {
    let controller: AppController
    let screenIndex: Int
    let info: ScreenInfo

    var body: some View {
        let state = controller.activeScreen == screenIndex ? controller.state : .dormant
        let size = state == .dormant ? NotchGeometry.notchRect(info).size : NotchGeometry.openSize
        Rectangle()
            .fill(.black)
            .frame(width: size.width, height: size.height)
            // Dormant shows nothing: over a physical notch black is invisible; the virtual notch stays hidden.
            .opacity(state == .dormant && !NotchGeometry.hasPhysicalNotch(info) ? 0 : 1)
            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .top)
    }
}
