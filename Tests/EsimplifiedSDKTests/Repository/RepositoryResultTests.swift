//
//  RepositoryResultTests.swift
//  EsimplifiedSDK
//

import Testing
import Foundation
@testable import EsimplifiedSDK

extension NetworkSuite {

    private func makeResultEnv() -> (HTTPClient, SdkCache) {
        let config = SdkConfig(
            environment: .staging,
            clientName: "acme",
            clientId: "id",
            clientSecret: "secret"
        )
        let session = RecordingSessionProvider(
            initial: .authenticated(accessToken: "a", refreshToken: "r",
                                    expiresAt: Date().addingTimeInterval(3600))
        )
        let client = HTTPClient(config: config, sessionProvider: session, session: MockSession.make())
        return (client, SdkCache())
    }

    // MARK: Success

    @Test("A fresh fetch reports no failure and is not stale")
    func freshFetchReportsSuccess() async {
        MockURLProtocol.reset()
        MockURLProtocol.handler = MockSession.jsonResponse(
            json: #"""
            {"count":1,"next":null,"previous":null,"results":[
              {"country_name":"Andorra","country_name_slug":"andorra","country_code":"AD",
               "country_flag":"🇦🇩","country_flag_css":"ad","is_region":false}
            ]}
            """#
        )

        let (client, cache) = makeResultEnv()
        let repo = CountriesRepositoryImpl(client: client, cache: cache)

        let result = await repo.fetchAllCountriesResult()

        #expect(result.value.count == 1)
        #expect(result.didFail == false)
        #expect(result.isStale == false)
        #expect(result.failure == nil)
    }

    // MARK: Failure With Cache — scenario 3

    @Test("A failed refresh still returns expired cache, flagged stale, with the failure")
    func failedRefreshKeepsCacheAndReportsFailure() async throws {
        MockURLProtocol.reset()
        MockURLProtocol.handler = { _ in throw URLError(.notConnectedToInternet) }

        let (client, cache) = makeResultEnv()
        await cache.set("countries_all", value: [Country(countryName: "Cached")], ttl: 0.01)
        try await Task.sleep(nanoseconds: 50_000_000)

        let repo = CountriesRepositoryImpl(client: client, cache: cache)
        let result = await repo.fetchAllCountriesResult()

        #expect(result.value.count == 1)
        #expect(result.value.first?.countryName == "Cached")
        #expect(result.isStale)
        #expect(result.didFail)
        #expect(result.isOffline)
    }

    // MARK: Failure Without Cache — scenario 4

    @Test("A failed refresh with no cache returns empty AND the failure")
    func failedRefreshWithoutCacheReportsFailure() async {
        MockURLProtocol.reset()
        MockURLProtocol.handler = MockSession.jsonResponse(
            statusCode: 500, json: #"{"detail":"upstream exploded"}"#
        )

        let (client, cache) = makeResultEnv()
        let repo = CountriesRepositoryImpl(client: client, cache: cache)

        let result = await repo.fetchAllCountriesResult()

        #expect(result.value.isEmpty)
        #expect(result.didFail)
        #expect(result.isOffline == false)
        #expect(result.isStale == false)
        #expect(result.failure?.errorDescription == "upstream exploded")
    }

    // MARK: The Old Signature Still Behaves Exactly As Before

    @Test("fetchAllCountries returns the result's value, unchanged behaviour")
    func legacySignatureReturnsValue() async throws {
        MockURLProtocol.reset()
        MockURLProtocol.handler = { _ in throw URLError(.notConnectedToInternet) }

        let (client, cache) = makeResultEnv()
        await cache.set("countries_all", value: [Country(countryName: "Cached")], ttl: 0.01)
        try await Task.sleep(nanoseconds: 50_000_000)

        let repo = CountriesRepositoryImpl(client: client, cache: cache)

        #expect(try await repo.fetchAllCountries().first?.countryName == "Cached")
    }

    // MARK: Valid Cache Short-Circuits

    @Test("A valid cache entry is returned without a request")
    func validCacheSkipsTheNetwork() async {
        MockURLProtocol.reset()
        MockURLProtocol.handler = MockSession.jsonResponse(json: #"{"count":0,"results":[]}"#)

        let (client, cache) = makeResultEnv()
        await cache.set("countries_all", value: [Country(countryName: "Cached")], ttl: 600)

        let repo = CountriesRepositoryImpl(client: client, cache: cache)
        let result = await repo.fetchAllCountriesResult()

        #expect(result.value.first?.countryName == "Cached")
        #expect(result.didFail == false)
        #expect(MockURLProtocol.capturedRequests.isEmpty)
    }

    // MARK: Esims / Orders / Packages Carry The Same Contract

    @Test("Esims: a failed fetch reports the failure instead of a silent empty list")
    func esimsReportFailure() async {
        MockURLProtocol.reset()
        MockURLProtocol.handler = { _ in throw URLError(.notConnectedToInternet) }

        let (client, cache) = makeResultEnv()
        let repo = EsimsRepositoryImpl(client: client, cache: cache)

        let result = await repo.fetchEsimsResult(archivedEsims: false)

        #expect(result.value.isEmpty)
        #expect(result.isOffline)
    }

    @Test("Orders: a failed fetch reports the failure instead of a silent empty list")
    func ordersReportFailure() async {
        MockURLProtocol.reset()
        MockURLProtocol.handler = { _ in throw URLError(.notConnectedToInternet) }

        let (client, cache) = makeResultEnv()
        let repo = OrdersRepositoryImpl(client: client, cache: cache)

        let result = await repo.fetchOrdersResult(withLoyaltyPoints: false)

        #expect(result.value.isEmpty)
        #expect(result.isOffline)
    }

    @Test("Packages: a failed country fetch reports the failure")
    func packagesReportFailure() async {
        MockURLProtocol.reset()
        MockURLProtocol.handler = { _ in throw URLError(.notConnectedToInternet) }

        let (client, cache) = makeResultEnv()
        let repo = PackagesRepositoryImpl(client: client, cache: cache)

        let result = await repo.fetchPackagesForCountryResult(
            countryCode: "AD", countryNameSlug: "andorra"
        )

        #expect(result.value == nil)
        #expect(result.isOffline)
    }
}

// MARK: - Throwing Mutations

extension NetworkSuite {

    private func makeEsimsRepo() -> EsimsRepositoryImpl {
        let config = SdkConfig(environment: .staging, clientName: "acme",
                               clientId: "id", clientSecret: "secret")
        let session = RecordingSessionProvider(
            initial: .authenticated(accessToken: "a", refreshToken: "r",
                                    expiresAt: Date().addingTimeInterval(3600))
        )
        let client = HTTPClient(config: config, sessionProvider: session, session: MockSession.make())
        return EsimsRepositoryImpl(client: client, cache: SdkCache())
    }

    private typealias EsimUpdate = (name: String, call: (EsimsRepositoryImpl) async throws -> Void, body: [String: AnyHashable])

    private var everyEsimUpdate: [EsimUpdate] {
        [
            ("updateEsimName", { try await $0.updateEsimName(customName: "Kieran's phone", iccid: "123") }, ["esim_name": "Kieran's phone"]),
            ("updateEsimAutoTopUpStatus", { try await $0.updateEsimAutoTopUpStatus(status: true, iccid: "123") }, ["auto_top_up": true]),
            ("updateEsimArchivedStatus", { try await $0.updateEsimArchivedStatus(status: true, iccid: "123") }, ["archived": true]),
            ("updateEsimPrimaryStatus", { try await $0.updateEsimPrimaryStatus(status: true, iccid: "123") }, ["is_primary": true])
        ]
    }

    @Test("Every eSIM update the server accepts returns without throwing and sends only its field")
    func everyUpdateSucceeds() async throws {
        for update in everyEsimUpdate {
            MockURLProtocol.reset()
            MockURLProtocol.handler = MockSession.jsonResponse(json: #"{"message":"eSIM updated successfully"}"#)

            try await update.call(makeEsimsRepo())

            let request = try #require(MockURLProtocol.capturedRequests.first, "\(update.name) sent nothing")
            let body = try #require(MockURLProtocol.capturedBodies.first ?? nil)
            let sent = try JSONSerialization.jsonObject(with: body) as? [String: AnyHashable]
            #expect(request.httpMethod == "PUT", "\(update.name)")
            #expect(request.url?.path.hasSuffix("/customer/esims/123") == true, "\(update.name)")
            #expect(sent == update.body, "\(update.name)")
        }
    }

    @Test("Every eSIM update throws apiError with status 200 and the server's message when the reply says it failed")
    func everyUpdateThrowsOnFailureMessage() async {
        for update in everyEsimUpdate {
            MockURLProtocol.reset()
            MockURLProtocol.handler = MockSession.jsonResponse(json: #"{"message":"That name is already taken"}"#)

            do {
                try await update.call(makeEsimsRepo())
                Issue.record("\(update.name) did not throw")
            } catch {
                guard case .apiError(let statusCode, let message, let apiCode)? = error as? SdkError else {
                    Issue.record("\(update.name) threw \(error), expected apiError")
                    continue
                }
                #expect(statusCode == 200, "\(update.name)")
                #expect(message == "That name is already taken", "\(update.name)")
                #expect(apiCode == nil, "\(update.name)")
            }
        }
    }

    @Test("Every eSIM update falls back to a fixed message when the failed reply has none")
    func everyUpdateFallsBackWhenMessageMissing() async {
        for update in everyEsimUpdate {
            MockURLProtocol.reset()
            MockURLProtocol.handler = MockSession.jsonResponse(json: #"{}"#)

            do {
                try await update.call(makeEsimsRepo())
                Issue.record("\(update.name) did not throw")
            } catch {
                #expect((error as? SdkError)?.statusCode == 200, "\(update.name)")
                #expect((error as? SdkError)?.errorDescription == "The update did not succeed", "\(update.name)")
            }
        }
    }

    @Test("Every eSIM update throws noInternetConnection when offline")
    func everyUpdateThrowsOffline() async {
        for update in everyEsimUpdate {
            MockURLProtocol.reset()
            MockURLProtocol.handler = { _ in throw URLError(.notConnectedToInternet) }

            do {
                try await update.call(makeEsimsRepo())
                Issue.record("\(update.name) did not throw")
            } catch {
                #expect((error as? SdkError)?.isOffline == true, "\(update.name)")
            }
        }
    }

    @Test("Every eSIM update throws apiError with the HTTP status, message and apiCode on a rejected request")
    func everyUpdateThrowsApiErrorOnRejection() async {
        for update in everyEsimUpdate {
            MockURLProtocol.reset()
            MockURLProtocol.handler = MockSession.jsonResponse(
                statusCode: 422, json: #"{"detail":"This eSIM is not universal","code":"not_universal"}"#
            )

            do {
                try await update.call(makeEsimsRepo())
                Issue.record("\(update.name) did not throw")
            } catch {
                guard case .apiError(let statusCode, let message, let apiCode)? = error as? SdkError else {
                    Issue.record("\(update.name) threw \(error), expected apiError")
                    continue
                }
                #expect(statusCode == 422, "\(update.name)")
                #expect(message == "This eSIM is not universal", "\(update.name)")
                #expect(apiCode == "not_universal", "\(update.name)")
            }
        }
    }

    @Test("An eSIM update drops that eSIM's cached details, with or without the QR")
    func updateDropsCachedDetails() async throws {
        MockURLProtocol.reset()
        MockURLProtocol.handler = MockSession.jsonResponse(json: #"{"message":"eSIM updated successfully"}"#)
        let config = SdkConfig(environment: .staging, clientName: "acme", clientId: "id", clientSecret: "secret")
        let session = RecordingSessionProvider(
            initial: .authenticated(accessToken: "a", refreshToken: "r", expiresAt: Date().addingTimeInterval(3600))
        )
        let cache = SdkCache()
        let repo = EsimsRepositoryImpl(client: HTTPClient(config: config, sessionProvider: session, session: MockSession.make()), cache: cache)
        await cache.set("esim_details_123_qrfalse", value: Esim(iccid: "123"), ttl: 600)
        await cache.set("esim_details_123_qrtrue", value: Esim(iccid: "123"), ttl: 600)
        await cache.set("esim_details_999_qrfalse", value: Esim(iccid: "123"), ttl: 600)

        try await repo.updateEsimName(customName: "New", iccid: "123")

        let withoutQr: Esim? = await cache.get("esim_details_123_qrfalse")
        let withQr: Esim? = await cache.get("esim_details_123_qrtrue")
        let other: Esim? = await cache.get("esim_details_999_qrfalse")
        #expect(withoutQr == nil)
        #expect(withQr == nil)
        #expect(other != nil)
    }
}
