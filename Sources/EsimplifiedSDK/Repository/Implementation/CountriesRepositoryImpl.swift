//
//  CountriesRepositoryImpl.swift
//  EsimplifiedSDK
//  Created by Kieran on 2026/06/04.
//

import Foundation

final class CountriesRepositoryImpl: CountriesRepositoryType {

    private let client: HTTPClient
    private let cache: SdkCache

    init(client: HTTPClient, cache: SdkCache) {
        self.client = client
        self.cache = cache
    }

    func fetchAllCountriesResult(forceRefresh: Bool, cacheTTL: TimeInterval) async -> RepositoryResult<[Country]> {
        await fetchCountries(cacheKey: "countries_all", parameters: ["limit": "1000"], forceRefresh: forceRefresh, cacheTTL: cacheTTL)
    }

    func fetchAllCountries(forceRefresh: Bool, cacheTTL: TimeInterval) async throws -> [Country] {
        try await fetchAllCountriesResult(forceRefresh: forceRefresh, cacheTTL: cacheTTL).valueOrThrow()
    }

    func fetchPopularCountriesResult(forceRefresh: Bool, cacheTTL: TimeInterval) async -> RepositoryResult<[Country]> {
        await fetchCountries(
            cacheKey: "countries_popular",
            parameters: ["region": "Popular", "limit": "1000"],
            forceRefresh: forceRefresh,
            cacheTTL: cacheTTL
        )
    }

    func fetchPopularCountries(forceRefresh: Bool, cacheTTL: TimeInterval) async throws -> [Country] {
        try await fetchPopularCountriesResult(forceRefresh: forceRefresh, cacheTTL: cacheTTL).valueOrThrow()
    }

    func searchCountries(searchTerm: String) async throws -> [Country] {
        let response: CountryResponse = try await client.fetch(
            endpoint: .search,
            method: .GET,
            parameters: ["search_term": searchTerm],
            requiresAuth: false
        )
        return response.countries
    }

    func invalidateCache() async {
        await cache.removeWithPrefix("countries_")
    }

    private func fetchCountries(
        cacheKey: String,
        parameters: [String: String],
        forceRefresh: Bool,
        cacheTTL: TimeInterval
    ) async -> RepositoryResult<[Country]> {
        await cachedListRead(cache, key: cacheKey, forceRefresh: forceRefresh, cacheTTL: cacheTTL) {
            let response: CountryResponse = try await client.fetch(
                endpoint: .countries,
                method: .GET,
                parameters: parameters,
                requiresAuth: false
            )
            return response.countries
        }
    }
}
