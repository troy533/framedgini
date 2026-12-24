import SwiftUI

/// Center aim reticle shown during scan phase.
struct CenterAimReticle: View {
    var body: some View {
        ZStack {
            Circle()
                .stroke(Theme.yellow, lineWidth: 2)
                .frame(width: 60, height: 60)
            Circle()
                .fill(Theme.yellow)
                .frame(width: 6, height: 6)
        }
    }
}
