//
//  CountriesRepositoryType.swift
//  EsimplifiedSDK
//  Created by Kieran on 2026/06/04.
//

import Foundation

public protocol CountriesRepositoryType {
    func fetchAllCountries(forceRefresh: Bool, cacheTTL: TimeInterval) async throws -> [Country]
    func fetchAllCountriesResult(forceRefresh: Bool, cacheTTL: TimeInterval) async -> RepositoryResult<[Country]>
    func fetchPopularCountries(forceRefresh: Bool, cacheTTL: TimeInterval) async throws -> [Country]
    func fetchPopularCountriesResult(forceRefresh: Bool, cacheTTL: TimeInterval) async -> RepositoryResult<[Country]>
    func searchCountries(searchTerm: String) async throws -> [Country]
    func invalidateCache() async
}

public extension CountriesRepositoryType {

    func fetchAllCountries(forceRefresh: Bool = false) async throws -> [Country] {
        try await fetchAllCountries(forceRefresh: forceRefresh, cacheTTL: 86400)
    }

    func fetchAllCountriesResult(forceRefresh: Bool = false) async -> RepositoryResult<[Country]> {
        await fetchAllCountriesResult(forceRefresh: forceRefresh, cacheTTL: 86400)
    }

    func fetchPopularCountries(forceRefresh: Bool = false) async throws -> [Country] {
        try await fetchPopularCountries(forceRefresh: forceRefresh, cacheTTL: 86400)
    }

    func fetchPopularCountriesResult(forceRefresh: Bool = false) async -> RepositoryResult<[Country]> {
        await fetchPopularCountriesResult(forceRefresh: forceRefresh, cacheTTL: 86400)
    }
}
