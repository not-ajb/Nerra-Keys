/// The 8-digit pairing PIN the console shows (often grouped as "1234 5678").
struct PairingPIN: Sendable {
    let value: UInt32

    init?(_ text: String) {
        let digits = text.utf8.filter { $0 != 0x20 }
        guard digits.count == 8, digits.allSatisfy({ $0 >= 0x30 && $0 <= 0x39 }) else { return nil }
        value = digits.reduce(0) { $0 * 10 + UInt32($1 - 0x30) }
    }
}
