//
//  LoyaltyRepositoryImpl.swift
//  EsimplifiedSDK
//  Created by Kieran on 2026/06/04.
//

import Foundation

final class LoyaltyRepositoryImpl: LoyaltyRepositoryType {

    private let client: HTTPClient
    private let cache: SdkCache

    init(client: HTTPClient, cache: SdkCache) {
        self.client = client
        self.cache = cache
    }

    // MARK: Kreds functions

    func fetchKredsBalanceResult(forceRefresh: Bool, cacheTTL: TimeInterval) async -> RepositoryResult<KredsLoyaltyBalanceResponse?> {
        await cachedRead(cache, key: "kreds_balance", forceRefresh: forceRefresh, cacheTTL: cacheTTL) {
            let response: KredsLoyaltyBalanceResponse = try await client.fetch(
                endpoint: .loyaltyPoints,
                method: .GET
            )
            return response
        }
    }

    func fetchKredsBalance(forceRefresh: Bool, cacheTTL: TimeInterval) async throws -> KredsLoyaltyBalanceResponse {
        try await fetchKredsBalanceResult(forceRefresh: forceRefresh, cacheTTL: cacheTTL).requiredValue()
    }

    // MARK: Mokafaa functions

    func initiateOtp(purpose: MokafaaOtpPurpose) async throws -> MokafaaOtpInitiateResponse {
        let body = MokafaaOtpInitiateRequest(purpose: purpose)
        return try await client.fetch(
            endpoint: .initiateMokafaaOtp,
            method: .POST,
            body: body
        )
    }

    func validateOtp(sessionId: String, otp: String, points: Int?, packageTypeId: Int?) async throws -> MokafaaOtpValidateResponse {
        let body = MokafaaOtpValidateRequest(sessionId: sessionId, otp: otp, points: points, packageTypeId: packageTypeId)
        return try await client.fetch(
            endpoint: .validateMokafaaOtp,
            method: .POST,
            body: body
        )
    }

    func invalidateCache() async {
        await cache.remove("kreds_balance")
    }
}
