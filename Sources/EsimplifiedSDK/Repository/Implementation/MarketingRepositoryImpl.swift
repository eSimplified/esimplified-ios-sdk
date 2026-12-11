//
//  MarketingRepositoryImpl.swift
//  EsimplifiedSDK
//  Created by Kieran on 2026/09/18.
//

import Foundation

final class MarketingRepositoryImpl: MarketingRepositoryType {

    private let client: HTTPClient
    private let cache: SdkCache

    private static let cachePrefix = "marketing_"

    init(client: HTTPClient, cache: SdkCache) {
        self.client = client
        self.cache = cache
    }

    func fetchPromosResult(language: String, forceRefresh: Bool, cacheTTL: TimeInterval) async -> RepositoryResult<[Promo]> {
        await cachedListRead(cache, key: "\(Self.cachePrefix)\(language)", forceRefresh: forceRefresh, cacheTTL: cacheTTL) {
            let response: MarketingPromos = try await client.fetch(
                endpoint: .marketing,
                method: .GET,
                requiresAuth: false
            )
            return response.promos
        }
    }

    func fetchPromos(language: String, forceRefresh: Bool, cacheTTL: TimeInterval) async throws -> [Promo] {
        try await fetchPromosResult(language: language, forceRefresh: forceRefresh, cacheTTL: cacheTTL).valueOrThrow()
    }

    func invalidateCache() async {
        await cache.removeWithPrefix(Self.cachePrefix)
    }
}
