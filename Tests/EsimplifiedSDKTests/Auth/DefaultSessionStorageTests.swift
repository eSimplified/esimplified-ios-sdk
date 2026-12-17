//
//  DefaultSessionStorageTests.swift
//  EsimplifiedSDK
//

import Testing
import Foundation
import Security
@testable import EsimplifiedSDK

final class FakeKeychain: KeychainOperations, @unchecked Sendable {

    struct Item {
        var data: Data
        var accessible: String?
    }

    private let lock = NSLock()
    private var stored: [String: Item] = [:]
    private var journal: [String] = []
    private var failingReads: OSStatus?
    private var failingDeletes: OSStatus?

    var items: [String: Item] {
        lock.lock(); defer { lock.unlock() }
        return stored
    }

    var log: [String] {
        lock.lock(); defer { lock.unlock() }
        return journal
    }

    func failReads(with status: OSStatus?) {
        lock.lock(); defer { lock.unlock() }
        failingReads = status
    }

    func failDeletes(with status: OSStatus?) {
        lock.lock(); defer { lock.unlock() }
        failingDeletes = status
    }

    func seed(_ value: String, account: String) {
        lock.lock(); defer { lock.unlock() }
        stored[account] = Item(data: Data(value.utf8), accessible: kSecAttrAccessibleAfterFirstUnlock as String)
    }

    func string(_ account: String) -> String? {
        items[account].flatMap { String(data: $0.data, encoding: .utf8) }
    }

    private func account(_ query: [String: Any]) -> String? {
        query[kSecAttrAccount as String] as? String
    }

    func add(_ attributes: [String: Any]) -> OSStatus {
        lock.lock(); defer { lock.unlock() }
        guard let account = account(attributes), let data = attributes[kSecValueData as String] as? Data else { return errSecParam }
        journal.append("add \(account)")
        guard stored[account] == nil else { return errSecDuplicateItem }
        stored[account] = Item(data: data, accessible: attributes[kSecAttrAccessible as String] as? String)
        return errSecSuccess
    }

    func update(_ query: [String: Any], with attributes: [String: Any]) -> OSStatus {
        lock.lock(); defer { lock.unlock() }
        guard let account = account(query) else { return errSecParam }
        journal.append("update \(account)")
        guard stored[account] != nil else { return errSecItemNotFound }
        if let data = attributes[kSecValueData as String] as? Data {
            stored[account]?.data = data
        }
        return errSecSuccess
    }

    func copyMatching(_ query: [String: Any]) -> (status: OSStatus, data: Data?) {
        lock.lock(); defer { lock.unlock() }
        if let failingReads { return (failingReads, nil) }
        guard let account = account(query), let item = stored[account] else { return (errSecItemNotFound, nil) }
        return (errSecSuccess, item.data)
    }

    func delete(_ query: [String: Any]) -> OSStatus {
        lock.lock(); defer { lock.unlock() }
        if let failingDeletes { return failingDeletes }
        guard let account = account(query) else {
            stored.removeAll()
            return errSecSuccess
        }
        journal.append("delete \(account)")
        return stored.removeValue(forKey: account) == nil ? errSecItemNotFound : errSecSuccess
    }
}

@Suite("Default session storage")
struct DefaultSessionStorageTests {

    private let expiry = Date(timeIntervalSince1970: 2_000_000_000)

    private func anna() -> AuthState {
        .authenticated(accessToken: "anna-access", refreshToken: "anna-refresh", expiresAt: expiry)
    }

    private func seedLegacySession(in keychain: FakeKeychain) {
        keychain.seed("old-access", account: "sdk_access_token")
        keychain.seed("old-refresh", account: "sdk_refresh_token")
        keychain.seed(String(expiry.timeIntervalSince1970), account: "sdk_token_expires_at")
    }

    @Test("A session is written as one Keychain item, so the three values can never be half saved")
    func sessionIsOneItem() throws {
        let keychain = FakeKeychain()
        let provider = DefaultSessionProvider(storage: DefaultStorageProvider(keychain: keychain))

        try provider.saveAuthState(anna())

        #expect(keychain.items.count == 1)
        #expect(DefaultSessionProvider(storage: DefaultStorageProvider(keychain: keychain)).getAuthState() == anna())
    }

    @Test("Saving again updates the item in place instead of deleting it first")
    func overwriteUpdatesInPlace() throws {
        let keychain = FakeKeychain()
        let provider = DefaultSessionProvider(storage: DefaultStorageProvider(keychain: keychain))
        try provider.saveAuthState(anna())
        let before = keychain.log.count

        try provider.saveAuthState(.authenticated(accessToken: "next-access", refreshToken: "next-refresh", expiresAt: expiry))

        let overwrite = Array(keychain.log.dropFirst(before))
        #expect(overwrite.contains { $0.hasPrefix("delete") } == false, "\(overwrite)")
        #expect(keychain.items.count == 1)
        #expect(DefaultSessionProvider(storage: DefaultStorageProvider(keychain: keychain)).getAccessToken() == "next-access")
    }

    @Test("New items stay on this device and are readable after the first unlock")
    func newItemsAreThisDeviceOnly() throws {
        let keychain = FakeKeychain()
        let provider = DefaultSessionProvider(storage: DefaultStorageProvider(keychain: keychain))

        try provider.saveAuthState(anna())

        #expect(keychain.items.values.allSatisfy { $0.accessible == kSecAttrAccessibleAfterFirstUnlockThisDeviceOnly as String })
    }

    @Test("A session saved by an older SDK as three items is still signed in after the update")
    func legacySessionIsRead() {
        let keychain = FakeKeychain()
        seedLegacySession(in: keychain)

        let provider = DefaultSessionProvider(storage: DefaultStorageProvider(keychain: keychain))

        #expect(provider.getAuthState() == .authenticated(accessToken: "old-access", refreshToken: "old-refresh", expiresAt: expiry))
    }

    @Test("A legacy session is moved to the single item and the three old items are removed")
    func legacySessionIsMigrated() {
        let keychain = FakeKeychain()
        seedLegacySession(in: keychain)

        _ = DefaultSessionProvider(storage: DefaultStorageProvider(keychain: keychain)).getAuthState()

        #expect(keychain.items.count == 1)
        #expect(keychain.items["sdk_access_token"] == nil)
        #expect(keychain.items["sdk_refresh_token"] == nil)
        #expect(keychain.items["sdk_token_expires_at"] == nil)
        let reopened = DefaultSessionProvider(storage: DefaultStorageProvider(keychain: keychain))
        #expect(reopened.getAuthState() == .authenticated(accessToken: "old-access", refreshToken: "old-refresh", expiresAt: expiry))
    }

    @Test("A legacy session in an app's own storage is read and moved the same way")
    func legacySessionInCustomStorageIsMigrated() {
        let storage = MockStorageProvider()
        storage.store = [
            "sdk_access_token": "old-access",
            "sdk_refresh_token": "old-refresh",
            "sdk_token_expires_at": String(expiry.timeIntervalSince1970)
        ]

        let provider = DefaultSessionProvider(storage: storage)

        #expect(provider.getAuthState() == .authenticated(accessToken: "old-access", refreshToken: "old-refresh", expiresAt: expiry))
        #expect(storage.store.count == 1)
        #expect(DefaultSessionProvider(storage: storage).getAccessToken() == "old-access")
    }

    @Test("A session saved after a legacy one replaces it for good")
    func newSessionWinsOverLegacyItems() throws {
        let keychain = FakeKeychain()
        seedLegacySession(in: keychain)
        let provider = DefaultSessionProvider(storage: DefaultStorageProvider(keychain: keychain))

        try provider.saveAuthState(anna())

        #expect(keychain.items.count == 1)
        #expect(DefaultSessionProvider(storage: DefaultStorageProvider(keychain: keychain)).getAuthState() == anna())
    }

    @Test("A Keychain that cannot be read yet does not sign the customer out: the session is read again later")
    func unreadableKeychainIsReadAgain() throws {
        let keychain = FakeKeychain()
        try DefaultSessionProvider(storage: DefaultStorageProvider(keychain: keychain)).saveAuthState(anna())
        keychain.failReads(with: errSecInteractionNotAllowed)

        let provider = DefaultSessionProvider(storage: DefaultStorageProvider(keychain: keychain))
        #expect(provider.getAuthState() == .unauthenticated)
        keychain.failReads(with: nil)

        #expect(provider.getAuthState() == anna())
        #expect(provider.getAccessToken() == "anna-access")
        #expect(provider.getRefreshToken() == "anna-refresh")
    }

    @Test("An unreadable legacy session is not migrated away or lost")
    func unreadableLegacySessionSurvives() {
        let keychain = FakeKeychain()
        seedLegacySession(in: keychain)
        keychain.failReads(with: errSecInteractionNotAllowed)

        let provider = DefaultSessionProvider(storage: DefaultStorageProvider(keychain: keychain))
        #expect(provider.getAuthState() == .unauthenticated)
        #expect(keychain.items.count == 3)
        keychain.failReads(with: nil)

        #expect(provider.getAccessToken() == "old-access")
    }

    @Test("A missing item is a signed-out customer, and that answer is kept")
    func missingItemIsSignedOut() {
        let keychain = FakeKeychain()
        let provider = DefaultSessionProvider(storage: DefaultStorageProvider(keychain: keychain))

        #expect(provider.getAuthState() == .unauthenticated)
        keychain.seed("ignored", account: "sdk_access_token")
        #expect(provider.getAuthState() == .unauthenticated)
    }

    @Test("clearSession reports a Keychain item it could not delete")
    func clearSessionPropagatesDeleteFailures() throws {
        let keychain = FakeKeychain()
        let provider = DefaultSessionProvider(storage: DefaultStorageProvider(keychain: keychain))
        try provider.saveAuthState(anna())
        keychain.failDeletes(with: errSecInteractionNotAllowed)

        #expect(throws: SdkError.self) {
            try provider.clearSession()
        }
        #expect(provider.getAuthState() == .unauthenticated)
    }

    @Test("clearSession removes the session item and any legacy items")
    func clearSessionRemovesEverything() throws {
        let keychain = FakeKeychain()
        seedLegacySession(in: keychain)
        let provider = DefaultSessionProvider(storage: DefaultStorageProvider(keychain: keychain))

        try provider.clearSession()

        #expect(keychain.items.isEmpty)
        #expect(DefaultSessionProvider(storage: DefaultStorageProvider(keychain: keychain)).getAuthState() == .unauthenticated)
    }

    @Test("onAuthenticationFailed clears the stored session")
    func authenticationFailureClearsTheSession() throws {
        let storage = MockStorageProvider()
        let provider = DefaultSessionProvider(storage: storage)
        try provider.saveAuthState(anna())

        provider.onAuthenticationFailed()

        #expect(provider.getAuthState() == .unauthenticated)
        #expect(storage.store.isEmpty)
        #expect(DefaultSessionProvider(storage: storage).getAuthState() == .unauthenticated)
    }

    @Test("A session saved directly through the provider carries no email from the session before it")
    func directSaveDropsThePreviousEmail() throws {
        let provider = DefaultSessionProvider(storage: MockStorageProvider())
        #expect(provider.getUserEmail() == nil)

        try provider.saveAuthState(anna())

        #expect(provider.getUserEmail() == nil)
    }

    @Test("Saves and reads from many threads at once keep a whole session")
    func concurrentSavesAndReadsStayConsistent() {
        let provider = DefaultSessionProvider(storage: DefaultStorageProvider(keychain: FakeKeychain()))
        let expiry = self.expiry

        DispatchQueue.concurrentPerform(iterations: 4000) { index in
            if index % 3 == 0 {
                try? provider.saveAuthState(.authenticated(accessToken: "access-\(index)", refreshToken: "refresh-\(index)", expiresAt: expiry))
            } else if index % 97 == 0 {
                try? provider.clearSession()
            } else if case .authenticated(let access, let refresh, _) = provider.getAuthState() {
                precondition(access.dropFirst("access-".count) == refresh.dropFirst("refresh-".count))
            }
        }

        if case .authenticated(let access, let refresh, _) = provider.getAuthState() {
            #expect(access.dropFirst("access-".count) == refresh.dropFirst("refresh-".count))
        }
    }
}

@Suite("Verify email response")
struct VerifyEmailResponseTests {

    @Test("newly_verified is read when the server sends it and written back under the same key")
    func newlyVerifiedRoundTrips() throws {
        let json = #"{"email":"anna@example.com","email_verified":true,"newly_verified":true}"#
        let response = try JSONDecoder().decode(VerifyEmailResponse.self, from: Data(json.utf8))

        let encoded = try JSONSerialization.jsonObject(with: JSONEncoder().encode(response)) as? [String: Any]

        #expect(response.email_verified)
        #expect(encoded?["newly_verified"] as? Bool == true)
        #expect(encoded?["email_verified"] as? Bool == true)
        #expect(encoded?["email"] as? String == "anna@example.com")
    }

    @Test("A response without newly_verified still decodes")
    func newlyVerifiedIsOptional() throws {
        let response = try JSONDecoder().decode(VerifyEmailResponse.self, from: Data(#"{"email_verified":true}"#.utf8))
        let encoded = try JSONSerialization.jsonObject(with: JSONEncoder().encode(response)) as? [String: Any]

        #expect(response.email_verified)
        #expect(encoded?["newly_verified"] == nil)
    }
}
