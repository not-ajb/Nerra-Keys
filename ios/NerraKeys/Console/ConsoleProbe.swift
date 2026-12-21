import ChiakiCore
import Foundation

enum ConsoleStatus: Equatable, Sendable {
    case ready(name: String, hostID: String)
    case standby(name: String, hostID: String)
    case notFound
}

/// Asks one console, at the address the user typed, whether it is on or in rest mode.
/// Unicast only: a free Apple ID cannot get the multicast entitlement needed for broadcast.
enum ConsoleProbe {
    static func status(of address: ConsoleAddress, timeout: Duration = .seconds(3)) async -> ConsoleStatus {
        await withCheckedContinuation { continuation in
            DispatchQueue.global(qos: .userInitiated).async {
                continuation.resume(returning: blockingStatus(of: address, timeout: timeout))
            }
        }
    }

    static func socketAddress(_ address: ConsoleAddress, port: UInt16) -> sockaddr_in? {
        var sin = sockaddr_in()
        sin.sin_len = UInt8(MemoryLayout<sockaddr_in>.size)
        sin.sin_family = sa_family_t(AF_INET)
        sin.sin_port = port.bigEndian
        guard inet_pton(AF_INET, address.ipv4, &sin.sin_addr) == 1 else { return nil }
        return sin
    }

    private final class Box: @unchecked Sendable {
        let lock = NSLock()
        let target: String
        var result: ConsoleStatus?
        init(target: String) { self.target = target }
        func set(_ status: ConsoleStatus) { lock.withLock { if result == nil { result = status } } }
        func get() -> ConsoleStatus? { lock.withLock { result } }
    }

    private static func blockingStatus(of address: ConsoleAddress, timeout: Duration) -> ConsoleStatus {
        guard ChiakiLibrary.initialize() == CHIAKI_ERR_SUCCESS,
              var destination = socketAddress(address, port: UInt16(CHIAKI_DISCOVERY_PORT_PS5)) else { return .notFound }

        let discovery = UnsafeMutablePointer<ChiakiDiscovery>.allocate(capacity: 1)
        discovery.initialize(to: ChiakiDiscovery())
        let thread = UnsafeMutablePointer<ChiakiDiscoveryThread>.allocate(capacity: 1)
        thread.initialize(to: ChiakiDiscoveryThread())
        defer { discovery.deallocate(); thread.deallocate() }

        guard chiaki_discovery_init(discovery, ChiakiQuietLog.pointer, sa_family_t(AF_INET)) == CHIAKI_ERR_SUCCESS else {
            return .notFound
        }
        defer { chiaki_discovery_fini(discovery) }

        let box = Box(target: address.ipv4)
        let started = withExtendedLifetime(box) {
            chiaki_discovery_thread_start(thread, discovery, { host, user in
                guard let host, let user else { return }
                let box = Unmanaged<Box>.fromOpaque(user).takeUnretainedValue()
                guard chiaki_discovery_host_is_ps5(host), let addr = host.pointee.host_addr,
                      String(cString: addr) == box.target else { return }
                let name = host.pointee.host_name.map { String(cString: $0) } ?? ""
                let id = host.pointee.host_id.map { String(cString: $0) } ?? ""
                switch host.pointee.state {
                case CHIAKI_DISCOVERY_HOST_STATE_READY: box.set(.ready(name: name, hostID: id))
                case CHIAKI_DISCOVERY_HOST_STATE_STANDBY: box.set(.standby(name: name, hostID: id))
                default: break
                }
            }, Unmanaged.passUnretained(box).toOpaque())
        }
        guard started == CHIAKI_ERR_SUCCESS else { return .notFound }

        let version = strdup(CHIAKI_DISCOVERY_PROTOCOL_VERSION_PS5)
        defer { free(version) }
        var packet = ChiakiDiscoveryPacket(cmd: CHIAKI_DISCOVERY_CMD_SRCH, protocol_version: version, user_credential: 0)
        let deadline = ContinuousClock.now + timeout
        var nextSend = ContinuousClock.now
        var result: ConsoleStatus?
        while ContinuousClock.now < deadline {
            if ContinuousClock.now >= nextSend {
                withUnsafeMutablePointer(to: &destination) {
                    $0.withMemoryRebound(to: sockaddr.self, capacity: 1) {
                        _ = chiaki_discovery_send(discovery, &packet, $0, MemoryLayout<sockaddr_in>.size)
                    }
                }
                nextSend = ContinuousClock.now + .milliseconds(500)
            }
            if let found = box.get() { result = found; break }
            Thread.sleep(forTimeInterval: 0.05)
        }
        chiaki_discovery_thread_stop(thread)
        withExtendedLifetime(box) {}
        return result ?? box.get() ?? .notFound
    }
}
