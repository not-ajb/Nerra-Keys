import SwiftUI

struct RootView: View {
    @State private var model = ConsoleModel()

    var body: some View {
        ZStack {
            Color.black.ignoresSafeArea()
            if model.step == .done && !model.consoles.isEmpty {
                ConsoleHomeView(model: model)
            } else {
                ConsoleSetupView(model: model)
            }
        }
        .foregroundStyle(.white)
        .preferredColorScheme(.dark)
        .statusBarHidden(true)
    }
}
