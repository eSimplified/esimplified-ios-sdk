//
//  CachedRead.swift
//  EsimplifiedSDK
//

import Foundation

func cachedRead<Value>(
    _ cache: SdkCache,
    key: String,
    forceRefresh: Bool,
    cacheTTL: TimeInterval,
    fetch: () async throws -> Value
) async -> RepositoryResult<Value?> {
    let startedIn = await cache.generation()
    if !forceRefresh, let fresh: Value = await cache.get(key) {
        return RepositoryResult(value: fresh)
    }
    do {
        let value = try await fetch()
        await cache.set(key, value: value, ttl: cacheTTL, ifStill: startedIn)
        return RepositoryResult(value: value)
    } catch {
        let expired: Value? = await cache.getExpired(key)
        return RepositoryResult(value: expired, isStale: expired != nil, failure: .wrapping(error))
    }
}

func cachedListRead<Element>(
    _ cache: SdkCache,
    key: String,
    forceRefresh: Bool,
    cacheTTL: TimeInterval,
    fetch: () async throws -> [Element]
) async -> RepositoryResult<[Element]> {
    let result = await cachedRead(cache, key: key, forceRefresh: forceRefresh, cacheTTL: cacheTTL, fetch: fetch)
    return RepositoryResult(value: result.value ?? [], isStale: result.isStale, failure: result.failure)
}

extension RepositoryResult {

    func valueOrThrow() throws -> Value {
        guard let failure else { return value }
        if failure.isCancellation { throw CancellationError() }
        if isStale { return value }
        throw failure
    }

    func requiredValue<Wrapped>() throws -> Wrapped where Value == Wrapped? {
        guard let value = try valueOrThrow() else {
            throw failure ?? SdkError.unknown(CocoaError(.coderValueNotFound))
        }
        return value
    }
}
