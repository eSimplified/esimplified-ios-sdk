//
//  VisaRewardsRepositoryImpl.swift
//  EsimplifiedSDK
//  Created by Kieran on 2026/06/04.
//

import Foundation

final class VisaRewardsRepositoryImpl: VisaRewardsRepositoryType {

    private let client: HTTPClient

    init(client: HTTPClient) {
        self.client = client
    }

    func fetchVisaReward(isEU: Bool) async throws -> VisaRewardResponse {
        let body: [String: String]? = isEU ? ["vendor": "eu"] : nil
        return try await client.fetch(
            endpoint: .visaIframe,
            method: .POST,
            body: body
        )
    }

    func fetchVisaValidation(token: String) async throws -> VisaValidateResponse {
        try await client.fetch(
            endpoint: .validateVisa,
            method: .GET,
            id: token
        )
    }

    func redeemVisaReward(token: String, rewardCode: String, iccid: String?) async throws -> RedeemVisaResponse {
        var body = ["reward_type": rewardCode]
        if let iccid {
            body["iccid"] = iccid
        }
        return try await client.fetch(
            endpoint: .validateVisa,
            method: .PATCH,
            body: body,
            id: token
        )
    }
}
