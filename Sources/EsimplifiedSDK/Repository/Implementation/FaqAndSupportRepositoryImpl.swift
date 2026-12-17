//
//  FaqAndSupportRepositoryImpl.swift
//  EsimplifiedSDK
//  Created by Kieran on 2026/09/01.
//

import Foundation

final class FaqAndSupportRepositoryImpl: FaqAndSupportRepositoryType {

    private let client: HTTPClient
    private let cache: SdkCache

    private static let cachePrefixes = ["faqs_", "terms_", "privacy_"]

    init(client: HTTPClient, cache: SdkCache) {
        self.client = client
        self.cache = cache
    }

    func fetchDestinationFaqsResult(countryNameSlug: String, forceRefresh: Bool, cacheTTL: TimeInterval) async -> RepositoryResult<[Faq]> {
        await cachedListRead(cache, key: "faqs_destination_\(countryNameSlug)", forceRefresh: forceRefresh, cacheTTL: cacheTTL) {
            let response: DestinationFaqResponse = try await client.fetch(
                endpoint: .destinationFaqs,
                method: .GET,
                id: countryNameSlug,
                requiresAuth: false
            )
            return response.faqs
        }
    }

    func fetchDestinationFaqs(countryNameSlug: String, forceRefresh: Bool, cacheTTL: TimeInterval) async throws -> [Faq] {
        try await fetchDestinationFaqsResult(countryNameSlug: countryNameSlug, forceRefresh: forceRefresh, cacheTTL: cacheTTL).valueOrThrow()
    }

    func fetchTermsResult(language: String, forceRefresh: Bool, cacheTTL: TimeInterval) async -> RepositoryResult<ContentDocument?> {
        await fetchDocumentResult(endpoint: .terms, cacheKey: "terms_\(language)", forceRefresh: forceRefresh, cacheTTL: cacheTTL)
    }

    func fetchTerms(language: String, forceRefresh: Bool, cacheTTL: TimeInterval) async throws -> ContentDocument {
        try await fetchTermsResult(language: language, forceRefresh: forceRefresh, cacheTTL: cacheTTL).requiredValue()
    }

    func fetchPrivacyResult(language: String, forceRefresh: Bool, cacheTTL: TimeInterval) async -> RepositoryResult<ContentDocument?> {
        await fetchDocumentResult(endpoint: .privacy, cacheKey: "privacy_\(language)", forceRefresh: forceRefresh, cacheTTL: cacheTTL)
    }

    func fetchPrivacy(language: String, forceRefresh: Bool, cacheTTL: TimeInterval) async throws -> ContentDocument {
        try await fetchPrivacyResult(language: language, forceRefresh: forceRefresh, cacheTTL: cacheTTL).requiredValue()
    }

    func fetchFaqsResult(language: String, forceRefresh: Bool, cacheTTL: TimeInterval) async -> RepositoryResult<ContentDocument?> {
        await fetchDocumentResult(endpoint: .generalFaqs, cacheKey: "faqs_\(language)", forceRefresh: forceRefresh, cacheTTL: cacheTTL)
    }

    func fetchFaqs(language: String, forceRefresh: Bool, cacheTTL: TimeInterval) async throws -> ContentDocument {
        try await fetchFaqsResult(language: language, forceRefresh: forceRefresh, cacheTTL: cacheTTL).requiredValue()
    }

    func invalidateCache() async {
        for prefix in Self.cachePrefixes {
            await cache.removeWithPrefix(prefix)
        }
    }

    private func fetchDocumentResult(
        endpoint: Endpoints,
        cacheKey: String,
        forceRefresh: Bool,
        cacheTTL: TimeInterval
    ) async -> RepositoryResult<ContentDocument?> {
        await cachedRead(cache, key: cacheKey, forceRefresh: forceRefresh, cacheTTL: cacheTTL) {
            let document: ContentDocument = try await client.fetch(
                endpoint: endpoint,
                method: .GET,
                requiresAuth: false
            )
            return document
        }
    }
}
