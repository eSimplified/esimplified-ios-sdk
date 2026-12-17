//
//  StoreReviewRepositoryType.swift
//  EsimplifiedSDK
//  Created by Kieran on 2026/06/04.
//

import Foundation

public protocol StoreReviewRepositoryType {
    func fetchStoreReview(forceRefresh: Bool, cacheTTL: TimeInterval) async throws -> StoreReviewResponse
    func fetchStoreReviewResult(forceRefresh: Bool, cacheTTL: TimeInterval) async -> RepositoryResult<StoreReviewResponse?>
    func invalidateCache() async
}

public extension StoreReviewRepositoryType {

    func fetchStoreReview(forceRefresh: Bool = false) async throws -> StoreReviewResponse {
        try await fetchStoreReview(forceRefresh: forceRefresh, cacheTTL: 86400)
    }

    func fetchStoreReviewResult(forceRefresh: Bool = false) async -> RepositoryResult<StoreReviewResponse?> {
        await fetchStoreReviewResult(forceRefresh: forceRefresh, cacheTTL: 86400)
    }
}
