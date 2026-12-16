//
//  SessionSafetyTests.swift
//  EsimplifiedSDK
//

import Testing
import Foundation
@testable import EsimplifiedSDK

final class ReentrantTokenRefresher: TokenRefresher, @unchecked Sendable {

    let client = LockedBox<HTTPClient?>(nil)
    let innerFailure = LockedBox<Error?>(nil)
    let calls = AtomicCounter()

    private struct Ignored: Decodable {}

    func refreshTokens() async throws -> RefreshedTokens {
        _ = calls.incrementAndGet()
        do {
            let _: Ignored? = try await client.value?.fetch(endpoint: .countries)
        } catch {
            innerFailure.value = error
            throw error
        }
        return RefreshedTokens(accessToken: "hook-access", refreshToken: "hook-refresh", expiresInSeconds: 3600)
    }
}

final class ClosureTokenRefresher: TokenRefresher, @unchecked Sendable {

    private let body: @Sendable () async throws -> RefreshedTokens

    init(_ body: @escaping @Sendable () async throws -> RefreshedTokens) {
        self.body = body
    }

    func refreshTokens() async throws -> RefreshedTokens {
        try await body()
    }
}

final class NeverReturningTokenRefresher: TokenRefresher, @unchecked Sendable {

    private let lock = NSLock()
    private var waiting: [CheckedContinuation<Void, Never>] = []
    let calls = AtomicCounter()

    func refreshTokens() async throws -> RefreshedTokens {
        _ = calls.incrementAndGet()
        await withCheckedContinuation { continuation in
            lock.lock()
            waiting.append(continuation)
            lock.unlock()
        }
        return RefreshedTokens(accessToken: "too-late", refreshToken: "too-late", expiresInSeconds: 3600)
    }

    func release() {
        lock.lock()
        let pending = waiting
        waiting = []
        lock.unlock()
        pending.forEach { $0.resume() }
    }
}

final class ClearThrowingSessionProvider: SessionProvider, @unchecked Sendable {

    func saveAuthState(_ state: AuthState) throws {}
    func getAuthState() -> AuthState {
        .authenticated(accessToken: "a", refreshToken: "r", expiresAt: Date().addingTimeInterval(3600))
    }
    func getAccessToken() -> String? { "a" }
    func getRefreshToken() -> String? { "r" }
    func clearSession() throws {
        throw NSError(domain: "keychain", code: -25308)
    }
}

final class SaveRefusingStorageProvider: MockStorageProvider {

    var refusesSaves = false

    override func save(_ value: String, forKey key: String) throws {
        if refusesSaves {
            throw NSError(domain: "keychain", code: -25308)
        }
        try super.save(value, forKey: key)
    }
}

final class SplitTokenSessionProvider: SessionProvider, @unchecked Sendable {

    private let lock = NSLock()
    private var accessToken: String?
    private var refreshToken: String?
    private var expiresAt = Date()
    private var failures = 0

    init(accessToken: String?, refreshToken: String?) {
        self.accessToken = accessToken
        self.refreshToken = refreshToken
    }

    var authenticationFailedCalls: Int {
        lock.lock(); defer { lock.unlock() }
        return failures
    }

    func saveAuthState(_ state: AuthState) throws {
        lock.lock(); defer { lock.unlock() }
        accessToken = state.accessToken
        refreshToken = state.refreshToken
        if case .authenticated(_, _, let expiry) = state {
            expiresAt = expiry
        }
    }

    func getAuthState() -> AuthState {
        lock.lock(); defer { lock.unlock() }
        guard let accessToken, let refreshToken else { return .unauthenticated }
        return .authenticated(accessToken: accessToken, refreshToken: refreshToken, expiresAt: expiresAt)
    }

    func getAccessToken() -> String? {
        lock.lock(); defer { lock.unlock() }
        return accessToken
    }

    func getRefreshToken() -> String? {
        lock.lock(); defer { lock.unlock() }
        return refreshToken
    }

    func clearSession() throws {
        lock.lock(); defer { lock.unlock() }
        accessToken = nil
        refreshToken = nil
    }

    func onAuthenticationFailed() {
        lock.lock(); defer { lock.unlock() }
        failures += 1
    }
}

extension NetworkSuite {

    private struct SafetyPayload: Decodable {
        let count: Int
    }

    private func safetyConfig() -> SdkConfig {
        SdkConfig(environment: .staging, clientName: "acme", clientId: "the-client", clientSecret: "the-secret")
    }

    private func signedInAs(_ name: String, expiresIn: TimeInterval = 3600) -> AuthState {
        .authenticated(accessToken: "\(name)-access", refreshToken: "\(name)-refresh", expiresAt: Date().addingTimeInterval(expiresIn))
    }

    private func safetySdk(
        session: SessionProvider? = nil,
        storage: StorageProvider? = nil,
        hook: TokenRefresher? = nil
    ) -> EsimplifiedSdk {
        EsimplifiedSdk.initialize(
            config: safetyConfig(),
            storageProvider: storage ?? MockStorageProvider(),
            sessionProvider: session,
            tokenRefresher: hook,
            urlSession: MockSession.make(),
            hookTimeout: HTTPClient.defaultHookTimeout
        )
    }

    private func json(_ url: URL, _ status: Int, _ body: String) -> (HTTPURLResponse, Data?) {
        let response = HTTPURLResponse(url: url, statusCode: status, httpVersion: "HTTP/1.1", headerFields: ["Content-Type": "application/json"])!
        return (response, Data(body.utf8))
    }

    private func serveEsimsOfTheSignedInCustomer(login: LockedBox<String>? = nil, firstEsimsDelay: TimeInterval = 0) {
        let esimCalls = AtomicCounter()
        MockURLProtocol.handler = { [self] request in
            guard let url = request.url else { throw URLError(.badURL) }
            if url.path.contains("/auth/token") {
                let name = login?.value ?? "nobody"
                return json(url, 200, #"{"access_token":"\#(name)-access","expires_in":3600,"token_type":"Bearer","scope":"all","refresh_token":"\#(name)-refresh","user":{"customer_id":"\#(name)","email":"\#(name)@example.com"}}"#)
            }
            if url.path.contains("delete-account") || request.httpMethod == "DELETE" {
                return json(url, 200, #"{"deleted":true}"#)
            }
            if url.path.contains("marketing") {
                return json(url, 200, #"{"promos":[]}"#)
            }
            if firstEsimsDelay > 0, esimCalls.incrementAndGet() == 1 {
                Thread.sleep(forTimeInterval: firstEsimsDelay)
            }
            let header = request.value(forHTTPHeaderField: "Authorization") ?? ""
            let owner = header.hasPrefix("Bearer ") ? String(header.dropFirst("Bearer ".count).dropLast("-access".count)) : "nobody"
            return json(url, 200, #"{"count":1,"results":[{"iccid":"esim-of-\#(owner)"}]}"#)
        }
    }

    private func esimRequests() -> Int {
        MockURLProtocol.capturedRequests.filter { $0.url?.path.contains("/customer/esims") == true }.count
    }

    private func finishes<T: Sendable>(within seconds: TimeInterval, _ operation: @escaping @Sendable () async -> T) async -> T? {
        let box = LockedBox<T?>(nil)
        let task = Task { box.value = await operation() }
        let deadline = Date().addingTimeInterval(seconds)
        while box.value == nil, Date() < deadline {
            try? await Task.sleep(nanoseconds: 20_000_000)
        }
        task.cancel()
        return box.value
    }

    // MARK: - H1

    @Test("Cache: logout drops the cached reads, so the next customer never sees them")
    func logoutClearsTheCache() async throws {
        MockURLProtocol.reset()
        serveEsimsOfTheSignedInCustomer()
        let session = RecordingSessionProvider(initial: signedInAs("anna"))
        let sdk = safetySdk(session: session)

        #expect(try await sdk.esimsRepository.fetchEsims(archivedEsims: false).first?.iccid == "esim-of-anna")
        try sdk.authRepository.logout()
        try session.saveAuthState(signedInAs("ben"))

        #expect(try await sdk.esimsRepository.fetchEsims(archivedEsims: false).first?.iccid == "esim-of-ben")
        #expect(esimRequests() == 2)
    }

    @Test("Cache: deleteAccount drops the cached reads")
    func deleteAccountClearsTheCache() async throws {
        MockURLProtocol.reset()
        serveEsimsOfTheSignedInCustomer()
        let session = RecordingSessionProvider(initial: signedInAs("anna"))
        let sdk = safetySdk(session: session)

        _ = try await sdk.esimsRepository.fetchEsims(archivedEsims: false)
        _ = try await sdk.authRepository.deleteAccount()
        try session.saveAuthState(signedInAs("ben"))

        #expect(try await sdk.esimsRepository.fetchEsims(archivedEsims: false).first?.iccid == "esim-of-ben")
    }

    @Test("Cache: a session replaced directly through the session provider drops the cached reads")
    func sessionReplacedThroughTheProviderClearsTheCache() async throws {
        MockURLProtocol.reset()
        serveEsimsOfTheSignedInCustomer()
        let sdk = safetySdk()

        try sdk.sessionProvider.saveAuthState(signedInAs("anna"))
        #expect(try await sdk.esimsRepository.fetchEsims(archivedEsims: false).first?.iccid == "esim-of-anna")
        try sdk.sessionProvider.clearSession()
        try sdk.sessionProvider.saveAuthState(signedInAs("ben"))

        #expect(try await sdk.esimsRepository.fetchEsims(archivedEsims: false).first?.iccid == "esim-of-ben")
    }

    @Test("Cache: a login for a different customer drops the cached reads")
    func loginForAnotherCustomerClearsTheCache() async throws {
        MockURLProtocol.reset()
        let login = LockedBox("anna")
        serveEsimsOfTheSignedInCustomer(login: login)
        let sdk = safetySdk(session: RecordingSessionProvider())

        _ = try await sdk.authRepository.login(email: "anna@example.com", password: "pw")
        #expect(try await sdk.esimsRepository.fetchEsims(archivedEsims: false).first?.iccid == "esim-of-anna")
        login.value = "ben"
        _ = try await sdk.authRepository.login(email: "ben@example.com", password: "pw")

        #expect(try await sdk.esimsRepository.fetchEsims(archivedEsims: false).first?.iccid == "esim-of-ben")
    }

    @Test("Cache: a login for a different customer whose tokens cannot be stored still drops the cached reads")
    func loginForAnotherCustomerThatCannotBeStoredClearsTheCache() async throws {
        MockURLProtocol.reset()
        let login = LockedBox("anna")
        serveEsimsOfTheSignedInCustomer(login: login)
        let storage = SaveRefusingStorageProvider()
        let sdk = safetySdk(storage: storage)

        _ = try await sdk.authRepository.login(email: "anna@example.com", password: "pw")
        #expect(try await sdk.esimsRepository.fetchEsims(archivedEsims: false).first?.iccid == "esim-of-anna")
        login.value = "ben"
        storage.refusesSaves = true
        await #expect(throws: SdkError.self) {
            _ = try await sdk.authRepository.login(email: "ben@example.com", password: "pw")
        }

        let sentAs = sdk.sessionProvider.getAccessToken()?.replacingOccurrences(of: "-access", with: "") ?? "nobody"
        let shown = try await sdk.esimsRepository.fetchEsims(archivedEsims: false).first?.iccid
        #expect(shown == "esim-of-\(sentAs)", "the SDK sends the token of \(sentAs) and served \(shown ?? "nothing")")
    }

    @Test("Cache: a login an app's own session provider cannot save still serves the customer whose session it kept")
    func loginTheAppCannotSaveKeepsServingItsSession() async throws {
        MockURLProtocol.reset()
        let login = LockedBox("ben")
        serveEsimsOfTheSignedInCustomer(login: login)
        let session = SaveThrowingSessionProvider(initial: signedInAs("anna"))
        let sdk = safetySdk(session: session)

        #expect(try await sdk.esimsRepository.fetchEsims(archivedEsims: false).first?.iccid == "esim-of-anna")
        await #expect(throws: SdkError.self) {
            _ = try await sdk.authRepository.login(email: "ben@example.com", password: "pw")
        }

        #expect(try await sdk.esimsRepository.fetchEsims(archivedEsims: false).first?.iccid == "esim-of-anna")
        #expect(session.getAccessToken() == "anna-access")
    }

    @Test("Cache: a login or a refresh for the same customer keeps the cached reads")
    func sameCustomerKeepsTheCache() async throws {
        MockURLProtocol.reset()
        let login = LockedBox("anna")
        serveEsimsOfTheSignedInCustomer(login: login)
        let sdk = safetySdk(session: RecordingSessionProvider())

        _ = try await sdk.authRepository.login(email: "anna@example.com", password: "pw")
        _ = try await sdk.esimsRepository.fetchEsims(archivedEsims: false)
        _ = try await sdk.authRepository.login(email: "anna@example.com", password: "pw")
        _ = try await sdk.authRepository.refreshSession()
        _ = try await sdk.esimsRepository.fetchEsims(archivedEsims: false)

        #expect(esimRequests() == 1)
    }

    @Test("Cache: a refreshSession that returns a different customer drops the cached reads")
    func refreshForAnotherCustomerClearsTheCache() async throws {
        MockURLProtocol.reset()
        let login = LockedBox("anna")
        serveEsimsOfTheSignedInCustomer(login: login)
        let sdk = safetySdk(session: RecordingSessionProvider())

        _ = try await sdk.authRepository.login(email: "anna@example.com", password: "pw")
        _ = try await sdk.esimsRepository.fetchEsims(archivedEsims: false)
        login.value = "ben"
        _ = try await sdk.authRepository.refreshSession()

        #expect(try await sdk.esimsRepository.fetchEsims(archivedEsims: false).first?.iccid == "esim-of-ben")
    }

    @Test("Cache: a rejected refresh drops the cached reads even when the app keeps the tokens")
    func authenticationFailureClearsTheCache() async throws {
        MockURLProtocol.reset()
        let rejecting = LockedBox(false)
        MockURLProtocol.handler = { [self] request in
            guard let url = request.url else { throw URLError(.badURL) }
            if url.path.contains("/auth/token") {
                return json(url, 400, #"{"error":"invalid_grant"}"#)
            }
            if rejecting.value {
                return json(url, 401, "{}")
            }
            return json(url, 200, #"{"count":1,"results":[{"iccid":"esim-of-anna"}]}"#)
        }
        let session = RecordingSessionProvider(initial: signedInAs("anna"))
        let sdk = safetySdk(session: session)

        _ = try await sdk.esimsRepository.fetchEsims(archivedEsims: false)
        rejecting.value = true
        await #expect(throws: SdkError.self) {
            _ = try await sdk.ordersRepository.fetchOrders(withLoyaltyPoints: false)
        }
        let afterwards = await sdk.esimsRepository.fetchEsimsResult(archivedEsims: false)

        #expect(session.authenticationFailedCalls == 1)
        #expect(afterwards.value.isEmpty)
        #expect(afterwards.isStale == false)
    }

    @Test("Cache: a read that started before the session ended is not stored for the next customer")
    func readInFlightAcrossALogoutIsNotStored() async throws {
        MockURLProtocol.reset()
        serveEsimsOfTheSignedInCustomer(firstEsimsDelay: 0.3)
        let session = RecordingSessionProvider(initial: signedInAs("anna"))
        let sdk = safetySdk(session: session)

        let slowRead = Task { try await sdk.esimsRepository.fetchEsims(archivedEsims: false) }
        try await Task.sleep(nanoseconds: 100_000_000)
        try sdk.authRepository.logout()
        try session.saveAuthState(signedInAs("ben"))
        _ = try await slowRead.value

        #expect(try await sdk.esimsRepository.fetchEsims(archivedEsims: false).first?.iccid == "esim-of-ben")
        #expect(esimRequests() == 2)
    }

    @Test("Cache: clearAllCaches clears every cached read, the promos included")
    func clearAllCachesClearsMarketingToo() async throws {
        MockURLProtocol.reset()
        serveEsimsOfTheSignedInCustomer()
        let sdk = safetySdk(session: RecordingSessionProvider(initial: signedInAs("anna")))

        _ = try await sdk.marketingRepository.fetchPromos(language: "en")
        _ = try await sdk.esimsRepository.fetchEsims(archivedEsims: false)
        await sdk.clearAllCaches()
        _ = try await sdk.marketingRepository.fetchPromos(language: "en")
        _ = try await sdk.esimsRepository.fetchEsims(archivedEsims: false)

        #expect(MockURLProtocol.capturedRequests.filter { $0.url?.path.contains("marketing") == true }.count == 2)
        #expect(esimRequests() == 2)
    }

    // MARK: - H2

    @Test("Default session: a rejected refresh ends the stored session")
    func rejectedRefreshEndsTheDefaultSession() async throws {
        MockURLProtocol.reset()
        MockURLProtocol.handler = MockSession.sequence([
            (statusCode: 401, json: nil),
            (statusCode: 400, json: #"{"error":"invalid_grant"}"#)
        ])
        let storage = MockStorageProvider()
        let sdk = safetySdk(storage: storage)
        try sdk.sessionProvider.saveAuthState(signedInAs("anna"))

        await #expect(throws: SdkError.self) {
            _ = try await sdk.ordersRepository.fetchOrders(withLoyaltyPoints: false)
        }

        #expect(sdk.sessionProvider.getAuthState() == .unauthenticated)
        #expect(storage.store.isEmpty)
    }

    // MARK: - H3

    @Test("Token hook: a hook that never returns fails the request after the timeout and keeps the session")
    func hookTimesOut() async throws {
        MockURLProtocol.reset()
        MockURLProtocol.handler = MockSession.emptyResponse(statusCode: 401)
        let hook = NeverReturningTokenRefresher()
        defer { hook.release() }
        let session = RecordingSessionProvider(initial: signedInAs("anna"))
        let client = HTTPClient(config: safetyConfig(), sessionProvider: session, tokenRefresher: hook, session: MockSession.make(), hookTimeout: 0.2)

        let failure = await finishes(within: 3) { () -> Error? in
            do {
                let _: SafetyPayload = try await client.fetch(endpoint: .countries)
                return nil
            } catch {
                return error
            }
        }

        guard case .unknown(let underlying)? = failure as? SdkError else {
            Issue.record("expected a retryable SdkError.unknown, got \(String(describing: failure))")
            return
        }
        #expect((underlying as? URLError)?.code == .timedOut)
        #expect(session.authenticationFailedCalls == 0)
        #expect(session.getAuthState().isAuthenticated)
        #expect(session.saveAuthStateCalls.isEmpty)
    }

    @Test("Token hook: the default timeout is 60 seconds, the same as a normal request")
    func defaultHookTimeoutIsSixtySeconds() {
        #expect(HTTPClient.defaultHookTimeout == 60)
        #expect(HTTPClient.makeDefaultSessionConfiguration().timeoutIntervalForRequest == HTTPClient.defaultHookTimeout)
    }

    @Test("Token hook: a cancelled request stops waiting for the hook, which carries on for the others")
    func cancelledWaiterStopsWaiting() async throws {
        MockURLProtocol.reset()
        MockURLProtocol.handler = { request in
            guard let url = request.url else { throw URLError(.badURL) }
            let accepted = request.value(forHTTPHeaderField: "Authorization") == "Bearer hook-access"
            let response = HTTPURLResponse(url: url, statusCode: accepted ? 200 : 401, httpVersion: "HTTP/1.1", headerFields: nil)!
            return (response, accepted ? Data(#"{"count":42}"#.utf8) : nil)
        }
        let hook = ScriptedTokenRefresher(
            .success(RefreshedTokens(accessToken: "hook-access", refreshToken: "hook-refresh", expiresInSeconds: 3600)),
            delay: 1.0
        )
        let session = RecordingSessionProvider(initial: signedInAs("anna"))
        let client = HTTPClient(config: safetyConfig(), sessionProvider: session, tokenRefresher: hook, session: MockSession.make())

        let started = Date()
        let cancelled = Task { () -> Error? in
            do {
                let _: SafetyPayload = try await client.fetch(endpoint: .countries)
                return nil
            } catch {
                return error
            }
        }
        let patient = Task { () -> Int? in
            let payload: SafetyPayload? = try? await client.fetch(endpoint: .countries)
            return payload?.count
        }
        try await Task.sleep(nanoseconds: 200_000_000)
        cancelled.cancel()
        let failure = await cancelled.value
        let waited = Date().timeIntervalSince(started)

        #expect(failure is CancellationError, "got \(String(describing: failure))")
        #expect(waited < 0.7, "the cancelled request waited \(waited)s for the hook")
        #expect(await patient.value == 42)
        #expect(hook.calls == 1)
    }

    @Test("Token hook: an SDK call made from inside the hook fails at once with an SdkError, never a deadlock")
    func sdkCallInsideTheHookFailsFast() async throws {
        MockURLProtocol.reset()
        MockURLProtocol.handler = MockSession.emptyResponse(statusCode: 401)
        let hook = ReentrantTokenRefresher()
        let session = RecordingSessionProvider(initial: signedInAs("anna"))
        let client = HTTPClient(config: safetyConfig(), sessionProvider: session, tokenRefresher: hook, session: MockSession.make())
        hook.client.value = client

        let failure = await finishes(within: 3) { () -> Error? in
            do {
                let _: SafetyPayload = try await client.fetch(endpoint: .countries)
                return nil
            } catch {
                return error
            }
        }

        #expect(failure != nil, "the request never finished: the hook is deadlocked on its own SDK call")
        #expect(hook.innerFailure.value is SdkError, "got \(String(describing: hook.innerFailure.value))")
        #expect(hook.calls.current() == 1)
    }

    @Test("Token hook: a task the hook started can call the SDK once the hook has returned")
    func taskStartedByTheHookCanCallTheSdkOnceTheHookReturned() async throws {
        MockURLProtocol.reset()
        MockURLProtocol.handler = { [self] request in
            guard let url = request.url else { throw URLError(.badURL) }
            let accepted = request.value(forHTTPHeaderField: "Authorization") == "Bearer hook-access"
            return json(url, accepted ? 200 : 401, accepted ? #"{"count":42}"# : "{}")
        }
        let client = LockedBox<HTTPClient?>(nil)
        let lateCall = LockedBox<Task<String, Never>?>(nil)
        let hook = ClosureTokenRefresher {
            lateCall.value = Task {
                try? await Task.sleep(nanoseconds: 300_000_000)
                do {
                    let payload: SafetyPayload? = try await client.value?.fetch(endpoint: .countries)
                    return payload?.count == 42 ? "succeeded" : "returned nothing"
                } catch {
                    return "failed: \(error.localizedDescription)"
                }
            }
            return RefreshedTokens(accessToken: "hook-access", refreshToken: "hook-refresh", expiresInSeconds: 3600)
        }
        let session = RecordingSessionProvider(initial: signedInAs("anna"))
        let sdkClient = HTTPClient(config: safetyConfig(), sessionProvider: session, tokenRefresher: hook, session: MockSession.make())
        client.value = sdkClient

        let first: SafetyPayload = try await sdkClient.fetch(endpoint: .countries)
        let late = await lateCall.value?.value

        #expect(first.count == 42)
        #expect(late == "succeeded")
    }

    @Test("Token hook: a task the hook started and waits for cannot call the SDK, it fails at once and never deadlocks")
    func taskTheHookWaitsForCannotCallTheSdk() async throws {
        MockURLProtocol.reset()
        MockURLProtocol.handler = MockSession.emptyResponse(statusCode: 401)
        let client = LockedBox<HTTPClient?>(nil)
        let innerFailure = LockedBox<Error?>(nil)
        let hook = ClosureTokenRefresher {
            let inner = Task { () -> Error? in
                do {
                    let _: SafetyPayload? = try await client.value?.fetch(endpoint: .countries)
                    return nil
                } catch {
                    return error
                }
            }
            innerFailure.value = await inner.value
            return RefreshedTokens(accessToken: "hook-access", refreshToken: "hook-refresh", expiresInSeconds: 3600)
        }
        let session = RecordingSessionProvider(initial: signedInAs("anna"))
        let sdkClient = HTTPClient(config: safetyConfig(), sessionProvider: session, tokenRefresher: hook, session: MockSession.make())
        client.value = sdkClient

        let finished = await finishes(within: 3) { () -> Bool in
            let _: SafetyPayload? = try? await sdkClient.fetch(endpoint: .countries)
            return true
        }

        #expect(finished == true, "the request never finished: the hook is deadlocked on the SDK call of its own task")
        #expect(innerFailure.value is SdkError, "got \(String(describing: innerFailure.value))")
    }

    // MARK: - H4

    @Test("Token hook: tokens that arrive after the customer signed out are discarded")
    func lateHookResultDoesNotResurrectTheSession() async throws {
        MockURLProtocol.reset()
        MockURLProtocol.handler = MockSession.emptyResponse(statusCode: 401)
        let hook = ScriptedTokenRefresher(
            .success(RefreshedTokens(accessToken: "hook-access", refreshToken: "hook-refresh", expiresInSeconds: 3600)),
            delay: 0.3
        )
        let session = RecordingSessionProvider(initial: signedInAs("anna"))
        let client = HTTPClient(config: safetyConfig(), sessionProvider: session, tokenRefresher: hook, session: MockSession.make())

        let request = Task { () -> Error? in
            do {
                let _: SafetyPayload = try await client.fetch(endpoint: .countries)
                return nil
            } catch {
                return error
            }
        }
        try await Task.sleep(nanoseconds: 100_000_000)
        try session.clearSession()
        let failure = await request.value

        #expect(session.getAuthState() == .unauthenticated)
        #expect(session.saveAuthStateCalls.isEmpty)
        #expect(session.tokenRefreshedCalls.isEmpty)
        #expect(session.authenticationFailedCalls == 0)
        guard case .authenticationRequired? = failure as? SdkError else {
            Issue.record("expected authenticationRequired, got \(String(describing: failure))")
            return
        }
    }

    @Test("Refresh: tokens that arrive after another session was saved do not overwrite it")
    func lateRefreshDoesNotOverwriteANewSession() async throws {
        MockURLProtocol.reset()
        let server = SingleUseTokenServer(validAccessTokens: ["ben-access"], refreshToken: "anna-refresh", refreshDelay: 0.3)
        MockURLProtocol.handler = server.handler(successJson: #"{"count":42}"#)
        let session = RecordingSessionProvider(initial: signedInAs("anna"))
        let client = HTTPClient(config: safetyConfig(), sessionProvider: session, session: MockSession.make())

        let request = Task { () -> Int? in
            let payload: SafetyPayload? = try? await client.fetch(endpoint: .countries)
            return payload?.count
        }
        try await Task.sleep(nanoseconds: 100_000_000)
        try session.saveAuthState(signedInAs("ben"))
        let count = await request.value

        #expect(session.getAccessToken() == "ben-access")
        #expect(session.getRefreshToken() == "ben-refresh")
        #expect(session.tokenRefreshedCalls.isEmpty)
        #expect(count == 42)
    }

    @Test("A request the server rejected is not sent again as the customer who signed in meanwhile")
    func rejectedRequestIsNotResentAsAnotherCustomer() async throws {
        MockURLProtocol.reset()
        let login = LockedBox("anna")
        MockURLProtocol.handler = { [self] request in
            guard let url = request.url else { throw URLError(.badURL) }
            if url.path.contains("/auth/token") {
                let name = login.value
                return json(url, 200, #"{"access_token":"\#(name)-access","expires_in":3600,"token_type":"Bearer","scope":"all","refresh_token":"\#(name)-refresh","user":{"customer_id":"\#(name)","email":"\#(name)@example.com"}}"#)
            }
            if request.value(forHTTPHeaderField: "Authorization") == "Bearer anna-access" {
                Thread.sleep(forTimeInterval: 0.4)
                return json(url, 401, #"{"detail":"Token expired"}"#)
            }
            return json(url, 200, #"{"count":1,"results":[{"iccid":"esim-of-ben"}]}"#)
        }
        let sdk = safetySdk(session: RecordingSessionProvider())
        _ = try await sdk.authRepository.login(email: "anna@example.com", password: "pw")

        let request = Task { () -> Result<String?, Error> in
            do {
                return .success(try await sdk.esimsRepository.fetchEsims(archivedEsims: false).first?.iccid)
            } catch {
                return .failure(error)
            }
        }
        try await Task.sleep(nanoseconds: 100_000_000)
        login.value = "ben"
        _ = try await sdk.authRepository.login(email: "ben@example.com", password: "pw")
        let outcome = await request.value

        let sentAsBen = MockURLProtocol.capturedRequests.filter {
            $0.url?.path.contains("/customer/esims") == true && $0.value(forHTTPHeaderField: "Authorization") == "Bearer ben-access"
        }.count
        #expect(sentAsBen == 0)
        guard case .failure(let failure) = outcome, case .authenticationRequired? = failure as? SdkError else {
            Issue.record("expected authenticationRequired, got \(outcome)")
            return
        }
        #expect(sdk.sessionProvider.getAccessToken() == "ben-access")
    }

    @Test("A request waiting on a renewal is not sent as the customer who signed in meanwhile")
    func waitingRequestIsNotSentAsAnotherCustomer() async throws {
        MockURLProtocol.reset()
        MockURLProtocol.handler = { [self] request in
            guard let url = request.url else { throw URLError(.badURL) }
            if url.path.contains("/auth/token") {
                Thread.sleep(forTimeInterval: 0.3)
                return json(url, 200, #"{"access_token":"anna-access-2","expires_in":3600,"token_type":"Bearer","scope":"all","refresh_token":"anna-refresh-2"}"#)
            }
            return json(url, 200, #"{"count":42}"#)
        }
        let session = RecordingSessionProvider(initial: signedInAs("anna", expiresIn: 30))
        let client = HTTPClient(config: safetyConfig(), sessionProvider: session, session: MockSession.make())
        client.scope.sessionStarted(customer: "anna", accessToken: "anna-access", lifetime: 3600)

        let request = Task { () -> Result<Int, Error> in
            do {
                let payload: SafetyPayload = try await client.fetch(endpoint: .countries)
                return .success(payload.count)
            } catch {
                return .failure(error)
            }
        }
        try await Task.sleep(nanoseconds: 100_000_000)
        try session.saveAuthState(signedInAs("ben"))
        client.scope.sessionStarted(customer: "ben", accessToken: "ben-access", lifetime: 3600)
        let outcome = await request.value

        let sentAsBen = MockURLProtocol.capturedRequests.filter {
            $0.value(forHTTPHeaderField: "Authorization") == "Bearer ben-access"
        }.count
        #expect(sentAsBen == 0)
        guard case .failure(let failure) = outcome, case .authenticationRequired? = failure as? SdkError else {
            Issue.record("expected authenticationRequired, got \(outcome)")
            return
        }
        #expect(session.getAccessToken() == "ben-access")
    }

    @Test("Token hook: a hook that fails after another session was saved does not sign that session out")
    func lateHookFailureDoesNotEndANewSession() async throws {
        MockURLProtocol.reset()
        MockURLProtocol.handler = MockSession.emptyResponse(statusCode: 401)
        let hook = ScriptedTokenRefresher(.failure(PartnerRefusedTheSession()), delay: 0.3)
        let session = SignOutOnFailureSessionProvider(initial: signedInAs("anna"))
        let client = HTTPClient(config: safetyConfig(), sessionProvider: session, tokenRefresher: hook, session: MockSession.make())

        let request = Task { () -> Void in
            let _: SafetyPayload? = try? await client.fetch(endpoint: .countries)
        }
        try await Task.sleep(nanoseconds: 100_000_000)
        try session.saveAuthState(signedInAs("ben"))
        await request.value

        #expect(session.authenticationFailedCalls == 0)
        #expect(session.getAccessToken() == "ben-access")
    }

    // MARK: - M3

    @Test("Token hook: a two minute token from the hook is not renewed before every request")
    func shortHookTokenIsNotRenewedEveryRequest() async throws {
        MockURLProtocol.reset()
        MockURLProtocol.handler = MockSession.jsonResponse(json: #"{"count":42}"#)
        let hook = ScriptedTokenRefresher(.success(RefreshedTokens(accessToken: "hook-access", refreshToken: "hook-refresh", expiresInSeconds: 120)))
        let session = RecordingSessionProvider(initial: signedInAs("anna", expiresIn: 60))
        let client = HTTPClient(config: safetyConfig(), sessionProvider: session, tokenRefresher: hook, session: MockSession.make())

        for _ in 0..<3 {
            let _: SafetyPayload = try await client.fetch(endpoint: .countries)
        }

        #expect(hook.calls == 1)
    }

    @Test("Refresh: a two minute token from auth/token is not renewed before every request")
    func shortEndpointTokenIsNotRenewedEveryRequest() async throws {
        MockURLProtocol.reset()
        let tokenCalls = AtomicCounter()
        MockURLProtocol.handler = { [self] request in
            guard let url = request.url else { throw URLError(.badURL) }
            if url.path.contains("/auth/token") {
                let issue = tokenCalls.incrementAndGet()
                return json(url, 200, #"{"access_token":"access-\#(issue)","expires_in":120,"token_type":"Bearer","scope":"all","refresh_token":"refresh-\#(issue)"}"#)
            }
            return json(url, 200, #"{"count":42}"#)
        }
        let session = RecordingSessionProvider(initial: signedInAs("anna", expiresIn: 60))
        let client = HTTPClient(config: safetyConfig(), sessionProvider: session, session: MockSession.make())

        for _ in 0..<3 {
            let _: SafetyPayload = try await client.fetch(endpoint: .countries)
        }

        #expect(tokenCalls.current() == 1)
    }

    @Test("Token hook: a short-lived token is renewed once it is inside the last fifth of its life")
    func shortTokenIsRenewedInItsLastFifth() async throws {
        MockURLProtocol.reset()
        MockURLProtocol.handler = MockSession.jsonResponse(json: #"{"count":42}"#)
        let hook = ScriptedTokenRefresher(.success(RefreshedTokens(accessToken: "hook-access", refreshToken: "hook-refresh", expiresInSeconds: 2)))
        let session = RecordingSessionProvider(initial: signedInAs("anna", expiresIn: 60))
        let client = HTTPClient(config: safetyConfig(), sessionProvider: session, tokenRefresher: hook, session: MockSession.make())

        let _: SafetyPayload = try await client.fetch(endpoint: .countries)
        let _: SafetyPayload = try await client.fetch(endpoint: .countries)
        #expect(hook.calls == 1)
        try await Task.sleep(nanoseconds: 1_700_000_000)
        let _: SafetyPayload = try await client.fetch(endpoint: .countries)

        #expect(hook.calls == 2)
    }

    @Test("Refresh: a token of unknown lifetime is still renewed five minutes before it expires")
    func longTokenKeepsTheFiveMinuteMargin() async throws {
        MockURLProtocol.reset()
        MockURLProtocol.handler = MockSession.jsonResponse(json: #"{"count":42}"#)
        let hook = ScriptedTokenRefresher(.success(RefreshedTokens(accessToken: "hook-access", refreshToken: "hook-refresh", expiresInSeconds: 3600)))
        let fresh = RecordingSessionProvider(initial: signedInAs("anna", expiresIn: 310))
        let due = RecordingSessionProvider(initial: signedInAs("anna", expiresIn: 290))

        let _: SafetyPayload = try await HTTPClient(config: safetyConfig(), sessionProvider: fresh, tokenRefresher: hook, session: MockSession.make()).fetch(endpoint: .countries)
        #expect(hook.calls == 0)
        let _: SafetyPayload = try await HTTPClient(config: safetyConfig(), sessionProvider: due, tokenRefresher: hook, session: MockSession.make()).fetch(endpoint: .countries)
        #expect(hook.calls == 1)
    }

    @Test("Token hook: a 401 that arrives after the hook already failed does not run it or report a sign-out again")
    func late401AfterAFailedHookIsQuiet() async throws {
        MockURLProtocol.reset()
        MockURLProtocol.handler = MockSession.emptyResponse(statusCode: 401)
        let hook = ScriptedTokenRefresher(.failure(PartnerRefusedTheSession()))
        let session = RecordingSessionProvider(initial: signedInAs("anna"))
        let client = HTTPClient(config: safetyConfig(), sessionProvider: session, tokenRefresher: hook, session: MockSession.make())

        for _ in 0..<3 {
            do {
                let _: SafetyPayload = try await client.fetch(endpoint: .countries)
                Issue.record("Expected throw")
            } catch {
                guard case .authenticationRequired? = error as? SdkError else {
                    Issue.record("expected authenticationRequired, got \(error)")
                    continue
                }
            }
        }

        #expect(hook.calls == 1)
        #expect(session.authenticationFailedCalls == 1)
    }

    @Test("Refresh: a rejected refresh is reported once, also when the app signs out in onAuthenticationFailed")
    func rejectedRefreshIsReportedOncePerSession() async throws {
        MockURLProtocol.reset()
        let tokenCalls = AtomicCounter()
        MockURLProtocol.handler = { [self] request in
            guard let url = request.url else { throw URLError(.badURL) }
            if url.path.contains("/auth/token") {
                _ = tokenCalls.incrementAndGet()
                return json(url, 400, #"{"error":"invalid_grant"}"#)
            }
            return json(url, 401, "{}")
        }
        let session = SignOutOnFailureSessionProvider(initial: signedInAs("anna"))
        let client = HTTPClient(config: safetyConfig(), sessionProvider: session, session: MockSession.make())

        for _ in 0..<3 {
            await #expect(throws: SdkError.self) {
                let _: SafetyPayload = try await client.fetch(endpoint: .countries)
            }
        }

        #expect(session.authenticationFailedCalls == 1)
        #expect(tokenCalls.current() == 1)
    }

    @Test("Token hook: the session can be signed in again with the same tokens after a failed hook")
    func sameTokensCanSignInAgainAfterAFailure() async throws {
        MockURLProtocol.reset()
        let rejecting = LockedBox(true)
        MockURLProtocol.handler = { [self] request in
            guard let url = request.url else { throw URLError(.badURL) }
            return rejecting.value ? json(url, 401, "{}") : json(url, 200, #"{"count":42}"#)
        }
        let hook = ScriptedTokenRefresher(.failure(PartnerRefusedTheSession()))
        let session = SignOutOnFailureSessionProvider(initial: signedInAs("anna"))
        let client = HTTPClient(config: safetyConfig(), sessionProvider: session, tokenRefresher: hook, session: MockSession.make())

        await #expect(throws: SdkError.self) {
            let _: SafetyPayload = try await client.fetch(endpoint: .countries)
        }
        rejecting.value = false
        try session.saveAuthState(signedInAs("anna"))
        let payload: SafetyPayload = try await client.fetch(endpoint: .countries)

        #expect(payload.count == 42)
    }

    @Test("Token hook: a hook that returns the access token it was asked to replace runs once, not once per waiting request")
    func hookReturningTheSameTokenDoesNotLoop() async throws {
        MockURLProtocol.reset()
        MockURLProtocol.handler = MockSession.emptyResponse(statusCode: 401)
        let hook = ScriptedTokenRefresher(
            .success(RefreshedTokens(accessToken: "anna-access", refreshToken: "anna-refresh", expiresInSeconds: 3600)),
            delay: 0.2
        )
        let session = RecordingSessionProvider(initial: signedInAs("anna"))
        let client = HTTPClient(config: safetyConfig(), sessionProvider: session, tokenRefresher: hook, session: MockSession.make())

        let statuses = await withTaskGroup(of: Int?.self) { group in
            for _ in 0..<5 {
                group.addTask {
                    do {
                        let _: SafetyPayload = try await client.fetch(endpoint: .countries)
                        return nil
                    } catch {
                        return (error as? SdkError)?.statusCode
                    }
                }
            }
            var collected: [Int?] = []
            for await status in group {
                collected.append(status)
            }
            return collected
        }

        #expect(statuses == Array(repeating: 401, count: 5))
        #expect(hook.calls == 1)
        #expect(session.authenticationFailedCalls == 0)
    }

    @Test("Refresh: requests waiting on a refresh that fails share that one failure")
    func waitersShareOneFailedRefresh() async throws {
        MockURLProtocol.reset()
        let tokenCalls = AtomicCounter()
        MockURLProtocol.handler = { [self] request in
            guard let url = request.url else { throw URLError(.badURL) }
            if url.path.contains("/auth/token") {
                _ = tokenCalls.incrementAndGet()
                Thread.sleep(forTimeInterval: 0.2)
                return json(url, 503, "{}")
            }
            return json(url, 401, "{}")
        }
        let session = RecordingSessionProvider(initial: signedInAs("anna"))
        let client = HTTPClient(config: safetyConfig(), sessionProvider: session, session: MockSession.make())

        let statuses = await withTaskGroup(of: Int?.self) { group in
            for _ in 0..<5 {
                group.addTask {
                    do {
                        let _: SafetyPayload = try await client.fetch(endpoint: .countries)
                        return nil
                    } catch {
                        return (error as? SdkError)?.statusCode
                    }
                }
            }
            var collected: [Int?] = []
            for await status in group {
                collected.append(status)
            }
            return collected
        }

        #expect(statuses == Array(repeating: 503, count: 5))
        #expect(tokenCalls.current() == 1)
        #expect(session.authenticationFailedCalls == 0)
        #expect(session.getAuthState().isAuthenticated)
    }

    // MARK: - M5

    @Test("Errors: a body that cannot be encoded fails with an SdkError")
    func unencodableBodyIsAnSdkError() async throws {
        MockURLProtocol.reset()
        MockURLProtocol.handler = MockSession.jsonResponse(json: #"{"count":42}"#)
        let session = RecordingSessionProvider(initial: signedInAs("anna"))
        let client = HTTPClient(config: safetyConfig(), sessionProvider: session, session: MockSession.make())

        do {
            let _: SafetyPayload = try await client.fetch(endpoint: .payments, method: .POST, body: ["amount": Double.infinity])
            Issue.record("Expected throw")
        } catch {
            #expect(error is SdkError, "got \(type(of: error)): \(error)")
        }
        #expect(MockURLProtocol.capturedRequests.isEmpty)
    }

    @Test("Errors: a session provider that cannot save the login fails with an SdkError")
    func failingLoginSaveIsAnSdkError() async throws {
        MockURLProtocol.reset()
        MockURLProtocol.handler = MockSession.jsonResponse(json: #"{"access_token":"a","expires_in":3600,"token_type":"Bearer","scope":"all","refresh_token":"r"}"#)
        let session = SaveThrowingSessionProvider(initial: .unauthenticated)
        let sdk = safetySdk(session: session)

        do {
            _ = try await sdk.authRepository.login(email: "anna@example.com", password: "pw")
            Issue.record("Expected throw")
        } catch {
            #expect(error is SdkError, "got \(type(of: error)): \(error)")
        }
        do {
            _ = try await sdk.authRepository.loginWithProvider(
                firstName: "A", lastName: "B", fullName: "A B", email: "anna@example.com",
                provider: .apple, providerAccountId: "id", idToken: "token"
            )
            Issue.record("Expected throw")
        } catch {
            #expect(error is SdkError, "got \(type(of: error)): \(error)")
        }
    }

    @Test("Errors: a session provider that cannot save refreshed tokens fails with an SdkError and keeps the session")
    func failingRefreshSaveIsAnSdkError() async throws {
        MockURLProtocol.reset()
        let server = SingleUseTokenServer(refreshToken: "anna-refresh")
        MockURLProtocol.handler = server.handler(successJson: #"{"count":42}"#)
        let session = SaveThrowingSessionProvider(initial: signedInAs("anna", expiresIn: 60))
        let client = HTTPClient(config: safetyConfig(), sessionProvider: session, session: MockSession.make())

        do {
            let _: SafetyPayload = try await client.fetch(endpoint: .countries)
            Issue.record("Expected throw")
        } catch {
            #expect(error is SdkError, "got \(type(of: error)): \(error)")
        }
        #expect(session.authenticationFailedCalls == 0)
    }

    @Test("Errors: a session provider that cannot clear the session fails logout and deleteAccount with an SdkError")
    func failingClearIsAnSdkError() async throws {
        MockURLProtocol.reset()
        MockURLProtocol.handler = MockSession.jsonResponse(json: #"{"deleted":true}"#)
        let sdk = safetySdk(session: ClearThrowingSessionProvider())

        #expect(throws: SdkError.self) {
            try sdk.authRepository.logout()
        }
        do {
            _ = try await sdk.authRepository.deleteAccount()
            Issue.record("Expected throw")
        } catch {
            #expect(error is SdkError, "got \(type(of: error)): \(error)")
        }
    }

    // MARK: - M8

    @Test("refreshSession: with a token hook it calls the hook, not auth/token")
    func refreshSessionUsesTheHook() async throws {
        MockURLProtocol.reset()
        MockURLProtocol.handler = MockSession.jsonResponse(statusCode: 500, json: "{}")
        let hook = ScriptedTokenRefresher(.success(RefreshedTokens(accessToken: "hook-access", refreshToken: "hook-refresh", expiresInSeconds: 3600)))
        let session = RecordingSessionProvider(initial: signedInAs("anna"))
        let sdk = safetySdk(session: session, hook: hook)

        let response = try await sdk.authRepository.refreshSession()

        #expect(response.accessToken == "hook-access")
        #expect(response.refreshToken == "hook-refresh")
        #expect(response.tokenExpiresIn == 3600)
        #expect(hook.calls == 1)
        #expect(MockURLProtocol.capturedRequests.isEmpty)
        #expect(session.getAccessToken() == "hook-access")
        #expect(session.tokenRefreshedCalls.count == 1)
    }

    @Test("refreshSession: a rejected refresh token ends the session and throws the backend's error")
    func refreshSessionRejectionEndsTheSession() async throws {
        MockURLProtocol.reset()
        MockURLProtocol.handler = MockSession.jsonResponse(statusCode: 400, json: #"{"error":"invalid_grant","error_description":"Invalid refresh token"}"#)
        let session = RecordingSessionProvider(initial: signedInAs("anna"))
        let sdk = safetySdk(session: session)

        do {
            _ = try await sdk.authRepository.refreshSession()
            Issue.record("Expected throw")
        } catch {
            guard case .apiError(let statusCode, _, _)? = error as? SdkError else {
                Issue.record("expected the backend's apiError, got \(error)")
                return
            }
            #expect(statusCode == 400)
        }
        #expect(session.authenticationFailedCalls == 1)
    }

    @Test("A request whose automatic refresh is rejected still fails with authenticationRequired")
    func automaticRefreshRejectionIsAuthenticationRequired() async throws {
        MockURLProtocol.reset()
        MockURLProtocol.handler = MockSession.jsonResponse(statusCode: 400, json: #"{"error":"invalid_grant"}"#)
        let session = RecordingSessionProvider(initial: signedInAs("anna", expiresIn: -60))
        let sdk = safetySdk(session: session)

        do {
            _ = try await sdk.esimsRepository.fetchEsims(archivedEsims: false)
            Issue.record("Expected throw")
        } catch {
            guard case .authenticationRequired? = error as? SdkError else {
                Issue.record("expected authenticationRequired, got \(error)")
                return
            }
        }
        #expect(session.authenticationFailedCalls == 1)
    }

    @Test("refreshSession: a server error keeps the session and throws the apiError")
    func refreshSessionServerErrorKeepsTheSession() async throws {
        MockURLProtocol.reset()
        MockURLProtocol.handler = MockSession.jsonResponse(statusCode: 503, json: "{}")
        let session = RecordingSessionProvider(initial: signedInAs("anna"))
        let sdk = safetySdk(session: session)

        do {
            _ = try await sdk.authRepository.refreshSession()
            Issue.record("Expected throw")
        } catch {
            #expect((error as? SdkError)?.statusCode == 503)
        }
        #expect(session.authenticationFailedCalls == 0)
        #expect(session.getAuthState().isAuthenticated)
    }

    @Test("refreshSession: calls made at the same time share one refresh and never replay the refresh token")
    func concurrentRefreshSessionCallsShareOneRefresh() async throws {
        MockURLProtocol.reset()
        let server = SingleUseTokenServer(refreshToken: "anna-refresh", refreshDelay: 0.2)
        MockURLProtocol.handler = server.handler(successJson: #"{"count":42}"#)
        let session = RecordingSessionProvider(initial: signedInAs("anna"))
        let sdk = safetySdk(session: session)

        let tokens = await withTaskGroup(of: String?.self) { group in
            for _ in 0..<4 {
                group.addTask { try? await sdk.authRepository.refreshSession().accessToken }
            }
            var collected: [String?] = []
            for await token in group {
                collected.append(token)
            }
            return collected
        }

        #expect(tokens == Array(repeating: "access-1", count: 4))
        #expect(server.tokenEndpointCalls == 1)
        #expect(session.authenticationFailedCalls == 0)
    }

    @Test("refreshSession: a provider holding only a refresh token still signs in with it, as a Face ID login does")
    func refreshSessionWorksWithOnlyARefreshToken() async throws {
        MockURLProtocol.reset()
        let server = SingleUseTokenServer(refreshToken: "biometric-refresh")
        MockURLProtocol.handler = server.handler(successJson: #"{"count":42}"#)
        let session = SplitTokenSessionProvider(accessToken: nil, refreshToken: "biometric-refresh")
        let sdk = safetySdk(session: session)

        let response = try await sdk.authRepository.refreshSession()

        #expect(response.accessToken == "access-1")
        #expect(session.getAccessToken() == "access-1")
        #expect(session.getRefreshToken() == "refresh-1")
        #expect(session.authenticationFailedCalls == 0)
    }

    @Test("refreshSession: asking again after a rejection tries the server again")
    func refreshSessionTriesAgainAfterARejection() async throws {
        MockURLProtocol.reset()
        let rejecting = LockedBox(true)
        MockURLProtocol.handler = { [self] request in
            guard let url = request.url else { throw URLError(.badURL) }
            if rejecting.value {
                return json(url, 403, "{}")
            }
            return json(url, 200, #"{"access_token":"next-access","expires_in":3600,"token_type":"Bearer","scope":"all","refresh_token":"next-refresh"}"#)
        }
        let session = SplitTokenSessionProvider(accessToken: nil, refreshToken: "biometric-refresh")
        let sdk = safetySdk(session: session)

        await #expect(throws: SdkError.self) {
            _ = try await sdk.authRepository.refreshSession()
        }
        rejecting.value = false
        let response = try await sdk.authRepository.refreshSession()

        #expect(response.accessToken == "next-access")
        #expect(session.authenticationFailedCalls == 1)
    }

    @Test("Refresh: a provider holding only a refresh token still renews before a signed-in request")
    func refreshTokenOnlyProviderRenewsBeforeSending() async throws {
        MockURLProtocol.reset()
        let server = SingleUseTokenServer(refreshToken: "kept-refresh")
        MockURLProtocol.handler = server.handler(successJson: #"{"count":42}"#)
        let session = SplitTokenSessionProvider(accessToken: nil, refreshToken: "kept-refresh")
        let client = HTTPClient(config: safetyConfig(), sessionProvider: session, session: MockSession.make())

        let payload: SafetyPayload = try await client.fetch(endpoint: .countries)

        #expect(payload.count == 42)
        #expect(server.tokenEndpointCalls == 1)
        #expect(session.authenticationFailedCalls == 0)
    }

    @Test("Token hook: a session with no refresh token is still renewed before a request, not after a 401")
    func hookRenewsASessionWithoutARefreshTokenBeforeSending() async throws {
        MockURLProtocol.reset()
        MockURLProtocol.handler = { [self] request in
            guard let url = request.url else { throw URLError(.badURL) }
            let accepted = request.value(forHTTPHeaderField: "Authorization") == "Bearer hook-access"
            return json(url, accepted ? 200 : 401, accepted ? #"{"count":42}"# : "{}")
        }
        let hook = ScriptedTokenRefresher(.success(RefreshedTokens(accessToken: "hook-access", refreshToken: "hook-refresh", expiresInSeconds: 3600)))
        let session = SplitTokenSessionProvider(accessToken: "old-access", refreshToken: nil)
        let client = HTTPClient(config: safetyConfig(), sessionProvider: session, tokenRefresher: hook, session: MockSession.make())

        let payload: SafetyPayload = try await client.fetch(endpoint: .countries)

        #expect(payload.count == 42)
        #expect(hook.calls == 1)
        #expect(MockURLProtocol.capturedRequests.filter { $0.value(forHTTPHeaderField: "Authorization") == "Bearer old-access" }.isEmpty)
    }

    @Test("Token hook: a signed-out request with a hook is still sent without asking the hook")
    func signedOutRequestWithAHookIsSentAsBefore() async throws {
        MockURLProtocol.reset()
        MockURLProtocol.handler = MockSession.jsonResponse(json: #"{"count":42}"#)
        let hook = ScriptedTokenRefresher(.success(RefreshedTokens(accessToken: "hook-access", refreshToken: "hook-refresh", expiresInSeconds: 3600)))
        let client = HTTPClient(config: safetyConfig(), sessionProvider: RecordingSessionProvider(), tokenRefresher: hook, session: MockSession.make())

        let payload: SafetyPayload = try await client.fetch(endpoint: .countries)

        #expect(payload.count == 42)
        #expect(hook.calls == 0)
        #expect(MockURLProtocol.capturedRequests.first?.value(forHTTPHeaderField: "Authorization")?.hasPrefix("Basic ") == true)
    }

    @Test("Token hook: refreshSession called from inside the hook fails at once with an SdkError")
    func refreshSessionInsideTheHookFailsFast() async throws {
        MockURLProtocol.reset()
        MockURLProtocol.handler = MockSession.emptyResponse(statusCode: 401)
        let failure = LockedBox<Error?>(nil)
        let client = LockedBox<HTTPClient?>(nil)
        let hook = ClosureTokenRefresher {
            do {
                _ = try await client.value?.refreshSession()
            } catch {
                failure.value = error
            }
            return RefreshedTokens(accessToken: "hook-access", refreshToken: "hook-refresh", expiresInSeconds: 3600)
        }
        let session = RecordingSessionProvider(initial: signedInAs("anna"))
        let made = HTTPClient(config: safetyConfig(), sessionProvider: session, tokenRefresher: hook, session: MockSession.make())
        client.value = made

        let finished = await finishes(within: 3) { () -> Bool in
            let _: SafetyPayload? = try? await made.fetch(endpoint: .countries)
            return true
        }

        #expect(finished == true)
        #expect(failure.value is SdkError, "got \(String(describing: failure.value))")
    }

    @Test("Token hook: requests waiting on a hook that times out share that one failure")
    func waitersShareOneHookTimeout() async throws {
        MockURLProtocol.reset()
        MockURLProtocol.handler = MockSession.emptyResponse(statusCode: 401)
        let hook = NeverReturningTokenRefresher()
        defer { hook.release() }
        let session = RecordingSessionProvider(initial: signedInAs("anna"))
        let client = HTTPClient(config: safetyConfig(), sessionProvider: session, tokenRefresher: hook, session: MockSession.make(), hookTimeout: 0.3)

        let timedOut = await withTaskGroup(of: Bool.self) { group in
            for _ in 0..<4 {
                group.addTask {
                    do {
                        let _: SafetyPayload = try await client.fetch(endpoint: .countries)
                        return false
                    } catch {
                        guard case .unknown(let underlying)? = error as? SdkError else { return false }
                        return (underlying as? URLError)?.code == .timedOut
                    }
                }
            }
            var collected: [Bool] = []
            for await result in group {
                collected.append(result)
            }
            return collected
        }

        #expect(timedOut == Array(repeating: true, count: 4))
        #expect(hook.calls.current() == 1)
        #expect(session.authenticationFailedCalls == 0)
    }

    // MARK: - Low

    @Test("Payments: the default session sends the signed-in customer's email")
    func defaultSessionSendsTheCustomersEmail() async throws {
        MockURLProtocol.reset()
        MockURLProtocol.handler = { [self] request in
            guard let url = request.url else { throw URLError(.badURL) }
            if url.path.contains("/auth/token") {
                return json(url, 200, #"{"access_token":"anna-access","expires_in":3600,"token_type":"Bearer","scope":"all","refresh_token":"anna-refresh","user":{"customer_id":"anna","email":"anna@example.com"}}"#)
            }
            return json(url, 500, "{}")
        }
        let storage = MockStorageProvider()
        let sdk = safetySdk(storage: storage)

        _ = try await sdk.authRepository.login(email: "anna@example.com", password: "pw")
        _ = try? await sdk.paymentsRepository.fetchPayment(
            transactionType: .buy, packageTypeId: 1, iccid: nil, autoTopUp: false, savePaymentDetail: false, loyaltyPointsAmount: nil
        )

        let body = try #require(MockURLProtocol.capturedBodies.last.flatMap { $0 })
        let sent = try JSONSerialization.jsonObject(with: body) as? [String: Any]
        #expect((sent?["customer"] as? [String: Any])?["email"] as? String == "anna@example.com")
        #expect(DefaultSessionProvider(storage: storage).getUserEmail() == "anna@example.com")
    }

    @Test("Payments: an app's own session provider is asked for the email exactly as before")
    func ownSessionProviderEmailIsUnchanged() async throws {
        MockURLProtocol.reset()
        MockURLProtocol.handler = MockSession.jsonResponse(statusCode: 500, json: "{}")
        let sdk = safetySdk(session: RecordingSessionProvider(initial: signedInAs("anna")))

        _ = try? await sdk.paymentsRepository.fetchPayment(
            transactionType: .buy, packageTypeId: 1, iccid: nil, autoTopUp: false, savePaymentDetail: false, loyaltyPointsAmount: nil
        )

        let body = try #require(MockURLProtocol.capturedBodies.last.flatMap { $0 })
        let sent = try JSONSerialization.jsonObject(with: body) as? [String: Any]
        #expect((sent?["customer"] as? [String: Any])?["email"] as? String == "")
    }

    @Test("Orders: fetchOrder tries again when the order cannot be read yet and returns the order once it can")
    func fetchOrderRetriesAfterADecodingError() async throws {
        MockURLProtocol.reset()
        MockURLProtocol.handler = MockSession.sequence([
            (statusCode: 200, json: "[]"),
            (statusCode: 200, json: "[]"),
            (statusCode: 200, json: OrderDetailJSON.make())
        ])
        let session = RecordingSessionProvider(initial: signedInAs("anna"))
        let client = HTTPClient(config: safetyConfig(), sessionProvider: session, session: MockSession.make())
        let pauses = LockedBox<[Duration]>([])
        let repo = OrdersRepositoryImpl(client: client, cache: SdkCache(), retryPause: { pauses.value.append($0) })

        let order = try await repo.fetchOrder(orderUUID: "order-1")

        #expect(order.isFulfilled)
        #expect(MockURLProtocol.capturedRequests.count == 3)
        #expect(pauses.value == [.milliseconds(1500), .milliseconds(1500)])
    }

    @Test("Orders: fetchOrder gives up with the decoding error after five unreadable replies")
    func fetchOrderGivesUpAfterFiveDecodingErrors() async throws {
        MockURLProtocol.reset()
        MockURLProtocol.handler = MockSession.jsonResponse(json: "[]")
        let session = RecordingSessionProvider(initial: signedInAs("anna"))
        let client = HTTPClient(config: safetyConfig(), sessionProvider: session, session: MockSession.make())
        let repo = OrdersRepositoryImpl(client: client, cache: SdkCache(), retryPause: { _ in })

        do {
            _ = try await repo.fetchOrder(orderUUID: "order-1")
            Issue.record("Expected throw")
        } catch {
            guard case .decodingError? = error as? SdkError else {
                Issue.record("expected decodingError, got \(error)")
                return
            }
        }
        #expect(MockURLProtocol.capturedRequests.count == 5)
    }
}
