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
            let body = try #require(MockURLProtocol.capturedBodies.first.flatMap { $0 })
            let sent = try JSONSerialization.jsonObject(with: body) as? [String: AnyHashable]
            #expect(request.httpMethod == "PUT", "\(update.name)")
            #expect(request.url?.path.hasSuffix("/customer/esims/123") == true, "\(update.name)")
            #expect(sent == update.body, "\(update.name)")
        }
    }

    @Test("Every eSIM update the server accepts succeeds whatever language the confirmation is in")
    func everyUpdateSucceedsWhateverTheWording() async throws {
        for reply in [#"{"message":"eSIM erfolgreich aktualisiert"}"#, #"{"message":"eSIM mise à jour avec succès"}"#, "{}"] {
            for update in everyEsimUpdate {
                MockURLProtocol.reset()
                MockURLProtocol.handler = MockSession.jsonResponse(json: reply)

                try await update.call(makeEsimsRepo())

                #expect(MockURLProtocol.capturedRequests.count == 1, "\(update.name)")
            }
        }
    }

    @Test("Every eSIM update the server accepts succeeds whatever the 2xx body holds, or with no body at all")
    func everyUpdateSucceedsWhateverTheBody() async {
        let answers: [(status: Int, body: String?)] = [
            (204, nil), (200, nil), (200, "\"ok\""), (200, "[]"), (200, #"{"message":{"en":"saved"}}"#), (200, "OK"), (201, #"{"message":null}"#)
        ]
        for answer in answers {
            for update in everyEsimUpdate {
                MockURLProtocol.reset()
                MockURLProtocol.handler = { request in
                    guard let url = request.url else { throw URLError(.badURL) }
                    let response = HTTPURLResponse(url: url, statusCode: answer.status, httpVersion: "HTTP/1.1", headerFields: nil)!
                    return (response, answer.body.map { Data($0.utf8) })
                }

                do {
                    try await update.call(makeEsimsRepo())
                } catch {
                    Issue.record("\(update.name) threw \(String(reflecting: error)) on HTTP \(answer.status) with body \(answer.body ?? "none")")
                }
            }
        }
    }

    @Test("Every eSIM update the server refuses throws apiError with the server's status and message")
    func everyUpdateThrowsWhenTheServerRefuses() async {
        for update in everyEsimUpdate {
            MockURLProtocol.reset()
            MockURLProtocol.handler = MockSession.jsonResponse(statusCode: 400, json: #"{"detail":"That name is already taken"}"#)

            do {
                try await update.call(makeEsimsRepo())
                Issue.record("\(update.name) did not throw")
            } catch {
                guard case .apiError(let statusCode, let message, _)? = error as? SdkError else {
                    Issue.record("\(update.name) threw \(error), expected apiError")
                    continue
                }
                #expect(statusCode == 400, "\(update.name)")
                #expect(message == "That name is already taken", "\(update.name)")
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

    private func serveAnEsimWhoseSlowReadsAnswerWhatWasSavedWhenTheyArrived(_ saved: LockedBox<String>, readsBeforeTheUpdate gate: TestGate) {
        MockURLProtocol.handler = { request in
            guard let url = request.url else { throw URLError(.badURL) }
            let response = HTTPURLResponse(url: url, statusCode: 200, httpVersion: "HTTP/1.1", headerFields: ["Content-Type": "application/json"])!
            if request.httpMethod == "PUT" {
                saved.value = "after"
                return (response, Data(#"{"message":"eSIM updated successfully"}"#.utf8))
            }
            let answered = saved.value
            if answered == "before" {
                gate.passBlocking()
            }
            let esim = #"{"iccid":"123","esim_name":"\#(answered)"}"#
            let isList = !url.path.contains("/details")
            return (response, Data((isList ? #"{"count":1,"results":[\#(esim)]}"# : esim).utf8))
        }
    }

    @Test("Every eSIM update: a list read that was on its way during the update is not served from the cache afterwards")
    func listReadOnItsWayDuringAnUpdateIsNotCached() async throws {
        for update in everyEsimUpdate {
            MockURLProtocol.reset()
            let gate = TestGate()
            serveAnEsimWhoseSlowReadsAnswerWhatWasSavedWhenTheyArrived(LockedBox("before"), readsBeforeTheUpdate: gate)
            let repo = makeEsimsRepo()

            let readOnItsWay = Task { try await repo.fetchEsims(archivedEsims: false) }
            #expect(await gate.reached(), "\(update.name): the read never reached the server")
            try await update.call(repo)
            gate.open()
            #expect(try await readOnItsWay.value.first?.esimName == "before", "\(update.name)")
            let afterwards = try await repo.fetchEsims(archivedEsims: false)

            #expect(afterwards.first?.esimName == "after", "\(update.name): the list after the update holds \(afterwards.first?.esimName ?? "nothing")")
        }
    }

    @Test("An eSIM update: a details read that was on its way during the update is not served from the cache afterwards")
    func detailsReadOnItsWayDuringAnUpdateIsNotCached() async throws {
        MockURLProtocol.reset()
        let gate = TestGate()
        serveAnEsimWhoseSlowReadsAnswerWhatWasSavedWhenTheyArrived(LockedBox("before"), readsBeforeTheUpdate: gate)
        let repo = makeEsimsRepo()

        let readOnItsWay = Task { try await repo.fetchEsimDetails(iccid: "123") }
        #expect(await gate.reached())
        try await repo.updateEsimName(customName: "after", iccid: "123")
        gate.open()
        #expect(try await readOnItsWay.value.esimName == "before")
        let afterwards = try await repo.fetchEsimDetails(iccid: "123")

        #expect(afterwards.esimName == "after")
    }

    @Test("Every eSIM update drops what was cached while the update was being sent, also when it times out", arguments: [false, true])
    func updateDropsWhatWasCachedWhileItWasSent(timesOut: Bool) async throws {
        for update in everyEsimUpdate {
            MockURLProtocol.reset()
            let config = SdkConfig(environment: .staging, clientName: "acme", clientId: "id", clientSecret: "secret")
            let session = RecordingSessionProvider(
                initial: .authenticated(accessToken: "a", refreshToken: "r", expiresAt: Date().addingTimeInterval(3600))
            )
            let cache = SdkCache()
            let repo = EsimsRepositoryImpl(client: HTTPClient(config: config, sessionProvider: session, session: MockSession.make()), cache: cache)
            MockURLProtocol.handler = { request in
                guard let url = request.url else { throw URLError(.badURL) }
                let cached = DispatchSemaphore(value: 0)
                Task {
                    await cache.set("esims_false_legacyany_primaryany_qrfalse", value: [Esim(iccid: "123")], ttl: 600)
                    await cache.set("esim_details_123_qrfalse", value: Esim(iccid: "123"), ttl: 600)
                    cached.signal()
                }
                cached.wait()
                if timesOut {
                    throw URLError(.timedOut)
                }
                let response = HTTPURLResponse(url: url, statusCode: 200, httpVersion: "HTTP/1.1", headerFields: ["Content-Type": "application/json"])!
                return (response, Data(#"{"message":"eSIM updated successfully"}"#.utf8))
            }

            do {
                try await update.call(repo)
                #expect(!timesOut, "\(update.name) did not throw")
            } catch {
                #expect(timesOut, "\(update.name) threw \(error)")
            }

            let list: [Esim]? = await cache.get("esims_false_legacyany_primaryany_qrfalse")
            let details: Esim? = await cache.get("esim_details_123_qrfalse")
            #expect(list == nil, "\(update.name)")
            #expect(details == nil, "\(update.name)")
        }
    }
}
