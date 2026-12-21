import Foundation
import Security

struct KeychainError: Error, Equatable { let status: OSStatus }

/// Saved consoles: one Keychain item holding a JSON array, readable only on this device after first unlock.
struct ConsoleStore: Sendable {
    let service: String
    private let account = "consoles"

    init(service: String = "io.github.notajb.nerrakeys.consoles") { self.service = service }

    private var query: [String: Any] {
        [kSecClass as String: kSecClassGenericPassword,
         kSecAttrService as String: service,
         kSecAttrAccount as String: account]
    }

    func load() -> [RegisteredConsole] {
        var q = query
        q[kSecReturnData as String] = true
        q[kSecMatchLimit as String] = kSecMatchLimitOne
        var item: CFTypeRef?
        guard SecItemCopyMatching(q as CFDictionary, &item) == errSecSuccess, let data = item as? Data,
              let consoles = try? JSONDecoder().decode([RegisteredConsole].self, from: data) else { return [] }
        return consoles
    }

    func save(_ console: RegisteredConsole) throws {
        var all = load().filter { !$0.matches(hostID: console.hostID) }
        all.append(console)
        try write(all)
    }

    func remove(hostID: String) throws {
        try write(load().filter { !$0.matches(hostID: hostID) })
    }

    private func write(_ consoles: [RegisteredConsole]) throws {
        if consoles.isEmpty {
            let status = SecItemDelete(query as CFDictionary)
            guard status == errSecSuccess || status == errSecItemNotFound else { throw KeychainError(status: status) }
            return
        }
        let data = try JSONEncoder().encode(consoles)
        let update: [String: Any] = [kSecValueData as String: data,
                                     kSecAttrAccessible as String: kSecAttrAccessibleAfterFirstUnlockThisDeviceOnly]
        var status = SecItemUpdate(query as CFDictionary, update as CFDictionary)
        if status == errSecItemNotFound {
            var add = query
            add.merge(update) { $1 }
            status = SecItemAdd(add as CFDictionary, nil)
        }
        guard status == errSecSuccess else { throw KeychainError(status: status) }
    }
}
