import ChiakiCore
import Foundation

/// Thin Swift wrapper over the Veyra-patched chiaki-ng C library.
enum ChiakiLibrary {
    private static let initResult: ChiakiErrorCode = chiaki_lib_init()

    /// Calls chiaki_lib_init() once; later calls return the first result.
    static func initialize() -> ChiakiErrorCode { initResult }

    static func errorDescription(_ code: ChiakiErrorCode) -> String {
        String(cString: chiaki_error_string(code))
    }

    static func base64Encode(_ data: Data) -> String {
        // 4 output characters per 3 input bytes, plus the NUL terminator.
        let capacity = ((data.count + 2) / 3) * 4 + 1
        var out = [CChar](repeating: 0, count: capacity)
        let err = data.withUnsafeBytes { raw in
            chiaki_base64_encode(raw.bindMemory(to: UInt8.self).baseAddress, data.count, &out, capacity)
        }
        guard err == CHIAKI_ERR_SUCCESS else { return "" }
        return String(cString: out)
    }

    static func base64Decode(_ string: String) -> Data? {
        // chiaki indexes a 256-entry table with a signed char; reject non-ASCII before calling C.
        guard string.utf8.allSatisfy({ $0 < 0x80 }) else { return nil }
        let input = Array(string.utf8CString.dropLast())
        var size = (input.count / 4 + 1) * 3
        var out = [UInt8](repeating: 0, count: size)
        let err = input.withUnsafeBufferPointer { chiaki_base64_decode($0.baseAddress, input.count, &out, &size) }
        guard err == CHIAKI_ERR_SUCCESS else { return nil }
        return Data(out.prefix(size))
    }

    /// Keeps chiaki's PSN/remote-play-over-internet code (curl, json-c, miniupnpc, libevent)
    /// linked into the app now, so a missing dependency fails the build in this phase
    /// rather than in the away-from-home phase. Returns true when the entry points resolved.
    static var remoteSupportLinked: Bool {
        let fini: (ChiakiHolepunchSession?) -> Void = chiaki_holepunch_session_fini
        let discover: (ChiakiHolepunchSession?) -> ChiakiErrorCode = chiaki_holepunch_upnp_discover
        return withExtendedLifetime((fini, discover)) { true }
    }

    static func randomBytes(count: Int) -> Data? {
        var out = [UInt8](repeating: 0, count: count)
        guard chiaki_random_bytes_crypt(&out, count) == CHIAKI_ERR_SUCCESS else { return nil }
        return Data(out)
    }
}
