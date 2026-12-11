//
//  EsimsRepositoryImpl.swift
//  EsimplifiedSDK
//  Created by Kieran on 2026/06/04.
//

import Foundation

final class EsimsRepositoryImpl: EsimsRepositoryType {

    private let client: HTTPClient
    private let cache: SdkCache

    init(client: HTTPClient, cache: SdkCache) {
        self.client = client
        self.cache = cache
    }

    func fetchEsimsResult(
        archivedEsims: Bool,
        showLegacy: Bool?,
        isPrimary: Bool?,
        includeBase64QrCode: Bool,
        forceRefresh: Bool,
        cacheTTL: TimeInterval
    ) async -> RepositoryResult<[Esim]> {
        let cacheKey = "esims_\(archivedEsims)_legacy\(showLegacy.map(String.init) ?? "any")_primary\(isPrimary.map(String.init) ?? "any")_qr\(includeBase64QrCode)"
        var parameters = [
            "show_package_details": "true",
            "show_balance_remaining": "true",
            "show_esim_details": "true",
            "order_by": "-assigned_date",
            "show_archived_esims": archivedEsims ? "true" : "false",
            "limit": "1000"
        ]
        if let showLegacy {
            parameters["show_legacy"] = showLegacy ? "true" : "false"
        }
        if let isPrimary {
            parameters["is_primary"] = isPrimary ? "true" : "false"
        }
        if includeBase64QrCode {
            parameters["include_base64_qr_code"] = "true"
        }
        return await cachedListRead(cache, key: cacheKey, forceRefresh: forceRefresh, cacheTTL: cacheTTL) {
            let response: EsimsResponse = try await client.fetch(
                endpoint: .esims,
                method: .GET,
                parameters: parameters
            )
            return response.esims
        }
    }

    func fetchEsims(
        archivedEsims: Bool,
        showLegacy: Bool?,
        isPrimary: Bool?,
        includeBase64QrCode: Bool,
        forceRefresh: Bool,
        cacheTTL: TimeInterval
    ) async throws -> [Esim] {
        try await fetchEsimsResult(
            archivedEsims: archivedEsims,
            showLegacy: showLegacy,
            isPrimary: isPrimary,
            includeBase64QrCode: includeBase64QrCode,
            forceRefresh: forceRefresh,
            cacheTTL: cacheTTL
        ).valueOrThrow()
    }

    func fetchEsimDetailsResult(
        iccid: String,
        includeBase64QrCode: Bool,
        forceRefresh: Bool,
        cacheTTL: TimeInterval
    ) async -> RepositoryResult<Esim?> {
        await cachedRead(cache, key: Self.detailsKeyPrefix(iccid) + "qr\(includeBase64QrCode)", forceRefresh: forceRefresh, cacheTTL: cacheTTL) {
            let esim: Esim = try await client.fetch(
                endpoint: .esimDetails,
                method: .GET,
                parameters: includeBase64QrCode ? ["include_base64_qr_code": "true"] : nil,
                id: iccid
            )
            return esim
        }
    }

    func fetchEsimDetails(iccid: String, includeBase64QrCode: Bool, forceRefresh: Bool, cacheTTL: TimeInterval) async throws -> Esim {
        try await fetchEsimDetailsResult(
            iccid: iccid,
            includeBase64QrCode: includeBase64QrCode,
            forceRefresh: forceRefresh,
            cacheTTL: cacheTTL
        ).requiredValue()
    }

    func updateEsimName(customName: String, iccid: String) async throws {
        try await updateEsim(iccid: iccid, body: ["esim_name": customName])
    }

    func updateEsimAutoTopUpStatus(status: Bool, iccid: String) async throws {
        try await updateEsim(iccid: iccid, body: ["auto_top_up": status])
    }

    func updateEsimArchivedStatus(status: Bool, iccid: String) async throws {
        try await updateEsim(iccid: iccid, body: ["archived": status])
    }

    func updateEsimPrimaryStatus(status: Bool, iccid: String) async throws {
        try await updateEsim(iccid: iccid, body: ["is_primary": status])
    }

    func invalidateCache() async {
        await cache.removeWithPrefix("esims_")
        await cache.removeWithPrefix("esim_details_")
    }

    private static let updateSucceededMessage = "eSIM updated successfully"
    private static let updateFailedMessage = "The update did not succeed"

    private static func detailsKeyPrefix(_ iccid: String) -> String {
        "esim_details_\(iccid)_"
    }

    private func updateEsim(iccid: String, body: Encodable) async throws {
        await cache.removeWithPrefix(Self.detailsKeyPrefix(iccid))
        await cache.removeWithPrefix("esims_")
        let response: UpdateEsimResponse = try await client.fetch(
            endpoint: .updateEsim,
            method: .PUT,
            body: body,
            id: iccid
        )
        guard response.message == Self.updateSucceededMessage else {
            let message = response.message?.trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
            throw SdkError.apiError(statusCode: 200, message: message.isEmpty ? Self.updateFailedMessage : message)
        }
    }
}
