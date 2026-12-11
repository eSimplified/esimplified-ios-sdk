//
//  PackagesRepositoryType.swift
//  EsimplifiedSDK
//  Created by Kieran on 2026/06/04.
//

import Foundation

public protocol PackagesRepositoryType {
    func fetchPackagesForCountry(countryCode: String?, countryNameSlug: String, promoCode: String?, forceRefresh: Bool, cacheTTL: TimeInterval) async throws -> PackageResponse
    func fetchPackagesForCountryResult(countryCode: String?, countryNameSlug: String, promoCode: String?, forceRefresh: Bool, cacheTTL: TimeInterval) async -> RepositoryResult<PackageResponse?>
    func fetchPackagesForTopUpEsim(iccid: String, forceRefresh: Bool, cacheTTL: TimeInterval) async throws -> [Package]
    func fetchPackagesForTopUpEsimResult(iccid: String, forceRefresh: Bool, cacheTTL: TimeInterval) async -> RepositoryResult<[Package]>
    func fetchCheckStockForPackage(packageTypeId: Int, forceRefresh: Bool, cacheTTL: TimeInterval) async throws -> CheckStockResponse
    func fetchCheckStockForPackageResult(packageTypeId: Int, forceRefresh: Bool, cacheTTL: TimeInterval) async -> RepositoryResult<CheckStockResponse?>
    func invalidateCache() async
}

public extension PackagesRepositoryType {

    func fetchPackagesForCountry(
        countryCode: String?,
        countryNameSlug: String,
        promoCode: String? = nil,
        forceRefresh: Bool = false
    ) async throws -> PackageResponse {
        try await fetchPackagesForCountry(
            countryCode: countryCode,
            countryNameSlug: countryNameSlug,
            promoCode: promoCode,
            forceRefresh: forceRefresh,
            cacheTTL: 3600
        )
    }

    func fetchPackagesForCountry(countryCode: String?, countryNameSlug: String, forceRefresh: Bool, cacheTTL: TimeInterval) async throws -> PackageResponse {
        try await fetchPackagesForCountry(
            countryCode: countryCode,
            countryNameSlug: countryNameSlug,
            promoCode: nil,
            forceRefresh: forceRefresh,
            cacheTTL: cacheTTL
        )
    }

    func fetchPackagesForCountryResult(
        countryCode: String?,
        countryNameSlug: String,
        promoCode: String? = nil,
        forceRefresh: Bool = false
    ) async -> RepositoryResult<PackageResponse?> {
        await fetchPackagesForCountryResult(
            countryCode: countryCode,
            countryNameSlug: countryNameSlug,
            promoCode: promoCode,
            forceRefresh: forceRefresh,
            cacheTTL: 3600
        )
    }

    func fetchPackagesForCountryResult(countryCode: String?, countryNameSlug: String, forceRefresh: Bool, cacheTTL: TimeInterval) async -> RepositoryResult<PackageResponse?> {
        await fetchPackagesForCountryResult(
            countryCode: countryCode,
            countryNameSlug: countryNameSlug,
            promoCode: nil,
            forceRefresh: forceRefresh,
            cacheTTL: cacheTTL
        )
    }

    func fetchPackagesForTopUpEsim(iccid: String, forceRefresh: Bool = false) async throws -> [Package] {
        try await fetchPackagesForTopUpEsim(iccid: iccid, forceRefresh: forceRefresh, cacheTTL: 3600)
    }

    func fetchPackagesForTopUpEsimResult(iccid: String, forceRefresh: Bool = false) async -> RepositoryResult<[Package]> {
        await fetchPackagesForTopUpEsimResult(iccid: iccid, forceRefresh: forceRefresh, cacheTTL: 3600)
    }

    func fetchCheckStockForPackage(packageTypeId: Int, forceRefresh: Bool = false) async throws -> CheckStockResponse {
        try await fetchCheckStockForPackage(packageTypeId: packageTypeId, forceRefresh: forceRefresh, cacheTTL: 3600)
    }

    func fetchCheckStockForPackageResult(packageTypeId: Int, forceRefresh: Bool = false) async -> RepositoryResult<CheckStockResponse?> {
        await fetchCheckStockForPackageResult(packageTypeId: packageTypeId, forceRefresh: forceRefresh, cacheTTL: 3600)
    }
}
