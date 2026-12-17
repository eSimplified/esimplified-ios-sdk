//
//  DefaultSessionProvider.swift
//  EsimplifiedSDK
//
//  Created by Kieran on 2026/06/04.
//

import Foundation

final class DefaultSessionProvider: SessionProvider {

    private struct StoredSession: Codable, Equatable {
        let accessToken: String
        let refreshToken: String
        let expiresAt: Double
        let userEmail: String?

        var authState: AuthState {
            .authenticated(accessToken: accessToken, refreshToken: refreshToken, expiresAt: Date(timeIntervalSince1970: expiresAt))
        }
    }

    private enum Loaded {
        case notYet
        case session(StoredSession?)
    }

    private enum Keys {
        static let session = "sdk_session"
        static let accessToken = "sdk_access_token"
        static let refreshToken = "sdk_refresh_token"
        static let expiresAt = "sdk_token_expires_at"
        static let legacy = [accessToken, refreshToken, expiresAt]
    }

    private let storage: StorageProvider
    private let lock = NSRecursiveLock()
    private var loaded = Loaded.notYet
    private var legacyItemsRemoved = false
    private var sessionReplaced: (() -> Void)?

    init(storage: StorageProvider) {
        self.storage = storage
        _ = current()
    }

    func onSessionReplaced(_ handler: @escaping () -> Void) {
        lock.lock(); defer { lock.unlock() }
        sessionReplaced = handler
    }

    func saveAuthState(_ state: AuthState) throws {
        defer { notifySessionReplaced() }
        try save(state, userEmail: nil)
    }

    func save(_ state: AuthState, userEmail: String?) throws {
        lock.lock(); defer { lock.unlock() }
        guard case .authenticated(let accessToken, let refreshToken, let expiresAt) = state else {
            return try removeSession()
        }
        let session = StoredSession(
            accessToken: accessToken,
            refreshToken: refreshToken,
            expiresAt: expiresAt.timeIntervalSince1970,
            userEmail: userEmail
        )
        loaded = .session(session)
        try storage.save(Self.encode(session), forKey: Keys.session)
        removeLegacyItems()
    }

    func getAuthState() -> AuthState {
        current()?.authState ?? .unauthenticated
    }

    func getAccessToken() -> String? {
        current()?.accessToken
    }

    func getRefreshToken() -> String? {
        current()?.refreshToken
    }

    func getUserEmail() -> String? {
        current()?.userEmail
    }

    func clearSession() throws {
        defer { notifySessionReplaced() }
        try removeSession()
    }

    func onAuthenticationFailed() {
        try? clearSession()
    }

    private func notifySessionReplaced() {
        lock.lock()
        let handler = sessionReplaced
        lock.unlock()
        handler?()
    }

    private func removeSession() throws {
        lock.lock(); defer { lock.unlock() }
        loaded = .session(nil)
        var firstFailure: Error?
        for key in [Keys.session] + Keys.legacy {
            do {
                try storage.delete(forKey: key)
            } catch {
                firstFailure = firstFailure ?? error
            }
        }
        if let firstFailure {
            throw SdkError.wrapping(firstFailure)
        }
        legacyItemsRemoved = true
    }

    private func removeLegacyItems() {
        guard !legacyItemsRemoved else { return }
        var removedAll = true
        for key in Keys.legacy {
            do {
                try storage.delete(forKey: key)
            } catch {
                removedAll = false
            }
        }
        legacyItemsRemoved = removedAll
    }

    private func current() -> StoredSession? {
        lock.lock(); defer { lock.unlock() }
        if case .session(let session) = loaded { return session }
        do {
            let session = try readFromStorage()
            loaded = .session(session)
            return session
        } catch {
            return nil
        }
    }

    private func readFromStorage() throws -> StoredSession? {
        if let raw = try read(Keys.session), let session = Self.decode(raw) {
            return session
        }
        guard let accessToken = try read(Keys.accessToken),
              let refreshToken = try read(Keys.refreshToken),
              let expiresAt = try read(Keys.expiresAt).flatMap(Double.init) else {
            return nil
        }
        let session = StoredSession(accessToken: accessToken, refreshToken: refreshToken, expiresAt: expiresAt, userEmail: nil)
        if (try? storage.save(Self.encode(session), forKey: Keys.session)) != nil {
            removeLegacyItems()
        }
        return session
    }

    private func read(_ key: String) throws -> String? {
        guard let reader = storage as? ThrowingStorageReader else { return storage.retrieve(forKey: key) }
        return try reader.read(forKey: key)
    }

    private static func encode(_ session: StoredSession) throws -> String {
        String(decoding: try JSONEncoder().encode(session), as: UTF8.self)
    }

    private static func decode(_ raw: String) -> StoredSession? {
        try? JSONDecoder().decode(StoredSession.self, from: Data(raw.utf8))
    }
}
