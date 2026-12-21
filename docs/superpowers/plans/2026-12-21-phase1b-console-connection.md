# Phase 1b: Console Connection Implementation Plan

> **For agentic workers:** REQUIRED SUB-SKILL: Use superpowers:subagent-driven-development or superpowers:executing-plans to implement this plan task-by-task. Steps use checkbox (`- [ ]`) syntax for tracking.

**Goal:** From a fresh install, Arren signs in to PSN once, types the PS5's IP address, enters the PS5's 8-digit pairing PIN, and the app saves that console so later launches show it ready, asleep or offline, with a Wake button.

**Architecture:** Four small layers under `ios/NerraKeys/Console/` and `ios/NerraKeys/PSN/`. Plain value types validate what the user types (account ID, IP address, PIN). A PSN client ports Veyra's `PsnService` login (`src/ui/PsnService.cpp`) to `URLSession`, run inside an in-app `WKWebView` that catches Sony's redirect, and keeps only the account ID. Console code calls chiaki-ng through the existing `ChiakiCore` module: unicast discovery to the typed IP (no broadcast), wake, and PIN registration. The registered console is saved as one JSON item in the Keychain. A SwiftUI setup flow ties them together.

**Tech Stack:** Swift 6, SwiftUI, WebKit (`WKWebView`), `URLSession`, Security (Keychain), chiaki-ng `discovery.h` and `regist.h` through `import ChiakiCore`, XCTest.

**Spec:** `docs/superpowers/specs/2026-12-21-nerra-keys-ios-roadmap-design.md` (Phase 1, second bullet). **Depends on:** `docs/superpowers/plans/2026-12-21-phase1a-chiaki-core-ios.md` (complete).

## Global Constraints

- PS5 only. Registration target is `CHIAKI_TARGET_PS5_1`, the same as Veyra (`src/remoteplay/ChiakiRegistration.cpp`).
- No broadcast or multicast. Every packet goes to the one IPv4 address the user typed (`CHIAKI_DISCOVERY_PORT_PS5` = 9302 for discovery and wake). No Info.plist changes: `NSLocalNetworkUsageDescription` already exists.
- Do not edit `ios/chiaki/**`. Changing it changes the ChiakiCore stamp and forces a full rebuild. Use only headers already in `ChiakiCore.h` (`discovery.h`, `regist.h`).
- PSN constants are copied verbatim from Veyra `src/ui/PsnService.cpp`: authorize URL `https://auth.api.sonyentertainmentnetwork.com/2.0/oauth/authorize`, token URL `https://auth.api.sonyentertainmentnetwork.com/2.0/oauth/token`, redirect `https://remoteplay.dl.playstation.net/remoteplay/redirect`, client ID `ba495a24-818c-472b-b12d-ff231c1b5745`, client secret `mvaiZkRsAsI1IBkY`, scope `psn:clientapp referenceDataService:countryConfig.read pushNotification:webSocket.desktop.connect sessionManager:remotePlaySession.system.update`, and the same authorize query items.
- The Sony password is typed only into Sony's own page in the web view. Tokens are never logged, never saved, and dropped once the account ID is known. The away-from-home phase will sign in again for tokens.
- Saved console data lives only in the Keychain (`kSecClassGenericPassword`, service `io.github.notajb.nerrakeys.consoles`, `kSecAttrAccessibleAfterFirstUnlockThisDeviceOnly`), never in UserDefaults or files.
- No Sony branding: no "PS Remote Play" name, PlayStation logos or Sony icons in the UI. Say "console" and "PSN account".
- Every task must pass `ios/scripts/ci-build.sh` on Codemagic (tests on the simulator, unsigned Release build, `check-ipa`).

## Review Focus

1. **A typed IP with spaces, leading zeros or a hostname:** `" 192.168.1.20 "` must work; `"192.168.001.020"` must become `192.168.1.20`; `"ps5.local"` and IPv6 must be rejected with a message, not a silent no-op. Task 1 tests pin all three.
2. **The PIN as the PS5 shows it:** the console displays the PIN in two groups, so `"1234 5678"` must parse to `12345678`; 7 or 9 digits and letters must be rejected. Task 1 tests it.
3. **The phone can't reach the console (wrong IP, Local Network permission denied, PS5 off):** probing must give up within its timeout and report "not found" so the UI can tell Arren to check the IP and the Local Network switch in Settings, never hang. Task 3 tests a probe to `192.0.2.1` (TEST-NET-1) returning `.notFound` in under 4 seconds.
4. **Wrong PIN or console not in pairing mode:** registration must end in a failure the UI can show and leave nothing saved. Task 4 tests registration to `127.0.0.1` failing within 6 seconds and the store staying empty.
5. **The registration key isn't a C string:** `rp_regist_key` is 16 bytes padded with zeros, not always NUL-terminated. It must be saved as all 16 bytes and the wake credential parsed from the bytes before the first zero as hex. Task 4 tests a 16-byte key with no zero and one with padding.

---

### Task 1: Validated inputs (account ID, console address, pairing PIN)

**Files:**
- Create: `ios/NerraKeys/Console/PSNAccountID.swift`
- Create: `ios/NerraKeys/Console/ConsoleAddress.swift`
- Create: `ios/NerraKeys/Console/PairingPIN.swift`
- Test: `ios/NerraKeysTests/ConsoleInputTests.swift`

**Interfaces:**
- Produces:
  - `struct PSNAccountID: Hashable, Codable, Sendable { let bytes: [UInt8] /* 8 */; init?(decimal: String); init?(base64: String); var base64: String }`. Decimal is PSN's `user_id` as a UInt64 written little-endian (Veyra `accountIdFromDecimal`). Base64 is the 12-character form ending in `=`, canonical padding only (Veyra `accountIdFromBase64`).
  - `struct ConsoleAddress: Hashable, Codable, Sendable { let ipv4: String; init?(_ text: String) }`: trims whitespace, accepts dotted-quad IPv4 only, stores the canonical `inet_ntop` form.
  - `struct PairingPIN: Sendable { let value: UInt32; init?(_ text: String) }`: drops spaces, then exactly 8 ASCII digits.

- [ ] **Step 1: Write the failing tests**

```swift
func testAccountIDFromDecimalIsLittleEndian() {
    let id = PSNAccountID(decimal: "1")!
    XCTAssertEqual(id.bytes, [1, 0, 0, 0, 0, 0, 0, 0])
    XCTAssertEqual(id.base64, "AQAAAAAAAAA=")
}
func testAccountIDBase64RoundTrip() {
    let id = PSNAccountID(decimal: "8467382910238471023")!
    XCTAssertEqual(PSNAccountID(base64: id.base64), id)
}
func testAccountIDRejectsBadInput() {
    XCTAssertNil(PSNAccountID(decimal: ""))
    XCTAssertNil(PSNAccountID(decimal: "18446744073709551616")) // UInt64.max + 1
    XCTAssertNil(PSNAccountID(decimal: "12a"))
    XCTAssertNil(PSNAccountID(base64: "AQAAAAAAAAA"))   // 11 chars
    XCTAssertNil(PSNAccountID(base64: "AQAAAAAAAAB="))  // non-canonical padding bits
}
func testConsoleAddressCanonicalizes() {
    XCTAssertEqual(ConsoleAddress(" 192.168.1.20 \n")?.ipv4, "192.168.1.20")
    XCTAssertEqual(ConsoleAddress("192.168.001.020")?.ipv4, "192.168.1.20")
}
func testConsoleAddressRejectsNonIPv4() {
    XCTAssertNil(ConsoleAddress("ps5.local"))
    XCTAssertNil(ConsoleAddress("fe80::1"))
    XCTAssertNil(ConsoleAddress("192.168.1"))
    XCTAssertNil(ConsoleAddress("256.1.1.1"))
    XCTAssertNil(ConsoleAddress(""))
}
func testPairingPINAcceptsGroupedDigits() {
    XCTAssertEqual(PairingPIN("1234 5678")?.value, 12345678)
    XCTAssertEqual(PairingPIN("00001234")?.value, 1234)
}
func testPairingPINRejectsWrongLength() {
    XCTAssertNil(PairingPIN("1234567"))
    XCTAssertNil(PairingPIN("123456789"))
    XCTAssertNil(PairingPIN("1234abcd"))
    XCTAssertNil(PairingPIN("１２３４５６７８")) // full-width digits
}
```

- [ ] **Step 2: Run tests to verify they fail** — push and run the Codemagic workflow. Expected: build fails with `Cannot find 'PSNAccountID' in scope`.

- [ ] **Step 3: Implement the three types.** `ConsoleAddress` checks the trimmed text is four dot-separated groups of 1–3 ASCII digits, each ≤ 255, parses the numbers itself (so leading zeros are accepted however the platform's `inet_pton` treats them), and formats the result with `inet_ntop`.

- [ ] **Step 4: Run tests to verify they pass** — Codemagic. Expected: `Executed 19 tests, with 0 failures` and `check-ipa: OK`.

- [ ] **Step 5: Commit** — `git add ios/NerraKeys/Console ios/NerraKeysTests/ConsoleInputTests.swift && git commit -m "Validate account ID, console address and pairing PIN"`

### Task 2: PSN sign-in for the account ID

**Files:**
- Create: `ios/NerraKeys/PSN/PSNAuth.swift` (constants, authorize URL, callback check)
- Create: `ios/NerraKeys/PSN/PSNClient.swift` (token exchange and account lookup)
- Test: `ios/NerraKeysTests/PSNAuthTests.swift`, `ios/NerraKeysTests/PSNClientTests.swift` (with a `StubURLProtocol` in the test target)

**Interfaces:**
- Consumes: `PSNAccountID(decimal:)` from Task 1.
- Produces:
  - `struct PSNLoginAttempt: Sendable { let state: String; let started: Date; let authorizeURL: URL; static func begin(now: Date = .now) -> PSNLoginAttempt; func code(from callback: URL, now: Date = .now) -> String? }`. `state` is 64 hex chars from `ChiakiLibrary.randomBytes(32)`. `duid` query item is `"0000000700410080"` + 32 random hex chars. `code(from:)` applies Veyra's `completeLogin` checks: https, host `remoteplay.dl.playstation.net`, path `/remoteplay/redirect`, no port, user info or fragment, exactly one `state` equal to ours, exactly one `code`, no `error`, code printable ASCII 33–126 and ≤ 8192 bytes, and no more than 600 s since `started`.
  - `struct PSNClient: Sendable { init(session: URLSession = .shared); func accountID(forCode code: String) async throws -> PSNAccountID }`: POST form to the token URL with `Authorization: Basic base64(clientID:clientSecret)`, fields `grant_type=authorization_code`, `code`, `scope`, `redirect_uri`; read `access_token`; then GET `<tokenURL>/<access_token percent-encoded as a path segment>` with the same Basic header and read `user_id` (decimal string) into `PSNAccountID(decimal:)`. Requests time out after 20 s, do not follow redirects (delegate returns nil), and reject responses over 256 KiB.
  - `enum PSNError: Error, Equatable { case rejected(status: Int), badResponse, network }`.

- [ ] **Step 1: Write the failing tests**

```swift
// PSNAuthTests
func testAuthorizeURLCarriesVeyraParameters() {
    let a = PSNLoginAttempt.begin()
    let items = URLComponents(url: a.authorizeURL, resolvingAgainstBaseURL: false)!.queryItems!
    let q = Dictionary(uniqueKeysWithValues: items.map { ($0.name, $0.value!) })
    XCTAssertEqual(q["client_id"], "ba495a24-818c-472b-b12d-ff231c1b5745")
    XCTAssertEqual(q["redirect_uri"], "https://remoteplay.dl.playstation.net/remoteplay/redirect")
    XCTAssertEqual(q["response_type"], "code")
    XCTAssertEqual(q["state"], a.state)
    XCTAssertEqual(a.state.count, 64)
    XCTAssertTrue(q["duid"]!.hasPrefix("0000000700410080"))
}
func testCallbackAcceptsMatchingState() {
    let a = PSNLoginAttempt.begin()
    let url = URL(string: "https://remoteplay.dl.playstation.net/remoteplay/redirect?code=v3.abc&state=\(a.state)")!
    XCTAssertEqual(a.code(from: url), "v3.abc")
}
func testCallbackRejectsForgedOrStale() {
    let a = PSNLoginAttempt.begin(now: Date(timeIntervalSince1970: 0))
    let good = "https://remoteplay.dl.playstation.net/remoteplay/redirect?code=x&state=\(a.state)"
    XCTAssertNil(a.code(from: URL(string: good)!, now: Date(timeIntervalSince1970: 601)))
    XCTAssertNil(a.code(from: URL(string: good.replacingOccurrences(of: "remoteplay.dl", with: "evil"))!, now: Date(timeIntervalSince1970: 1)))
    XCTAssertNil(a.code(from: URL(string: good + "&state=\(a.state)")!, now: Date(timeIntervalSince1970: 1)))
    XCTAssertNil(a.code(from: URL(string: good + "&error=access_denied")!, now: Date(timeIntervalSince1970: 1)))
    XCTAssertNil(a.code(from: URL(string: "https://remoteplay.dl.playstation.net/remoteplay/redirect?code=x&state=nope")!, now: Date(timeIntervalSince1970: 1)))
}

// PSNClientTests (StubURLProtocol answers by URL path; session built from an ephemeral config with protocolClasses = [StubURLProtocol.self])
func testAccountIDFromCode() async throws {
    StubURLProtocol.responses = [
        "/2.0/oauth/token": (200, #"{"access_token":"tok123","refresh_token":"r","expires_in":3600}"#),
        "/2.0/oauth/token/tok123": (200, #"{"user_id":"1"}"#),
    ]
    let id = try await PSNClient(session: StubURLProtocol.session).accountID(forCode: "c")
    XCTAssertEqual(id.base64, "AQAAAAAAAAA=")
    let tokenRequest = StubURLProtocol.requests.first!
    XCTAssertEqual(tokenRequest.value(forHTTPHeaderField: "Authorization"),
                   "Basic YmE0OTVhMjQtODE4Yy00NzJiLWIxMmQtZmYyMzFjMWI1NzQ1Om12YWlaa1JzQXNJMUlCa1k=")
}
func testRejectedCodeThrows() async {
    StubURLProtocol.responses = ["/2.0/oauth/token": (400, #"{"error":"invalid_grant"}"#)]
    await XCTAssertThrowsErrorAsync(try await PSNClient(session: StubURLProtocol.session).accountID(forCode: "c")) {
        XCTAssertEqual($0 as? PSNError, .rejected(status: 400))
    }
}
func testMissingUserIDIsBadResponse() async {
    StubURLProtocol.responses = [
        "/2.0/oauth/token": (200, #"{"access_token":"tok123"}"#),
        "/2.0/oauth/token/tok123": (200, #"{"user_id":"not-a-number"}"#),
    ]
    await XCTAssertThrowsErrorAsync(try await PSNClient(session: StubURLProtocol.session).accountID(forCode: "c")) {
        XCTAssertEqual($0 as? PSNError, .badResponse)
    }
}
```

`XCTAssertThrowsErrorAsync` is a small helper in the test target. The token request body must also be checked to contain `grant_type=authorization_code` (read it from `httpBodyStream` in the stub).

- [ ] **Step 2: Run tests to verify they fail** — Codemagic. Expected: `Cannot find 'PSNLoginAttempt' in scope`.
- [ ] **Step 3: Implement `PSNAuth.swift` and `PSNClient.swift`** to the interfaces above.
- [ ] **Step 4: Run tests to verify they pass** — Codemagic. Expected: 0 failures.
- [ ] **Step 5: Commit** — `git commit -m "Port PSN sign-in for the account ID"`

### Task 3: Find the console at its IP address

**Files:**
- Create: `ios/NerraKeys/Console/ConsoleProbe.swift`
- Create: `ios/NerraKeys/Chiaki/ChiakiLog.swift` (a `ChiakiLog` set up with level mask 0 and a no-op callback, shared by Tasks 3 and 4)
- Test: `ios/NerraKeysTests/ConsoleProbeTests.swift`

**Interfaces:**
- Consumes: `ConsoleAddress` (Task 1), `ChiakiLibrary.initialize()` (1a).
- Produces:
  - `enum ConsoleStatus: Equatable, Sendable { case ready(name: String, hostID: String), standby(name: String, hostID: String), notFound }`
  - `enum ConsoleProbe { static func status(of address: ConsoleAddress, timeout: Duration = .seconds(3)) async -> ConsoleStatus }`

Approach: `chiaki_discovery_init(AF_INET)`, `chiaki_discovery_thread_start`, then send a `CHIAKI_DISCOVERY_CMD_SRCH` packet with protocol `CHIAKI_DISCOVERY_PROTOCOL_VERSION_PS5` to `address:9302` every 500 ms until the callback reports a PS5 (`chiaki_discovery_host_is_ps5`) whose `host_addr` equals `address.ipv4` with state READY or STANDBY, or the timeout passes. Stop the thread and `fini` on every path. The C callback runs on chiaki's thread: copy `host_name` and `host_id` into Swift strings inside the callback and hand them to a lock-protected box passed through `Unmanaged`. Run the blocking wait off the main actor (`Task.detached` or a dedicated `DispatchQueue`).

- [ ] **Step 1: Write the failing tests**

```swift
func testUnreachableAddressIsNotFoundWithinTimeout() async {
    let start = ContinuousClock.now
    let status = await ConsoleProbe.status(of: ConsoleAddress("192.0.2.1")!, timeout: .seconds(2))
    XCTAssertEqual(status, .notFound)
    XCTAssertLessThan(ContinuousClock.now - start, .seconds(4))
}
func testLoopbackWithNoConsoleIsNotFound() async {
    XCTAssertEqual(await ConsoleProbe.status(of: ConsoleAddress("127.0.0.1")!, timeout: .seconds(1)), .notFound)
}
func testRepeatedProbesReleaseSockets() async {
    for _ in 0..<20 { _ = await ConsoleProbe.status(of: ConsoleAddress("127.0.0.1")!, timeout: .milliseconds(200)) }
    XCTAssertEqual(await ConsoleProbe.status(of: ConsoleAddress("127.0.0.1")!, timeout: .milliseconds(200)), .notFound)
}
```

The ready and standby paths need a real PS5; they are covered by the on-device check in Task 5.

- [ ] **Step 2: Run tests to verify they fail** — Codemagic. Expected: `Cannot find 'ConsoleProbe' in scope`.
- [ ] **Step 3: Implement `ConsoleProbe` and `ChiakiLog`.**
- [ ] **Step 4: Run tests to verify they pass** — Codemagic. Expected: 0 failures.
- [ ] **Step 5: Commit** — `git commit -m "Probe the console by unicast discovery"`

### Task 4: Register with the PIN, save the console, wake it

**Files:**
- Create: `ios/NerraKeys/Console/RegisteredConsole.swift`
- Create: `ios/NerraKeys/Console/ConsoleRegistration.swift`
- Create: `ios/NerraKeys/Console/ConsoleStore.swift`
- Modify: `ios/NerraKeys/Console/ConsoleProbe.swift` (add `wake`)
- Test: `ios/NerraKeysTests/ConsoleRegistrationTests.swift`, `ios/NerraKeysTests/ConsoleStoreTests.swift`

**Interfaces:**
- Consumes: Tasks 1 and 3.
- Produces:
  - `struct RegisteredConsole: Codable, Equatable, Sendable { var nickname: String; var address: ConsoleAddress; let hostID: String /* server_mac as 12 lowercase hex */; let accountID: PSNAccountID; let registKey: Data /* all 16 bytes of rp_regist_key */; let rpKeyType: UInt32; let rpKey: Data /* 16 */; var wakeCredential: UInt64? }`. `wakeCredential` parses the bytes of `registKey` before the first zero (or all 16) as hex, nil if not hex.
  - `enum ConsoleRegistration { static func register(address: ConsoleAddress, accountID: PSNAccountID, pin: PairingPIN) async -> Result<RegisteredConsole, RegistrationError> }` filling `ChiakiRegistInfo` like Veyra: `target = CHIAKI_TARGET_PS5_1`, `host`, `broadcast = false`, `psn_online_id = nil`, `psn_account_id`, `pin`, `holepunch_info = nil`. `nickname` comes from `server_nickname`. `chiaki_regist_stop` and `chiaki_regist_fini` run on every path; the `host` C string outlives the registration.
  - `enum RegistrationError: Error, Equatable { case failed, canceled, couldNotStart(code: Int32) }`
  - `struct ConsoleStore: Sendable { init(service: String = "io.github.notajb.nerrakeys.consoles"); func load() -> [RegisteredConsole]; func save(_ c: RegisteredConsole) throws /* replaces same hostID */; func remove(hostID: String) throws }`. One Keychain item (account `consoles`) holding the JSON array.
  - `extension ConsoleProbe { static func wake(_ console: RegisteredConsole) async -> Bool }` using `chiaki_discovery_wakeup(log, nil, address, credential, true)`; false when `wakeCredential` is nil or chiaki fails.

- [ ] **Step 1: Write the failing tests**

```swift
// ConsoleRegistrationTests
func testRegistrationWithNoConsoleFailsAndSavesNothing() async {
    let store = ConsoleStore(service: "io.github.notajb.nerrakeys.tests.\(UUID())")
    let start = ContinuousClock.now
    let result = await ConsoleRegistration.register(address: ConsoleAddress("127.0.0.1")!,
        accountID: PSNAccountID(decimal: "1")!, pin: PairingPIN("12345678")!)
    XCTAssertEqual(result, .failure(.failed))
    XCTAssertLessThan(ContinuousClock.now - start, .seconds(6))
    XCTAssertEqual(store.load(), [])
}
func testWakeCredentialFromPaddedKey() {
    XCTAssertEqual(console(registKey: Data("1a2b3c4d".utf8) + Data(count: 8)).wakeCredential, 0x1a2b3c4d)
}
func testWakeCredentialFromFullKey() {
    XCTAssertEqual(console(registKey: Data("0123456789abcdef".utf8)).wakeCredential, 0x0123456789abcdef)
}
func testWakeCredentialRejectsNonHex() {
    XCTAssertNil(console(registKey: Data("zz".utf8) + Data(count: 14)).wakeCredential)
}

// ConsoleStoreTests (each test uses a unique service and removes it in tearDown)
func testSaveLoadRoundTrip() throws {
    try store.save(sample)
    XCTAssertEqual(store.load(), [sample])
}
func testSaveReplacesSameHostID() throws {
    try store.save(sample)
    var moved = sample; moved.address = ConsoleAddress("192.168.1.99")!
    try store.save(moved)
    XCTAssertEqual(store.load(), [moved])
}
func testRemove() throws {
    try store.save(sample); try store.remove(hostID: sample.hostID)
    XCTAssertEqual(store.load(), [])
}
```

`console(registKey:)` and `sample` are test helpers building a `RegisteredConsole` with fixed values. If the simulator Keychain refuses the unsigned test host (`errSecMissingEntitlement`, -34018), stop and report it: do not fall back to UserDefaults.

- [ ] **Step 2: Run tests to verify they fail** — Codemagic. Expected: `Cannot find 'ConsoleRegistration' in scope`.
- [ ] **Step 3: Implement the four pieces.** The registration callback, like the probe's, copies `ChiakiRegisteredHost` fields into Swift values on chiaki's thread and resumes a continuation exactly once.
- [ ] **Step 4: Run tests to verify they pass** — Codemagic. Expected: 0 failures.
- [ ] **Step 5: Commit** — `git commit -m "Register with the console PIN, save it in the Keychain, wake it"`

### Task 5: Setup flow and console screen

**Files:**
- Create: `ios/NerraKeys/PSN/PSNLoginView.swift` (`WKWebView` sheet)
- Create: `ios/NerraKeys/Console/ConsoleSetupView.swift`
- Create: `ios/NerraKeys/Console/ConsoleHomeView.swift`
- Create: `ios/NerraKeys/Console/ConsoleModel.swift` (`@Observable @MainActor final class`)
- Modify: `ios/NerraKeys/App/RootView.swift`
- Modify: `ios/project.yml` (add `WebKit.framework` to the app's sdk dependencies)
- Modify: `docs/ios/INSTALL.md` (new "Connect your console" section)
- Test: `ios/NerraKeysTests/ConsoleModelTests.swift`

**Interfaces:**
- Consumes: everything above.
- Produces: `ConsoleModel` with `var step: SetupStep` (`.account, .address, .pin, .done`), `var consoles: [RegisteredConsole]`, `var status: [String: ConsoleStatus]` keyed by hostID, `var message: String?`, and `func useAccount(_:)`, `func submitAddress(_ text: String) async`, `func submitPIN(_ text: String) async`, `func refresh() async`, `func wake(_:) async`. It takes the store, probe, registration and PSN client as injected closures so tests can stub them.

Screens (landscape, dark, no Sony branding):
1. **Account:** "Sign in to PSN" opens `PSNLoginView`, which loads `PSNLoginAttempt.authorizeURL` in a non-persistent `WKWebsiteDataStore` and cancels any navigation whose URL `code(from:)` accepts, then calls `PSNClient`. A "Enter account ID instead" field takes the 12-character ID for when Sony's page won't load.
2. **Address:** an IP field with a hint ("Settings > Network > Connection Status on the console"). Submitting probes it; `.notFound` shows "Couldn't find a console at 192.168.1.20. Check the address, that the console is on, and that Local Network is on for Nerra Keys in iPhone Settings."
3. **PIN:** "On the console: Settings > System > Remote Play > Link Device", then an 8-digit field. Failure shows "Pairing failed. Check the PIN and that the console still shows it."
4. **Home:** one row per saved console with its nickname, status (Ready, Asleep, Offline) refreshed on appear, a Wake button when asleep, and Remove. A Stream button is present but disabled with "Coming next" until Phase 1c.

- [ ] **Step 1: Write the failing tests** (stubs injected; no network)

```swift
func testBadAddressShowsMessageAndStaysOnStep() async {
    let m = ConsoleModel.stubbed(accountID: PSNAccountID(decimal: "1")!)
    await m.submitAddress("ps5.local")
    XCTAssertEqual(m.step, .address)
    XCTAssertEqual(m.message, "Enter the console's IPv4 address, like 192.168.1.20.")
}
func testNotFoundAddressStaysOnStep() async {
    let m = ConsoleModel.stubbed(accountID: PSNAccountID(decimal: "1")!, probe: { _ in .notFound })
    await m.submitAddress("192.168.1.20")
    XCTAssertEqual(m.step, .address)
    XCTAssertTrue(m.message!.hasPrefix("Couldn't find a console at 192.168.1.20."))
}
func testFoundAddressMovesToPIN() async {
    let m = ConsoleModel.stubbed(accountID: PSNAccountID(decimal: "1")!, probe: { _ in .ready(name: "PS5", hostID: "abc") })
    await m.submitAddress("192.168.1.20")
    XCTAssertEqual(m.step, .pin)
}
func testSuccessfulPairingSavesAndFinishes() async {
    let saved = Saved()
    let m = ConsoleModel.stubbed(accountID: PSNAccountID(decimal: "1")!, probe: { _ in .ready(name: "PS5", hostID: "abc") },
                                 register: { _, _, _ in .success(.sample) }, save: { saved.items.append($0) })
    await m.submitAddress("192.168.1.20"); await m.submitPIN("1234 5678")
    XCTAssertEqual(m.step, .done)
    XCTAssertEqual(saved.items, [.sample])
}
func testFailedPairingSavesNothing() async {
    let saved = Saved()
    let m = ConsoleModel.stubbed(accountID: PSNAccountID(decimal: "1")!, probe: { _ in .ready(name: "PS5", hostID: "abc") },
                                 register: { _, _, _ in .failure(.failed) }, save: { saved.items.append($0) })
    await m.submitAddress("192.168.1.20"); await m.submitPIN("12345678")
    XCTAssertEqual(m.step, .pin)
    XCTAssertEqual(saved.items, [])
}
```

- [ ] **Step 2: Run tests to verify they fail** — Codemagic. Expected: `Cannot find 'ConsoleModel' in scope`.
- [ ] **Step 3: Implement the model, views and `RootView`** (setup when no console is saved, otherwise home), add WebKit to `project.yml`, write the INSTALL.md section.
- [ ] **Step 4: Run tests to verify they pass** — Codemagic. Expected: 0 failures, `check-ipa: OK`.
- [ ] **Step 5: Commit** — `git commit -m "Add console setup flow and home screen"`
- [ ] **Step 6: On-device check (Arren, after SideStore refresh):** sign in to PSN, type the PS5's IP, pair with the PIN; force-quit and relaunch to see the console listed as Ready; put the PS5 in rest mode and see Asleep, tap Wake and see Ready within about 30 seconds. Record the result in the PR.
