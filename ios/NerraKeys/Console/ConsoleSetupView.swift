import SwiftUI

/// Account, then address, then PIN.
struct ConsoleSetupView: View {
    @Bindable var model: ConsoleModel
    @State private var showLogin = false
    @State private var manualID = ""
    @State private var address = ""
    @State private var pin = ""

    var body: some View {
        VStack(alignment: .leading, spacing: 16) {
            HStack {
                Text(title).font(.title2.weight(.semibold))
                Spacer()
                if !model.consoles.isEmpty { Button("Cancel") { model.cancelSetup() } }
            }
            content
            if let message = model.message {
                Text(message).font(.callout).foregroundStyle(.orange)
            }
            Spacer(minLength: 0)
        }
        .padding(32)
        .frame(maxWidth: 640)
        .disabled(model.busy)
        .overlay { if model.busy { ProgressView() } }
        .sheet(isPresented: $showLogin) { PSNLoginView { model.useAccount($0) } }
    }

    private var title: String {
        switch model.step {
        case .account: "Sign in to your PSN account"
        case .address: "Find your console"
        case .pin: "Pair this iPhone"
        case .done: ""
        }
    }

    @ViewBuilder private var content: some View {
        switch model.step {
        case .account:
            Text("Nerra Keys needs your PSN account ID to pair with your console. Your password is typed only into PSN's own page.")
                .foregroundStyle(.secondary)
            Button("Sign in to PSN") { showLogin = true }.buttonStyle(.borderedProminent)
            HStack {
                TextField("Or enter account ID (12 characters)", text: $manualID)
                    .textInputAutocapitalization(.never).autocorrectionDisabled()
                    .textFieldStyle(.roundedBorder)
                Button("Use") {
                    if let id = PSNAccountID(base64: manualID.trimmingCharacters(in: .whitespaces)) {
                        model.useAccount(id)
                    } else {
                        model.message = "That account ID isn't valid. It is 12 characters and ends with =."
                    }
                }
            }
        case .address:
            Text("On the console: Settings > Network > Connection Status > View Connection Status, then type the IPv4 address.")
                .foregroundStyle(.secondary)
            HStack {
                TextField("192.168.1.20", text: $address)
                    .keyboardType(.decimalPad).textFieldStyle(.roundedBorder)
                Button("Find") { Task { await model.submitAddress(address) } }.buttonStyle(.borderedProminent)
            }
        case .pin:
            Text("On the console: Settings > System > Remote Play > Link Device, then type the 8-digit PIN it shows.")
                .foregroundStyle(.secondary)
            HStack {
                TextField("1234 5678", text: $pin)
                    .keyboardType(.numberPad).textFieldStyle(.roundedBorder)
                Button("Pair") { Task { await model.submitPIN(pin) } }.buttonStyle(.borderedProminent)
            }
        case .done:
            EmptyView()
        }
    }
}
