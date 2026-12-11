//
//  EsimsRepositoryType.swift
//  EsimplifiedSDK
//  Created by Kieran on 2026/06/04.
//

import Foundation

public protocol EsimsRepositoryType {
    func fetchEsims(archivedEsims: Bool, showLegacy: Bool?, isPrimary: Bool?, includeBase64QrCode: Bool, forceRefresh: Bool, cacheTTL: TimeInterval) async throws -> [Esim]
    func fetchEsimsResult(archivedEsims: Bool, showLegacy: Bool?, isPrimary: Bool?, includeBase64QrCode: Bool, forceRefresh: Bool, cacheTTL: TimeInterval) async -> RepositoryResult<[Esim]>
    func fetchEsimDetails(iccid: String, includeBase64QrCode: Bool, forceRefresh: Bool, cacheTTL: TimeInterval) async throws -> Esim
    func fetchEsimDetailsResult(iccid: String, includeBase64QrCode: Bool, forceRefresh: Bool, cacheTTL: TimeInterval) async -> RepositoryResult<Esim?>
    func updateEsimName(customName: String, iccid: String) async throws
    func updateEsimAutoTopUpStatus(status: Bool, iccid: String) async throws
    func updateEsimArchivedStatus(status: Bool, iccid: String) async throws
    func updateEsimPrimaryStatus(status: Bool, iccid: String) async throws
    func invalidateCache() async
}

public extension EsimsRepositoryType {

    func fetchEsims(
        archivedEsims: Bool,
        showLegacy: Bool? = nil,
        isPrimary: Bool? = nil,
        includeBase64QrCode: Bool = false,
        forceRefresh: Bool = false
    ) async throws -> [Esim] {
        try await fetchEsims(
            archivedEsims: archivedEsims,
            showLegacy: showLegacy,
            isPrimary: isPrimary,
            includeBase64QrCode: includeBase64QrCode,
            forceRefresh: forceRefresh,
            cacheTTL: 86400
        )
    }

    func fetchEsimsResult(
        archivedEsims: Bool,
        showLegacy: Bool? = nil,
        isPrimary: Bool? = nil,
        includeBase64QrCode: Bool = false,
        forceRefresh: Bool = false
    ) async -> RepositoryResult<[Esim]> {
        await fetchEsimsResult(
            archivedEsims: archivedEsims,
            showLegacy: showLegacy,
            isPrimary: isPrimary,
            includeBase64QrCode: includeBase64QrCode,
            forceRefresh: forceRefresh,
            cacheTTL: 86400
        )
    }

    func fetchEsimDetails(
        iccid: String,
        includeBase64QrCode: Bool = false,
        forceRefresh: Bool = false
    ) async throws -> Esim {
        try await fetchEsimDetails(
            iccid: iccid,
            includeBase64QrCode: includeBase64QrCode,
            forceRefresh: forceRefresh,
            cacheTTL: 300
        )
    }

    func fetchEsimDetailsResult(
        iccid: String,
        includeBase64QrCode: Bool = false,
        forceRefresh: Bool = false
    ) async -> RepositoryResult<Esim?> {
        await fetchEsimDetailsResult(
            iccid: iccid,
            includeBase64QrCode: includeBase64QrCode,
            forceRefresh: forceRefresh,
            cacheTTL: 300
        )
    }
}
