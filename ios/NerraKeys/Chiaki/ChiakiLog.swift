import ChiakiCore

/// A chiaki log that drops everything (level mask 0). chiaki only reads it, so one is shared.
enum ChiakiQuietLog {
    nonisolated(unsafe) static let pointer: UnsafeMutablePointer<ChiakiLog> = {
        let p = UnsafeMutablePointer<ChiakiLog>.allocate(capacity: 1)
        p.initialize(to: ChiakiLog())
        chiaki_log_init(p, 0, nil, nil)
        return p
    }()
}
