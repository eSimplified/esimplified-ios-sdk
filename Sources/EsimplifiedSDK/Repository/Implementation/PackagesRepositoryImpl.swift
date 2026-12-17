//
//  PackagesRepositoryImpl.swift
//  EsimplifiedSDK
//  Created by Kieran on 2026/06/04.
//

import Foundation

final class PackagesRepositoryImpl: PackagesRepositoryType {

    private let client: HTTPClient
    private let cache: SdkCache

    init(client: HTTPClient, cache: SdkCache) {
        self.client = client
        self.cache = cache
    }

    func fetchPackagesForCountryResult(
        countryCode: String?,
        countryNameSlug: String,
        promoCode: String?,
        forceRefresh: Bool,
        cacheTTL: TimeInterval
    ) async -> RepositoryResult<PackageResponse?> {
        let promoCode = promoCode.flatMap { $0.isEmpty ? nil : $0 }
        var cacheKey = "packages_\(countryCode ?? "")_\(countryNameSlug)"
        if let promoCode {
            cacheKey += "|promo=\(promoCode)"
        }
        var parameters = [
            "country_code": countryCode ?? "",
            "country_name_slug": countryNameSlug,
            "reverse_order": "true"
        ]
        if let promoCode {
            parameters["promo_code"] = promoCode
        }
        return await cachedRead(cache, key: cacheKey, forceRefresh: forceRefresh, cacheTTL: cacheTTL) {
            let response: PackageResponse = try await client.fetch(
                endpoint: .packages,
                method: .GET,
                parameters: parameters,
                requiresAuth: false
            )
            return response
        }
    }

    func fetchPackagesForCountry(
        countryCode: String?,
        countryNameSlug: String,
        promoCode: String?,
        forceRefresh: Bool,
        cacheTTL: TimeInterval
    ) async throws -> PackageResponse {
        try await fetchPackagesForCountryResult(
            countryCode: countryCode,
            countryNameSlug: countryNameSlug,
            promoCode: promoCode,
            forceRefresh: forceRefresh,
            cacheTTL: cacheTTL
        ).requiredValue()
    }

    func fetchPackagesForTopUpEsimResult(iccid: String, forceRefresh: Bool, cacheTTL: TimeInterval) async -> RepositoryResult<[Package]> {
        await cachedListRead(cache, key: "packages_topup_\(iccid)", forceRefresh: forceRefresh, cacheTTL: cacheTTL) {
            let response: PackageResponse = try await client.fetch(
                endpoint: .topUpEsim,
                method: .GET,
                parameters: ["reverse_order": "true"],
                id: iccid
            )
            return response.packages
        }
    }

    func fetchPackagesForTopUpEsim(iccid: String, forceRefresh: Bool, cacheTTL: TimeInterval) async throws -> [Package] {
        try await fetchPackagesForTopUpEsimResult(iccid: iccid, forceRefresh: forceRefresh, cacheTTL: cacheTTL).valueOrThrow()
    }

    func fetchCheckStockForPackageResult(packageTypeId: Int, forceRefresh: Bool, cacheTTL: TimeInterval) async -> RepositoryResult<CheckStockResponse?> {
        await cachedRead(cache, key: "check_stock_\(packageTypeId)", forceRefresh: forceRefresh, cacheTTL: cacheTTL) {
            let response: CheckStockResponse = try await client.fetch(
                endpoint: .checkStock,
                method: .GET,
                parameters: ["package_type_id": String(packageTypeId)],
                requiresAuth: false
            )
            return response
        }
    }

    func fetchCheckStockForPackage(packageTypeId: Int, forceRefresh: Bool, cacheTTL: TimeInterval) async throws -> CheckStockResponse {
        try await fetchCheckStockForPackageResult(packageTypeId: packageTypeId, forceRefresh: forceRefresh, cacheTTL: cacheTTL).requiredValue()
    }

    func invalidateCache() async {
        await cache.removeWithPrefix("packages_")
        await cache.removeWithPrefix("check_stock_")
    }
}
