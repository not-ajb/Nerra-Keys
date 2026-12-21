import Foundation
@testable import NerraKeys

extension RegisteredConsole {
    static let sample = RegisteredConsole(
        nickname: "PS5-123", address: ConsoleAddress("192.168.1.20")!, hostID: "a1b2c3d4e5f6",
        accountID: PSNAccountID(decimal: "1")!, registKey: Data("1a2b3c4d".utf8) + Data(count: 8),
        rpKeyType: 0, rpKey: Data(repeating: 7, count: 16))
}

func console(registKey: Data) -> RegisteredConsole {
    RegisteredConsole(nickname: "PS5", address: ConsoleAddress("192.168.1.20")!, hostID: "a1b2c3d4e5f6",
                      accountID: PSNAccountID(decimal: "1")!, registKey: registKey,
                      rpKeyType: 0, rpKey: Data(count: 16))
}
