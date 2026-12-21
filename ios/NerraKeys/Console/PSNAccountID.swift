import Foundation

/// A PSN account ID: 8 bytes, the PSN `user_id` written little-endian.
/// Shown and stored as 12-character Base64 (ported from Veyra's Validation.cpp).
struct PSNAccountID: Hashable, Codable, Sendable {
    let bytes: [UInt8]

    init?(decimal: String) {
        guard !decimal.isEmpty, decimal.utf8.count <= 20,
              decimal.utf8.allSatisfy({ $0 >= 0x30 && $0 <= 0x39 }),
              var value = UInt64(decimal) else { return nil }
        var out = [UInt8]()
        for _ in 0..<8 { out.append(UInt8(value & 0xff)); value >>= 8 }
        bytes = out
    }

    init?(base64: String) {
        guard base64.utf8.count == 12, base64.hasSuffix("="),
              let data = Data(base64Encoded: base64), data.count == 8,
              data.base64EncodedString() == base64 else { return nil } // canonical padding bits only
        bytes = [UInt8](data)
    }

    var base64: String { Data(bytes).base64EncodedString() }
}
