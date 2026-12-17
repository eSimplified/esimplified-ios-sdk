//
//  ThemeRepositoryImpl.swift
//  EsimplifiedSDK
//  Created by Kieran on 2026/09/07.
//

import Foundation

final class ThemeRepositoryImpl: ThemeRepositoryType {

    private let client: HTTPClient
    private let cache: SdkCache
    private static let cacheKeyPrefix = "theme_"

    init(client: HTTPClient, cache: SdkCache) {
        self.client = client
        self.cache = cache
    }

    func fetchPageThemeResult(page: String, forceRefresh: Bool, cacheTTL: TimeInterval) async -> RepositoryResult<ThemePage?> {
        await fetchThemeResult(
            cacheKey: Self.cacheKeyPrefix + "page_" + page,
            url: "/" + page,
            forceRefresh: forceRefresh,
            cacheTTL: cacheTTL
        ) { $0.pages[page] }
    }

    func fetchPageTheme(page: String, forceRefresh: Bool, cacheTTL: TimeInterval) async throws -> ThemePage? {
        try await fetchPageThemeResult(page: page, forceRefresh: forceRefresh, cacheTTL: cacheTTL).valueOrThrow()
    }

    func fetchDestinationThemeResult(countryCode: String, forceRefresh: Bool, cacheTTL: TimeInterval) async -> RepositoryResult<ThemeDestination?> {
        let code = countryCode.lowercased()
        return await fetchThemeResult(
            cacheKey: Self.cacheKeyPrefix + "destination_" + code,
            url: "/destinations/" + code,
            forceRefresh: forceRefresh,
            cacheTTL: cacheTTL
        ) { response in
            response.destinations.values.first { $0.countryCode?.lowercased() == code }
        }
    }

    func fetchDestinationTheme(countryCode: String, forceRefresh: Bool, cacheTTL: TimeInterval) async throws -> ThemeDestination? {
        try await fetchDestinationThemeResult(countryCode: countryCode, forceRefresh: forceRefresh, cacheTTL: cacheTTL).valueOrThrow()
    }

    func invalidateCache() async {
        await cache.removeWithPrefix(Self.cacheKeyPrefix)
    }

    private func fetchThemeResult<Theme>(
        cacheKey: String,
        url: String,
        forceRefresh: Bool,
        cacheTTL: TimeInterval,
        select: (ThemeResponse) -> Theme?
    ) async -> RepositoryResult<Theme?> {
        let startedIn = await cache.generation()
        if !forceRefresh, let cached: Theme = await cache.get(cacheKey) {
            return RepositoryResult(value: cached)
        }
        do {
            let response: ThemeResponse = try await client.fetch(
                endpoint: .theme,
                method: .GET,
                parameters: ["url": url],
                requiresAuth: false
            )
            let theme = select(response)
            if let theme {
                await cache.set(cacheKey, value: theme, ttl: cacheTTL, ifStill: startedIn)
            }
            return RepositoryResult(value: theme)
        } catch {
            let expired: Theme? = await cache.getExpired(cacheKey)
            return RepositoryResult(value: expired, isStale: expired != nil, failure: .wrapping(error))
        }
    }
}
