//
//  SdkCache.swift
//  EsimplifiedSDK
//  Created by Kieran on 2026/06/04.
//

import Foundation

actor SdkCache {
    private var store: [String: CacheEntry] = [:]
    private let defaultTTL: TimeInterval
    private let isEnabled: Bool
    private let scope: SessionScope?
    private var clears = 0
    private var storedForSession = 0

    struct CacheEntry {
        let data: Any
        let expiresAt: Date
        var isExpired: Bool { Date() >= expiresAt }
    }

    struct Generation: Equatable {
        let session: Int
        let clears: Int
    }

    init(defaultTTL: TimeInterval = 3600, isEnabled: Bool = true, scope: SessionScope? = nil) {
        self.defaultTTL = defaultTTL
        self.isEnabled = isEnabled
        self.scope = scope
    }

    func generation() -> Generation {
        dropEntriesOfAnEarlierSession()
        return Generation(session: storedForSession, clears: clears)
    }

    func get<T>(_ key: String) -> T? {
        dropEntriesOfAnEarlierSession()
        guard let entry = store[key], !entry.isExpired else {
            return nil
        }
        return entry.data as? T
    }

    func getExpired<T>(_ key: String) -> T? {
        dropEntriesOfAnEarlierSession()
        guard let entry = store[key] else { return nil }
        return entry.data as? T
    }

    func set(_ key: String, value: Any, ttl: TimeInterval? = nil) {
        dropEntriesOfAnEarlierSession()
        guard isEnabled else { return }
        let expiry = Date().addingTimeInterval(ttl ?? defaultTTL)
        store[key] = CacheEntry(data: value, expiresAt: expiry)
    }

    func set(_ key: String, value: Any, ttl: TimeInterval? = nil, ifStill startedIn: Generation) {
        guard generation() == startedIn else { return }
        set(key, value: value, ttl: ttl)
    }

    func remove(_ key: String) {
        store.removeValue(forKey: key)
    }

    func removeWithPrefix(_ prefix: String) {
        clears += 1
        let keysToRemove = store.keys.filter { $0.hasPrefix(prefix) }
        for key in keysToRemove {
            store.removeValue(forKey: key)
        }
    }

    func clear() {
        clears += 1
        store.removeAll()
    }

    private func dropEntriesOfAnEarlierSession() {
        guard let session = scope?.cacheGeneration, session != storedForSession else { return }
        storedForSession = session
        store.removeAll()
    }
}
