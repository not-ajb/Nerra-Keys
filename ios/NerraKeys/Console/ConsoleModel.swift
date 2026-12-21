import Foundation
import Observation

enum SetupStep: Equatable, Sendable { case account, address, pin, done }

/// Drives setup (account, address, PIN) and the saved-console list.
@Observable @MainActor
final class ConsoleModel {
    struct Services: Sendable {
        var probe: @Sendable (ConsoleAddress) async -> ConsoleStatus
        var register: @Sendable (ConsoleAddress, PSNAccountID, PairingPIN) async -> Result<RegisteredConsole, RegistrationError>
        var wake: @Sendable (RegisteredConsole) async -> Bool
        var load: @Sendable () -> [RegisteredConsole]
        var save: @Sendable (RegisteredConsole) throws -> Void
        var remove: @Sendable (String) throws -> Void

        static let live: Services = {
            let store = ConsoleStore()
            return Services(
                probe: { await ConsoleProbe.status(of: $0) },
                register: { await ConsoleRegistration.register(address: $0, accountID: $1, pin: $2) },
                wake: { await ConsoleProbe.wake($0) },
                load: { store.load() },
                save: { try store.save($0) },
                remove: { try store.remove(hostID: $0) })
        }()
    }

    static let badAddressMessage = "Enter the console's IPv4 address, like 192.168.1.20."
    static let badPINMessage = "Enter the 8-digit PIN the console shows."
    static let pairingFailedMessage = "Pairing failed. Check the PIN and that the console still shows it."

    var step: SetupStep
    var consoles: [RegisteredConsole]
    var status: [String: ConsoleStatus] = [:]
    var message: String?
    var busy = false
    private(set) var accountID: PSNAccountID?
    private(set) var pendingAddress: ConsoleAddress?
    private let services: Services

    init(services: Services = .live) {
        self.services = services
        let saved = services.load()
        consoles = saved
        step = saved.isEmpty ? .account : .done
        accountID = saved.first?.accountID
    }

    func useAccount(_ id: PSNAccountID) {
        accountID = id
        message = nil
        step = .address
    }

    func addConsole() {
        message = nil
        step = accountID == nil ? .account : .address
    }

    func cancelSetup() {
        message = nil
        if !consoles.isEmpty { step = .done }
    }

    func submitAddress(_ text: String) async {
        guard let address = ConsoleAddress(text) else { message = Self.badAddressMessage; return }
        busy = true; defer { busy = false }
        switch await services.probe(address) {
        case .notFound:
            message = "Couldn't find a console at \(address.ipv4). Check the address, that the console is on, "
                + "and that Local Network is on for Nerra Keys in iPhone Settings."
        case .standby:
            message = "The console at \(address.ipv4) is in rest mode. Turn it on, then try again."
        case .ready:
            pendingAddress = address
            message = nil
            step = .pin
        }
    }

    func submitPIN(_ text: String) async {
        guard let pin = PairingPIN(text) else { message = Self.badPINMessage; return }
        guard let accountID, let address = pendingAddress else { step = .address; return }
        busy = true; defer { busy = false }
        switch await services.register(address, accountID, pin) {
        case .failure:
            message = Self.pairingFailedMessage
        case .success(let console):
            do { try services.save(console) } catch {
                message = "Paired, but couldn't save the console on this iPhone (\(error))."
                return
            }
            consoles.removeAll { $0.matches(hostID: console.hostID) }
            consoles.append(console)
            status[console.hostID] = nil
            pendingAddress = nil
            message = nil
            step = .done
        }
    }

    func refresh() async {
        let probe = services.probe
        await withTaskGroup(of: (String, ConsoleStatus).self) { group in
            for console in consoles {
                group.addTask { (console.hostID, await probe(console.address)) }
            }
            for await (id, s) in group { status[id] = s }
        }
    }

    /// Sends wake-up, then checks every 3 s for up to 30 s until the console reports ready.
    func wake(_ console: RegisteredConsole) async {
        busy = true; defer { busy = false }
        guard await services.wake(console) else { message = "Couldn't send wake-up to \(console.nickname)."; return }
        message = nil
        for _ in 0..<10 {
            try? await Task.sleep(for: .seconds(3))
            let s = await services.probe(console.address)
            status[console.hostID] = s
            if case .ready = s { return }
        }
        message = "\(console.nickname) didn't wake up. Check that Remote Play is on and rest mode keeps it connected to the internet."
    }

    func remove(_ console: RegisteredConsole) {
        do { try services.remove(console.hostID) } catch { message = "Couldn't remove the console (\(error))."; return }
        consoles.removeAll { $0.matches(hostID: console.hostID) }
        status[console.hostID] = nil
        if consoles.isEmpty { step = accountID == nil ? .account : .address }
    }
}
