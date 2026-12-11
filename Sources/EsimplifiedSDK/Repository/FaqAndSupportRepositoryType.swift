//
//  FaqAndSupportRepositoryType.swift
//  EsimplifiedSDK
//  Created by Kieran on 2026/09/01.
//

import Foundation

public protocol FaqAndSupportRepositoryType {
    func fetchDestinationFaqs(countryNameSlug: String, forceRefresh: Bool, cacheTTL: TimeInterval) async throws -> [Faq]
    func fetchDestinationFaqsResult(countryNameSlug: String, forceRefresh: Bool, cacheTTL: TimeInterval) async -> RepositoryResult<[Faq]>
    func fetchTerms(language: String, forceRefresh: Bool, cacheTTL: TimeInterval) async throws -> ContentDocument
    func fetchTermsResult(language: String, forceRefresh: Bool, cacheTTL: TimeInterval) async -> RepositoryResult<ContentDocument?>
    func fetchPrivacy(language: String, forceRefresh: Bool, cacheTTL: TimeInterval) async throws -> ContentDocument
    func fetchPrivacyResult(language: String, forceRefresh: Bool, cacheTTL: TimeInterval) async -> RepositoryResult<ContentDocument?>
    func fetchFaqs(language: String, forceRefresh: Bool, cacheTTL: TimeInterval) async throws -> ContentDocument
    func fetchFaqsResult(language: String, forceRefresh: Bool, cacheTTL: TimeInterval) async -> RepositoryResult<ContentDocument?>
    func invalidateCache() async
}

public extension FaqAndSupportRepositoryType {

    func fetchDestinationFaqs(countryNameSlug: String, forceRefresh: Bool = false) async throws -> [Faq] {
        try await fetchDestinationFaqs(countryNameSlug: countryNameSlug, forceRefresh: forceRefresh, cacheTTL: 86400)
    }

    func fetchDestinationFaqsResult(countryNameSlug: String, forceRefresh: Bool = false) async -> RepositoryResult<[Faq]> {
        await fetchDestinationFaqsResult(countryNameSlug: countryNameSlug, forceRefresh: forceRefresh, cacheTTL: 86400)
    }

    func fetchTerms(language: String, forceRefresh: Bool = false) async throws -> ContentDocument {
        try await fetchTerms(language: language, forceRefresh: forceRefresh, cacheTTL: 86400)
    }

    func fetchTermsResult(language: String, forceRefresh: Bool = false) async -> RepositoryResult<ContentDocument?> {
        await fetchTermsResult(language: language, forceRefresh: forceRefresh, cacheTTL: 86400)
    }

    func fetchPrivacy(language: String, forceRefresh: Bool = false) async throws -> ContentDocument {
        try await fetchPrivacy(language: language, forceRefresh: forceRefresh, cacheTTL: 86400)
    }

    func fetchPrivacyResult(language: String, forceRefresh: Bool = false) async -> RepositoryResult<ContentDocument?> {
        await fetchPrivacyResult(language: language, forceRefresh: forceRefresh, cacheTTL: 86400)
    }

    func fetchFaqs(language: String, forceRefresh: Bool = false) async throws -> ContentDocument {
        try await fetchFaqs(language: language, forceRefresh: forceRefresh, cacheTTL: 86400)
    }

    func fetchFaqsResult(language: String, forceRefresh: Bool = false) async -> RepositoryResult<ContentDocument?> {
        await fetchFaqsResult(language: language, forceRefresh: forceRefresh, cacheTTL: 86400)
    }
}
