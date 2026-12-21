import SwiftUI

/// Saved consoles with their status, Wake, Remove, and Stream (Phase 1c).
struct ConsoleHomeView: View {
    @Bindable var model: ConsoleModel

    var body: some View {
        VStack(alignment: .leading, spacing: 16) {
            HStack {
                Text(AppInfo.displayName).font(.title2.weight(.semibold))
                Text(AppInfo.version).font(.footnote.monospacedDigit()).opacity(0.6)
                Spacer()
                Button("Refresh") { Task { await model.refresh() } }
                Button("Add console") { model.addConsole() }
            }
            ForEach(model.consoles, id: \.hostID) { console in
                row(console)
            }
            if let message = model.message {
                Text(message).font(.callout).foregroundStyle(.orange)
            }
            Spacer(minLength: 0)
        }
        .padding(32)
        .task { await model.refresh() }
    }

    private func row(_ console: RegisteredConsole) -> some View {
        let status = model.status[console.hostID]
        return HStack(spacing: 16) {
            VStack(alignment: .leading) {
                Text(console.nickname.isEmpty ? "Console" : console.nickname).font(.headline)
                Text(console.address.ipv4).font(.caption.monospacedDigit()).opacity(0.6)
            }
            Spacer()
            Text(label(status)).foregroundStyle(color(status))
            if case .standby = status {
                Button("Wake") { Task { await model.wake(console) } }.disabled(model.busy)
            }
            VStack(spacing: 2) {
                Button("Stream") {}.buttonStyle(.borderedProminent).disabled(true)
                Text("Coming next").font(.caption2).opacity(0.6)
            }
            Button(role: .destructive) { model.remove(console) } label: { Image(systemName: "trash") }
        }
        .padding()
        .background(.white.opacity(0.06), in: .rect(cornerRadius: 12))
    }

    private func label(_ s: ConsoleStatus?) -> String {
        switch s {
        case .ready: "Ready"
        case .standby: "Asleep"
        case .notFound: "Offline"
        case nil: "Checking…"
        }
    }

    private func color(_ s: ConsoleStatus?) -> Color {
        switch s {
        case .ready: .green
        case .standby: .yellow
        default: .secondary
        }
    }
}
