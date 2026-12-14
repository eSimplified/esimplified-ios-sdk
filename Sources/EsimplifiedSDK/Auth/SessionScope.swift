//
//  SessionScope.swift
//  EsimplifiedSDK
//

import Foundation

struct SessionTokens: Equatable {
    let accessToken: String
    let refreshToken: String
}

enum SessionRefreshFailure: LocalizedError {
    case hookCancelled
    case sdkCallInsideHook
    case sessionChanged

    var errorDescription: String? {
        switch self {
        case .hookCancelled: return "The token hook was cancelled"
        case .sdkCallInsideHook: return "The SDK cannot be called from inside the token hook"
        case .sessionChanged: return "The session changed while it was being refreshed"
        }
    }
}

final class TokenHookRun: @unchecked Sendable {

    private let lock = NSLock()
    private var finished = false

    var isInProgress: Bool {
        lock.lock(); defer { lock.unlock() }
        return !finished
    }

    func finish() {
        lock.lock(); defer { lock.unlock() }
        finished = true
    }
}

enum TokenHookContext {
    @TaskLocal static var run: TokenHookRun?

    static var isRunning: Bool {
        run?.isInProgress ?? false
    }
}

final class SessionScope: @unchecked Sendable {

    static let defaultRenewalMargin: TimeInterval = 300

    private let lock = NSLock()
    private var generation = 0
    private var customer: String?
    private var lifetime: (accessToken: String, seconds: TimeInterval)?
    private var rejected: SessionTokens?

    var cacheGeneration: Int {
        lock.lock(); defer { lock.unlock() }
        return generation
    }

    var currentCustomer: String? {
        lock.lock(); defer { lock.unlock() }
        return customer
    }

    func invalidateCache() {
        lock.lock(); defer { lock.unlock() }
        generation += 1
    }

    func sessionEnded() {
        lock.lock(); defer { lock.unlock() }
        generation += 1
        customer = nil
        lifetime = nil
        rejected = nil
    }

    func sessionStarted(customer newCustomer: String?, accessToken: String, lifetime seconds: TimeInterval) {
        lock.lock(); defer { lock.unlock() }
        if newCustomer == nil || newCustomer != customer {
            generation += 1
        }
        customer = newCustomer
        lifetime = (accessToken, seconds)
        rejected = nil
    }

    func sessionRefreshed(customer refreshedCustomer: String?, accessToken: String, lifetime seconds: TimeInterval) {
        lock.lock(); defer { lock.unlock() }
        if let refreshedCustomer, let customer, refreshedCustomer != customer {
            generation += 1
        }
        customer = refreshedCustomer ?? customer
        lifetime = (accessToken, seconds)
        rejected = nil
    }

    func renewalMargin(forAccessToken accessToken: String) -> TimeInterval {
        lock.lock(); defer { lock.unlock() }
        guard let lifetime, lifetime.accessToken == accessToken else { return Self.defaultRenewalMargin }
        return min(Self.defaultRenewalMargin, max(0, lifetime.seconds / 5))
    }

    func markRejected(_ tokens: SessionTokens) {
        lock.lock(); defer { lock.unlock() }
        rejected = tokens
    }

    func forgetRejection() {
        lock.lock(); defer { lock.unlock() }
        rejected = nil
    }

    func wasRejected(_ tokens: SessionTokens) -> Bool {
        lock.lock(); defer { lock.unlock() }
        if rejected != tokens {
            rejected = nil
        }
        return rejected != nil
    }
}

extension SignInCustomerResponse {

    var customerKey: String? {
        if let id = user?.customerId, !id.isEmpty { return id }
        if let email = user?.email, !email.isEmpty { return email.lowercased() }
        return nil
    }

    var customerEmail: String? {
        guard let email = user?.email, !email.isEmpty else { return nil }
        return email
    }
}

extension SessionProvider {

    func startSession(_ state: AuthState, userEmail: String?) throws {
        guard let own = self as? DefaultSessionProvider else { return try saveAuthState(state) }
        try own.save(state, userEmail: userEmail)
    }

    func renewSession(_ state: AuthState, userEmail: String?) throws {
        guard let own = self as? DefaultSessionProvider else { return try saveAuthState(state) }
        try own.save(state, userEmail: userEmail ?? own.getUserEmail())
    }
}
