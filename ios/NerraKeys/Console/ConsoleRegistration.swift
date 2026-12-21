import ChiakiCore
import Foundation

enum RegistrationError: Error, Equatable {
    case failed
    case canceled
    case couldNotStart(code: Int32)
}

/// Pairs this phone with a console using the PIN from Settings > System > Remote Play > Link Device.
enum ConsoleRegistration {
    static func register(address: ConsoleAddress, accountID: PSNAccountID,
                         pin: PairingPIN) async -> Result<RegisteredConsole, RegistrationError> {
        await withCheckedContinuation { continuation in
            DispatchQueue.global(qos: .userInitiated).async {
                continuation.resume(returning: blockingRegister(address: address, accountID: accountID, pin: pin))
            }
        }
    }

    private final class Box: @unchecked Sendable {
        let done = DispatchSemaphore(value: 0)
        let address: ConsoleAddress
        let accountID: PSNAccountID
        var result: Result<RegisteredConsole, RegistrationError> = .failure(.failed)
        init(address: ConsoleAddress, accountID: PSNAccountID) { self.address = address; self.accountID = accountID }
    }

    private static func bytes<T>(_ value: T) -> [UInt8] {
        withUnsafeBytes(of: value) { [UInt8]($0) }
    }

    private static func blockingRegister(address: ConsoleAddress, accountID: PSNAccountID,
                                         pin: PairingPIN) -> Result<RegisteredConsole, RegistrationError> {
        let initCode = ChiakiLibrary.initialize()
        guard initCode == CHIAKI_ERR_SUCCESS else { return .failure(.couldNotStart(code: Int32(initCode.rawValue))) }

        let host = strdup(address.ipv4)!
        defer { free(host) }
        var info = ChiakiRegistInfo()
        info.target = CHIAKI_TARGET_PS5_1
        info.host = UnsafePointer(host)
        info.broadcast = false
        info.psn_online_id = nil
        withUnsafeMutableBytes(of: &info.psn_account_id) { raw in
            for (i, b) in accountID.bytes.enumerated() where i < raw.count { raw[i] = b }
        }
        info.pin = pin.value
        info.console_pin = 0
        info.holepunch_info = nil

        let regist = UnsafeMutablePointer<ChiakiRegist>.allocate(capacity: 1)
        regist.initialize(to: ChiakiRegist())
        defer { regist.deallocate() }

        let box = Box(address: address, accountID: accountID)
        let started = withExtendedLifetime(box) {
            chiaki_regist_start(regist, ChiakiQuietLog.pointer, &info, { event, user in
                guard let event, let user else { return }
                let box = Unmanaged<Box>.fromOpaque(user).takeUnretainedValue()
                switch event.pointee.type {
                case CHIAKI_REGIST_EVENT_TYPE_FINISHED_SUCCESS:
                    if let h = event.pointee.registered_host?.pointee {
                        let nameBytes = ConsoleRegistration.bytes(h.server_nickname).prefix { $0 != 0 }
                        box.result = .success(RegisteredConsole(
                            nickname: String(decoding: nameBytes, as: UTF8.self),
                            address: box.address,
                            hostID: ConsoleRegistration.bytes(h.server_mac).map { String(format: "%02x", $0) }.joined(),
                            accountID: box.accountID,
                            registKey: Data(ConsoleRegistration.bytes(h.rp_regist_key)),
                            rpKeyType: h.rp_key_type,
                            rpKey: Data(ConsoleRegistration.bytes(h.rp_key))))
                    } else {
                        box.result = .failure(.failed)
                    }
                case CHIAKI_REGIST_EVENT_TYPE_FINISHED_CANCELED: box.result = .failure(.canceled)
                default: box.result = .failure(.failed)
                }
                box.done.signal()
            }, Unmanaged.passUnretained(box).toOpaque())
        }
        guard started == CHIAKI_ERR_SUCCESS else {
            return .failure(.couldNotStart(code: Int32(started.rawValue)))
        }
        if box.done.wait(timeout: .now() + 60) == .timedOut {
            chiaki_regist_stop(regist)
            box.done.wait()
        }
        chiaki_regist_stop(regist)
        chiaki_regist_fini(regist)
        return withExtendedLifetime(box) { box.result }
    }
}

extension ConsoleProbe {
    /// Sends the wake-up packet to a console in rest mode. False if it could not be sent.
    static func wake(_ console: RegisteredConsole) async -> Bool {
        guard let credential = console.wakeCredential,
              ChiakiLibrary.initialize() == CHIAKI_ERR_SUCCESS else { return false }
        let address = console.address.ipv4
        return await withCheckedContinuation { continuation in
            DispatchQueue.global(qos: .userInitiated).async {
                let code = chiaki_discovery_wakeup(ChiakiQuietLog.pointer, nil, address, credential, true)
                continuation.resume(returning: code == CHIAKI_ERR_SUCCESS)
            }
        }
    }
}
