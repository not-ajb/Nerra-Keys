import SwiftUI

struct RootView: View {
    var body: some View {
        ZStack {
            Color.black.ignoresSafeArea()
            VStack(spacing: 8) {
                Text(AppInfo.displayName)
                    .font(.largeTitle.weight(.semibold))
                Text(AppInfo.version)
                    .font(.footnote.monospacedDigit())
                    .opacity(0.6)
            }
            .foregroundStyle(.white)
        }
        .statusBarHidden(true)
    }
}
