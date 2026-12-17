//
//  TokenHookTests.swift
//  EsimplifiedSDK
//

import Testing
import Foundation
@testable import EsimplifiedSDK

final class ScriptedTokenRefresher: TokenRefresher, @unchecked Sendable {

    private let lock = NSLock()
    private var callCount = 0
    private let delay: TimeInterval
    private let outcome: Result<RefreshedTokens, Error>

    init(_ outcome: Result<RefreshedTokens, Error>, delay: TimeInterval = 0) {
        self.outcome = outcome
        self.delay = delay
    }

    var calls: Int {
        lock.lock(); defer { lock.unlock() }
        return callCount
    }

    private func recordCall() {
        lock.lock(); defer { lock.unlock() }
        callCount += 1
    }

    func refreshTokens() async throws -> RefreshedTokens {
        recordCall()
        if delay > 0 {
            try await Task.sleep(nanoseconds: UInt64(delay * 1_000_000_000))
        }
        return try outcome.get()
    }
}

final class OfflineOnceTokenRefresher: TokenRefresher, @unchecked Sendable {

    private let lock = NSLock()
    private var callCount = 0

    var calls: Int {
        lock.lock(); defer { lock.unlock() }
        return callCount
    }

    func refreshTokens() async throws -> RefreshedTokens {
        lock.lock()
        callCount += 1
        let first = callCount == 1
        lock.unlock()
        if first {
            throw URLError(.notConnectedToInternet)
        }
        return RefreshedTokens(accessToken: "hook-access", refreshToken: "hook-refresh", expiresInSeconds: 3600)
    }
}

struct PartnerRefusedTheSession: Error {}

final class SignOutOnFailureSessionProvider: SessionProvider, @unchecked Sendable {

    private let lock = NSLock()
    private var state: AuthState
    private var failures = 0

    init(initial: AuthState) {
        self.state = initial
    }

    var authenticationFailedCalls: Int {
        lock.lock(); defer { lock.unlock() }
        return failures
    }

    func saveAuthState(_ state: AuthState) throws {
        lock.lock(); defer { lock.unlock() }
        self.state = state
    }

    func getAuthState() -> AuthState {
        lock.lock(); defer { lock.unlock() }
        return state
    }

    func getAccessToken() -> String? {
        lock.lock(); defer { lock.unlock() }
        return state.accessToken
    }

    func getRefreshToken() -> String? {
        lock.lock(); defer { lock.unlock() }
        return state.refreshToken
    }

    func clearSession() throws {
        lock.lock(); defer { lock.unlock() }
        state = .unauthenticated
    }

    func onAuthenticationFailed() {
        lock.lock(); defer { lock.unlock() }
        failures += 1
        state = .unauthenticated
    }
}

extension NetworkSuite {

    private struct HookPayload: Decodable {
        let count: Int
    }

    private func hookConfig() -> SdkConfig {
        SdkConfig(environment: .staging, clientName: "acme", clientId: "the-client", clientSecret: "the-secret")
    }

    private func signedIn(expiresIn: TimeInterval) -> AuthState {
        .authenticated(accessToken: "old-access", refreshToken: "old-refresh", expiresAt: Date().addingTimeInterval(expiresIn))
    }

    private func serveAcceptingOnly(_ authorization: String, seen: LockedBox<[String]>, tokenCalls: LockedBox<Int>) {
        MockURLProtocol.handler = { request in
            guard let url = request.url else { throw URLError(.badURL) }
            if url.path.contains("/auth/token") {
                tokenCalls.value += 1
                let response = HTTPURLResponse(url: url, statusCode: 500, httpVersion: "HTTP/1.1", headerFields: nil)!
                return (response, nil)
            }
            let header = request.value(forHTTPHeaderField: "Authorization") ?? ""
            seen.value.append(header)
            let accepted = header == authorization
            let response = HTTPURLResponse(
                url: url,
                statusCode: accepted ? 200 : 401,
                httpVersion: "HTTP/1.1",
                headerFields: ["Content-Type": "application/json"]
            )!
            return (response, accepted ? Data(#"{"count":42}"#.utf8) : nil)
        }
    }

    @Test("Token hook: a 401 calls the hook instead of auth/token and retries once with the new token")
    func hookReplacesTokenEndpointOn401() async throws {
        MockURLProtocol.reset()
        let seen = LockedBox<[String]>([])
        let tokenCalls = LockedBox(0)
        serveAcceptingOnly("Bearer hook-access", seen: seen, tokenCalls: tokenCalls)
        let hook = ScriptedTokenRefresher(.success(RefreshedTokens(accessToken: "hook-access", refreshToken: "hook-refresh", expiresInSeconds: 3600)))
        let session = RecordingSessionProvider(initial: signedIn(expiresIn: 3600))
        let client = HTTPClient(config: hookConfig(), sessionProvider: session, tokenRefresher: hook, session: MockSession.make())

        let payload: HookPayload = try await client.fetch(endpoint: .countries)

        #expect(payload.count == 42)
        #expect(hook.calls == 1)
        #expect(seen.value == ["Bearer old-access", "Bearer hook-access"])
        #expect(tokenCalls.value == 0)
        #expect(session.authenticationFailedCalls == 0)
    }

    @Test("Token hook: the returned tokens and expiry are saved through the session and reported with onTokenRefreshed")
    func hookTokensAreSavedThroughTheSession() async throws {
        MockURLProtocol.reset()
        let seen = LockedBox<[String]>([])
        serveAcceptingOnly("Bearer hook-access", seen: seen, tokenCalls: LockedBox(0))
        let hook = ScriptedTokenRefresher(.success(RefreshedTokens(accessToken: "hook-access", refreshToken: "hook-refresh", expiresInSeconds: 7200)))
        let session = RecordingSessionProvider(initial: signedIn(expiresIn: 3600))
        let client = HTTPClient(config: hookConfig(), sessionProvider: session, tokenRefresher: hook, session: MockSession.make())
        let before = Date()

        let _: HookPayload = try await client.fetch(endpoint: .countries)

        guard case .authenticated(let access, let refresh, let expiresAt) = session.getAuthState() else {
            Issue.record("the session is no longer signed in")
            return
        }
        #expect(access == "hook-access")
        #expect(refresh == "hook-refresh")
        #expect(expiresAt.timeIntervalSince(before) >= 7199)
        #expect(expiresAt.timeIntervalSince(before) <= 7201)
        #expect(session.saveAuthStateCalls.count == 1)
        #expect(session.tokenRefreshedCalls.count == 1)
        #expect(session.tokenRefreshedCalls.first?.accessToken == "hook-access")
        #expect(session.tokenRefreshedCalls.first?.refreshToken == "hook-refresh")
        #expect(session.tokenRefreshedCalls.first?.tokenExpiresIn == 7200)
    }

    @Test("Token hook: a token about to expire is renewed by the hook before the request")
    func hookRenewsNearExpiryTokenBeforeSending() async throws {
        MockURLProtocol.reset()
        let seen = LockedBox<[String]>([])
        let tokenCalls = LockedBox(0)
        serveAcceptingOnly("Bearer hook-access", seen: seen, tokenCalls: tokenCalls)
        let hook = ScriptedTokenRefresher(.success(RefreshedTokens(accessToken: "hook-access", refreshToken: "hook-refresh", expiresInSeconds: 3600)))
        let session = RecordingSessionProvider(initial: signedIn(expiresIn: 60))
        let client = HTTPClient(config: hookConfig(), sessionProvider: session, tokenRefresher: hook, session: MockSession.make())

        let payload: HookPayload = try await client.fetch(endpoint: .countries)

        #expect(payload.count == 42)
        #expect(hook.calls == 1)
        #expect(seen.value == ["Bearer hook-access"])
        #expect(tokenCalls.value == 0)
    }

    @Test("Token hook: the request is retried once only, so a second 401 fails without another hook call")
    func hookRetriesOnlyOnce() async throws {
        MockURLProtocol.reset()
        let seen = LockedBox<[String]>([])
        serveAcceptingOnly("Bearer never", seen: seen, tokenCalls: LockedBox(0))
        let hook = ScriptedTokenRefresher(.success(RefreshedTokens(accessToken: "hook-access", refreshToken: "hook-refresh", expiresInSeconds: 3600)))
        let session = RecordingSessionProvider(initial: signedIn(expiresIn: 3600))
        let client = HTTPClient(config: hookConfig(), sessionProvider: session, tokenRefresher: hook, session: MockSession.make())

        do {
            let _: HookPayload = try await client.fetch(endpoint: .countries)
            Issue.record("Expected throw")
        } catch {
            #expect((error as? SdkError)?.statusCode == 401)
        }
        #expect(hook.calls == 1)
        #expect(seen.value == ["Bearer old-access", "Bearer hook-access"])
    }

    @Test("Token hook: a hook that throws calls onAuthenticationFailed and fails with authenticationRequired")
    func throwingHookEndsTheSession() async throws {
        MockURLProtocol.reset()
        let tokenCalls = LockedBox(0)
        serveAcceptingOnly("Bearer never", seen: LockedBox([]), tokenCalls: tokenCalls)
        let hook = ScriptedTokenRefresher(.failure(PartnerRefusedTheSession()))
        let session = RecordingSessionProvider(initial: signedIn(expiresIn: 3600))
        let client = HTTPClient(config: hookConfig(), sessionProvider: session, tokenRefresher: hook, session: MockSession.make())

        do {
            let _: HookPayload = try await client.fetch(endpoint: .countries)
            Issue.record("Expected throw")
        } catch {
            guard case .authenticationRequired? = error as? SdkError else {
                Issue.record("expected authenticationRequired, got \(error)")
                return
            }
        }
        #expect(hook.calls == 1)
        #expect(session.authenticationFailedCalls == 1)
        #expect(session.tokenRefreshedCalls.isEmpty)
        #expect(session.saveAuthStateCalls.isEmpty)
        #expect(tokenCalls.value == 0)
    }

    @Test("Token hook: a hook that throws before a near-expiry request also ends the session")
    func throwingHookOnProactiveRenewalEndsTheSession() async throws {
        MockURLProtocol.reset()
        let seen = LockedBox<[String]>([])
        serveAcceptingOnly("Bearer never", seen: seen, tokenCalls: LockedBox(0))
        let hook = ScriptedTokenRefresher(.failure(PartnerRefusedTheSession()))
        let session = RecordingSessionProvider(initial: signedIn(expiresIn: 60))
        let client = HTTPClient(config: hookConfig(), sessionProvider: session, tokenRefresher: hook, session: MockSession.make())

        await #expect(throws: SdkError.self) {
            let _: HookPayload = try await client.fetch(endpoint: .countries)
        }
        #expect(hook.calls == 1)
        #expect(session.authenticationFailedCalls == 1)
        #expect(seen.value.isEmpty)
    }

    @Test("Token hook: a hook that is offline keeps the session and the next request calls it again")
    func offlineHookKeepsTheSession() async throws {
        MockURLProtocol.reset()
        serveAcceptingOnly("Bearer hook-access", seen: LockedBox([]), tokenCalls: LockedBox(0))
        let hook = OfflineOnceTokenRefresher()
        let session = RecordingSessionProvider(initial: signedIn(expiresIn: 3600))
        let client = HTTPClient(config: hookConfig(), sessionProvider: session, tokenRefresher: hook, session: MockSession.make())

        do {
            let _: HookPayload = try await client.fetch(endpoint: .countries)
            Issue.record("Expected throw")
        } catch {
            guard case .noInternetConnection? = error as? SdkError else {
                Issue.record("expected noInternetConnection, got \(error)")
                return
            }
        }
        #expect(session.authenticationFailedCalls == 0)
        #expect(session.getAccessToken() == "old-access")
        #expect(session.getRefreshToken() == "old-refresh")

        let payload: HookPayload = try await client.fetch(endpoint: .countries)
        #expect(payload.count == 42)
        #expect(hook.calls == 2)
        #expect(session.getAccessToken() == "hook-access")
    }

    @Test("Token hook: a hook whose server fails keeps the session", arguments: [
        URLError(.timedOut) as Error,
        URLError(.cannotConnectToHost),
        SdkError.apiError(statusCode: 503, message: "Service Unavailable"),
        SdkError.noInternetConnection,
    ])
    func failingServerKeepsTheSession(failure: Error) async throws {
        MockURLProtocol.reset()
        serveAcceptingOnly("Bearer never", seen: LockedBox([]), tokenCalls: LockedBox(0))
        let hook = ScriptedTokenRefresher(.failure(failure))
        let session = RecordingSessionProvider(initial: signedIn(expiresIn: 3600))
        let client = HTTPClient(config: hookConfig(), sessionProvider: session, tokenRefresher: hook, session: MockSession.make())

        do {
            let _: HookPayload = try await client.fetch(endpoint: .countries)
            Issue.record("Expected throw")
        } catch {
            if case .authenticationRequired? = error as? SdkError {
                Issue.record("\(failure) signed the customer out")
            }
            #expect(error is SdkError)
        }
        #expect(session.authenticationFailedCalls == 0)
        #expect(session.getAccessToken() == "old-access")
    }

    @Test("Token hook: a hook whose server refuses the session ends it", arguments: [
        SdkError.authenticationRequired as Error,
        SdkError.apiError(statusCode: 400, message: "invalid_grant"),
        SdkError.apiError(statusCode: 401, message: "Unauthorized"),
        SdkError.apiError(statusCode: 403, message: "Forbidden"),
        PartnerRefusedTheSession(),
    ])
    func refusingServerEndsTheSession(failure: Error) async throws {
        MockURLProtocol.reset()
        serveAcceptingOnly("Bearer never", seen: LockedBox([]), tokenCalls: LockedBox(0))
        let hook = ScriptedTokenRefresher(.failure(failure))
        let session = RecordingSessionProvider(initial: signedIn(expiresIn: 3600))
        let client = HTTPClient(config: hookConfig(), sessionProvider: session, tokenRefresher: hook, session: MockSession.make())

        do {
            let _: HookPayload = try await client.fetch(endpoint: .countries)
            Issue.record("Expected throw")
        } catch {
            guard case .authenticationRequired? = error as? SdkError else {
                Issue.record("expected authenticationRequired, got \(error)")
                return
            }
        }
        #expect(session.authenticationFailedCalls == 1)
    }

    @Test("Token hook: an empty access token ends the session")
    func emptyHookTokenEndsTheSession() async throws {
        MockURLProtocol.reset()
        serveAcceptingOnly("Bearer never", seen: LockedBox([]), tokenCalls: LockedBox(0))
        let hook = ScriptedTokenRefresher(.success(RefreshedTokens(accessToken: "", refreshToken: "hook-refresh", expiresInSeconds: 3600)))
        let session = RecordingSessionProvider(initial: signedIn(expiresIn: 3600))
        let client = HTTPClient(config: hookConfig(), sessionProvider: session, tokenRefresher: hook, session: MockSession.make())

        do {
            let _: HookPayload = try await client.fetch(endpoint: .countries)
            Issue.record("Expected throw")
        } catch {
            guard case .authenticationRequired? = error as? SdkError else {
                Issue.record("expected authenticationRequired, got \(error)")
                return
            }
        }
        #expect(session.authenticationFailedCalls == 1)
        #expect(session.saveAuthStateCalls.isEmpty)
    }

    @Test("Token hook: a hook that throws CancellationError while the caller is not cancelled fails with an SdkError and keeps the session")
    func cancelledHookKeepsTheSession() async throws {
        MockURLProtocol.reset()
        serveAcceptingOnly("Bearer never", seen: LockedBox([]), tokenCalls: LockedBox(0))
        let hook = ScriptedTokenRefresher(.failure(CancellationError()))
        let session = RecordingSessionProvider(initial: signedIn(expiresIn: 3600))
        let client = HTTPClient(config: hookConfig(), sessionProvider: session, tokenRefresher: hook, session: MockSession.make())

        do {
            let _: HookPayload = try await client.fetch(endpoint: .countries)
            Issue.record("Expected throw")
        } catch {
            guard case .unknown? = error as? SdkError else {
                Issue.record("expected SdkError.unknown, got \(type(of: error)): \(error)")
                return
            }
        }
        #expect(session.authenticationFailedCalls == 0)
        #expect(session.getAuthState().isAuthenticated)
        let result = await cachedRead(SdkCache(), key: "k", forceRefresh: true, cacheTTL: 60) { () async throws -> Int in
            let payload: HookPayload = try await client.fetch(endpoint: .countries)
            return payload.count
        }
        #expect(result.failure != nil)
        #expect(result.failure?.isCancellation == false)
    }

    @Test("Token hook: requests that get a 401 at the same time share one hook call")
    func concurrent401sShareOneHookCall() async throws {
        MockURLProtocol.reset()
        let seen = LockedBox<[String]>([])
        serveAcceptingOnly("Bearer hook-access", seen: seen, tokenCalls: LockedBox(0))
        let hook = ScriptedTokenRefresher(
            .success(RefreshedTokens(accessToken: "hook-access", refreshToken: "hook-refresh", expiresInSeconds: 3600)),
            delay: 0.2
        )
        let session = RecordingSessionProvider(initial: signedIn(expiresIn: 3600))
        let client = HTTPClient(config: hookConfig(), sessionProvider: session, tokenRefresher: hook, session: MockSession.make())

        let counts = await withTaskGroup(of: Int?.self) { group in
            for _ in 0..<5 {
                group.addTask {
                    let payload: HookPayload? = try? await client.fetch(endpoint: .countries)
                    return payload?.count
                }
            }
            var collected: [Int?] = []
            for await count in group {
                collected.append(count)
            }
            return collected
        }

        #expect(counts == Array(repeating: 42, count: 5))
        #expect(hook.calls == 1)
        #expect(session.tokenRefreshedCalls.count == 1)
    }

    @Test("Token hook: requests renewing an expiring token at the same time share one hook call")
    func concurrentExpiringRequestsShareOneHookCall() async throws {
        MockURLProtocol.reset()
        let seen = LockedBox<[String]>([])
        serveAcceptingOnly("Bearer hook-access", seen: seen, tokenCalls: LockedBox(0))
        let hook = ScriptedTokenRefresher(
            .success(RefreshedTokens(accessToken: "hook-access", refreshToken: "hook-refresh", expiresInSeconds: 3600)),
            delay: 0.2
        )
        let session = RecordingSessionProvider(initial: signedIn(expiresIn: 60))
        let client = HTTPClient(config: hookConfig(), sessionProvider: session, tokenRefresher: hook, session: MockSession.make())

        let counts = await withTaskGroup(of: Int?.self) { group in
            for _ in 0..<5 {
                group.addTask {
                    let payload: HookPayload? = try? await client.fetch(endpoint: .countries)
                    return payload?.count
                }
            }
            var collected: [Int?] = []
            for await count in group {
                collected.append(count)
            }
            return collected
        }

        #expect(counts == Array(repeating: 42, count: 5))
        #expect(hook.calls == 1)
        #expect(seen.value.allSatisfy { $0 == "Bearer hook-access" })
    }

    @Test("Token hook: when the shared hook call throws, every waiting request fails with authenticationRequired")
    func concurrent401sShareOneFailingHookCall() async throws {
        MockURLProtocol.reset()
        serveAcceptingOnly("Bearer never", seen: LockedBox([]), tokenCalls: LockedBox(0))
        let hook = ScriptedTokenRefresher(.failure(PartnerRefusedTheSession()), delay: 0.2)
        let session = SignOutOnFailureSessionProvider(initial: signedIn(expiresIn: 3600))
        let client = HTTPClient(config: hookConfig(), sessionProvider: session, tokenRefresher: hook, session: MockSession.make())

        let failures = await withTaskGroup(of: SdkError?.self) { group in
            for _ in 0..<5 {
                group.addTask {
                    do {
                        let _: HookPayload = try await client.fetch(endpoint: .countries)
                        return nil
                    } catch {
                        return error as? SdkError
                    }
                }
            }
            var collected: [SdkError?] = []
            for await failure in group {
                collected.append(failure)
            }
            return collected
        }

        #expect(failures.count == 5)
        #expect(failures.allSatisfy { if case .authenticationRequired? = $0 { return true } else { return false } })
        #expect(hook.calls == 1)
        #expect(session.authenticationFailedCalls == 1)
        #expect(!session.getAuthState().isAuthenticated)
    }

    @Test("Token hook: a failed shared hook call is not repeated by the waiting requests, even if the app keeps the tokens")
    func failedHookIsNotRepeatedWhenTheSessionKeepsTokens() async throws {
        MockURLProtocol.reset()
        serveAcceptingOnly("Bearer never", seen: LockedBox([]), tokenCalls: LockedBox(0))
        let hook = ScriptedTokenRefresher(.failure(PartnerRefusedTheSession()), delay: 0.2)
        let session = RecordingSessionProvider(initial: signedIn(expiresIn: 3600))
        let client = HTTPClient(config: hookConfig(), sessionProvider: session, tokenRefresher: hook, session: MockSession.make())

        let failures = await withTaskGroup(of: Bool.self) { group in
            for _ in 0..<5 {
                group.addTask {
                    do {
                        let _: HookPayload = try await client.fetch(endpoint: .countries)
                        return false
                    } catch SdkError.authenticationRequired {
                        return true
                    } catch {
                        return false
                    }
                }
            }
            var collected: [Bool] = []
            for await failure in group {
                collected.append(failure)
            }
            return collected
        }

        #expect(failures == Array(repeating: true, count: 5))
        #expect(hook.calls == 1)
        #expect(session.authenticationFailedCalls == 1)
    }

    @Test("No token hook: renewal still posts the refresh token to auth/token exactly as before")
    func noHookUsesTheTokenEndpoint() async throws {
        MockURLProtocol.reset()
        let server = SingleUseTokenServer(refreshToken: "old-refresh")
        MockURLProtocol.handler = server.handler(successJson: #"{"count":42}"#)
        let session = RecordingSessionProvider(initial: signedIn(expiresIn: 3600))
        let client = HTTPClient(config: hookConfig(), sessionProvider: session, tokenRefresher: nil, session: MockSession.make())

        let payload: HookPayload = try await client.fetch(endpoint: .countries)

        #expect(payload.count == 42)
        #expect(server.tokenEndpointCalls == 1)
        #expect(session.getAccessToken() == "access-1")
        #expect(session.getRefreshToken() == "refresh-1")
        #expect(session.tokenRefreshedCalls.count == 1)
        let tokenRequest = MockURLProtocol.capturedRequests.first { $0.url?.path.contains("/auth/token") == true }
        let tokenIndex = MockURLProtocol.capturedRequests.firstIndex { $0.url?.path.contains("/auth/token") == true }
        let body = tokenIndex.flatMap { MockURLProtocol.capturedBodies[$0] }.flatMap { String(data: $0, encoding: .utf8) } ?? ""
        #expect(tokenRequest?.httpMethod == "POST")
        #expect(tokenRequest?.value(forHTTPHeaderField: "Authorization")?.hasPrefix("Basic ") == true)
        #expect(body.contains("grant_type=refresh_token"))
        #expect(body.contains("refresh_token=old-refresh"))
    }

    @Test("No token hook: a rejected refresh still ends the session with authenticationRequired")
    func noHookRejectedRefreshEndsSession() async throws {
        MockURLProtocol.reset()
        MockURLProtocol.handler = MockSession.sequence([
            (statusCode: 401, json: nil),
            (statusCode: 400, json: #"{"error":"invalid_grant","error_description":"consumed"}"#)
        ])
        let session = RecordingSessionProvider(initial: signedIn(expiresIn: 3600))
        let client = HTTPClient(config: hookConfig(), sessionProvider: session, session: MockSession.make())

        do {
            let _: HookPayload = try await client.fetch(endpoint: .countries)
            Issue.record("Expected throw")
        } catch {
            guard case .authenticationRequired? = error as? SdkError else {
                Issue.record("expected authenticationRequired, got \(error)")
                return
            }
        }
        #expect(session.authenticationFailedCalls == 1)
    }

    @Test("The hook is only used while signed in: a signed-out 401 never calls it")
    func signedOutRequestNeverCallsTheHook() async throws {
        MockURLProtocol.reset()
        MockURLProtocol.handler = MockSession.emptyResponse(statusCode: 401)
        let hook = ScriptedTokenRefresher(.success(RefreshedTokens(accessToken: "hook-access", refreshToken: "hook-refresh", expiresInSeconds: 3600)))
        let session = RecordingSessionProvider(initial: .unauthenticated)
        let client = HTTPClient(config: hookConfig(), sessionProvider: session, tokenRefresher: hook, session: MockSession.make())

        await #expect(throws: SdkError.self) {
            let _: HookPayload = try await client.fetch(endpoint: .countries)
        }
        #expect(hook.calls == 0)
    }
}

@Suite("Token hook wiring")
struct TokenHookWiringTests {

    @Test("initialize takes the token hook and keeps the app's session provider")
    func initializeAcceptsTheHook() {
        let session = RecordingSessionProvider(initial: .unauthenticated)
        let sdk = EsimplifiedSdk.initialize(
            config: SdkConfig(environment: .staging, clientName: "acme", clientId: "id", clientSecret: "secret"),
            storageProvider: MockStorageProvider(),
            sessionProvider: session,
            tokenRefresher: ScriptedTokenRefresher(.failure(URLError(.badURL)))
        )
        #expect(sdk.sessionProvider as AnyObject === session)
    }

    @Test("RefreshedTokens keeps what the hook returned")
    func refreshedTokensFields() {
        let tokens = RefreshedTokens(accessToken: "a", refreshToken: "r", expiresInSeconds: 60)
        #expect(tokens.accessToken == "a")
        #expect(tokens.refreshToken == "r")
        #expect(tokens.expiresInSeconds == 60)
        #expect(tokens == RefreshedTokens(accessToken: "a", refreshToken: "r", expiresInSeconds: 60))
    }
}
