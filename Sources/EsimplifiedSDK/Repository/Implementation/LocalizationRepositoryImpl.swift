//
//  LocalizationRepositoryImpl.swift
//  EsimplifiedSDK
//  Created by Kieran on 2026/11/18.
//

import Foundation

final class LocalizationRepositoryImpl: LocalizationRepositoryType {

    private let client: HTTPClient
    private let cache: SdkCache

    private static let cachePrefix = "localization_"

    init(client: HTTPClient, cache: SdkCache) {
        self.client = client
        self.cache = cache
    }

    func fetchLocalizationResult(include: LocalizationInclude?, forceRefresh: Bool, cacheTTL: TimeInterval) async -> RepositoryResult<Localization> {
        let result = await cachedRead(
            cache,
            key: "\(Self.cachePrefix)\(include?.rawValue ?? "all")",
            forceRefresh: forceRefresh,
            cacheTTL: cacheTTL
        ) {
            let response: Localization = try await client.fetch(
                endpoint: .localization,
                method: .GET,
                parameters: include.map { ["include": $0.rawValue] },
                requiresAuth: false
            )
            return response
        }
        return RepositoryResult(value: result.value ?? Localization(), isStale: result.isStale, failure: result.failure)
    }

    func fetchLocalization(include: LocalizationInclude?, forceRefresh: Bool, cacheTTL: TimeInterval) async throws -> Localization {
        try await fetchLocalizationResult(include: include, forceRefresh: forceRefresh, cacheTTL: cacheTTL).valueOrThrow()
    }

    func invalidateCache() async {
        await cache.removeWithPrefix(Self.cachePrefix)
    }
}
