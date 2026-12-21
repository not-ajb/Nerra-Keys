import Foundation

/// A console this phone has paired with. Saved only in the Keychain (see ConsoleStore).
struct RegisteredConsole: Codable, Equatable, Sendable {
    var nickname: String
    var address: ConsoleAddress
    /// The console's MAC address as 12 lowercase hex digits (discovery calls it host-id).
    let hostID: String
    let accountID: PSNAccountID
    /// All 16 bytes of chiaki's rp_regist_key, zero padding included. Not a C string.
    let registKey: Data
    let rpKeyType: UInt32
    let rpKey: Data

    /// The wake-up credential: the regist key's bytes before the first zero, read as hex.
    var wakeCredential: UInt64? {
        let text = registKey.prefix { $0 != 0 }
        guard !text.isEmpty, text.count <= 16,
              text.allSatisfy({ (0x30...0x39).contains($0) || (0x41...0x46).contains($0) || (0x61...0x66).contains($0) })
        else { return nil }
        return UInt64(String(decoding: text, as: UTF8.self), radix: 16)
    }

    func matches(hostID other: String) -> Bool { hostID.caseInsensitiveCompare(other) == .orderedSame }
}
