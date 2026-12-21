import Foundation

/// The console's IPv4 address as the user typed it, in canonical dotted-quad form.
/// Only IPv4: discovery is unicast to this one address (no broadcast on a free Apple ID).
struct ConsoleAddress: Hashable, Codable, Sendable {
    let ipv4: String

    init?(_ text: String) {
        let trimmed = text.trimmingCharacters(in: .whitespacesAndNewlines)
        let groups = trimmed.split(separator: ".", omittingEmptySubsequences: false)
        guard groups.count == 4 else { return nil }
        var octets = [UInt8]()
        for group in groups {
            guard (1...3).contains(group.utf8.count),
                  group.utf8.allSatisfy({ $0 >= 0x30 && $0 <= 0x39 }),
                  let n = Int(group), n <= 255 else { return nil }
            octets.append(UInt8(n))
        }
        var addr = in_addr()
        withUnsafeMutableBytes(of: &addr) { raw in for i in 0..<4 { raw[i] = octets[i] } }
        var buf = [CChar](repeating: 0, count: Int(INET_ADDRSTRLEN))
        guard inet_ntop(AF_INET, &addr, &buf, socklen_t(buf.count)) != nil else { return nil }
        ipv4 = String(cString: buf)
    }
}
