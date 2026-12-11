//
//  StoreReviewRepositoryImpl.swift
//  EsimplifiedSDK
//  Created by Kieran on 2026/06/04.
//

import Foundation

final class StoreReviewRepositoryImpl: StoreReviewRepositoryType {

    private let client: HTTPClient
    private let cache: SdkCache

    init(client: HTTPClient, cache: SdkCache) {
        self.client = client
        self.cache = cache
    }

    func fetchStoreReviewResult(forceRefresh: Bool, cacheTTL: TimeInterval) async -> RepositoryResult<StoreReviewResponse?> {
        await cachedRead(cache, key: "store_review", forceRefresh: forceRefresh, cacheTTL: cacheTTL) {
            let response: StoreReviewResponse = try await client.fetch(
                endpoint: .storeReview,
                method: .GET,
                parameters: ["type": "store_review"],
                requiresAuth: false
            )
            return response
        }
    }

    func fetchStoreReview(forceRefresh: Bool, cacheTTL: TimeInterval) async throws -> StoreReviewResponse {
        try await fetchStoreReviewResult(forceRefresh: forceRefresh, cacheTTL: cacheTTL).requiredValue()
    }

    func invalidateCache() async {
        await cache.remove("store_review")
    }
}
