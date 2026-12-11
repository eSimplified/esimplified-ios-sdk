//
//  RepositoryTests.swift
//  EsimplifiedSDK
//

import Testing
import Foundation
@testable import EsimplifiedSDK

extension NetworkSuite {

    private func makeRepoEnv(
        initial: AuthState = .authenticated(accessToken: "a", refreshToken: "r", expiresAt: Date().addingTimeInterval(3600))
    ) -> (HTTPClient, SdkCache, RecordingSessionProvider, SdkConfig) {
        let config = SdkConfig(
            environment: .staging,
            clientName: "acme",
            clientId: "id",
            clientSecret: "secret"
        )
        let session = RecordingSessionProvider(initial: initial)
        let client = HTTPClient(config: config, sessionProvider: session, session: MockSession.make())
        let cache = SdkCache()
        return (client, cache, session, config)
    }

    // MARK: - Countries

    @Test("Countries: fetchAllCountries hits /countries with limit=1000")
    func countriesFetchAll() async throws {
        MockURLProtocol.reset()
        MockURLProtocol.handler = MockSession.jsonResponse(json: #"{"count":0,"next":null,"previous":null,"results":[]}"#)

        let (client, cache, _, _) = makeRepoEnv()
        let repo = CountriesRepositoryImpl(client: client, cache: cache)
        let countries = try await repo.fetchAllCountries()
        #expect(countries.isEmpty)

        let url = MockURLProtocol.capturedRequests.first?.url
        #expect(url?.path.contains("/countries") == true)
        let query = url.flatMap { URLComponents(url: $0, resolvingAgainstBaseURL: false)?.queryItems } ?? []
        #expect(query.contains(where: { $0.name == "limit" && $0.value == "1000" }))
    }

    @Test("Countries: invalidateCache evicts primed data, so the next customer reads from the network")
    func countriesInvalidateCacheEvictsPrimedData() async throws {
        MockURLProtocol.reset()
        MockURLProtocol.handler = MockSession.jsonResponse(json: #"{"count":0,"next":null,"previous":null,"results":[]}"#)

        let (client, cache, _, _) = makeRepoEnv()
        let repo = CountriesRepositoryImpl(client: client, cache: cache)

        _ = try await repo.fetchAllCountries()
        let callsAfterPriming = MockURLProtocol.capturedRequests.count
        #expect(callsAfterPriming == 1)

        _ = try await repo.fetchAllCountries()
        #expect(MockURLProtocol.capturedRequests.count == callsAfterPriming, "a warm cache must not hit the network")

        await repo.invalidateCache()
        _ = try await repo.fetchAllCountries()

        #expect(MockURLProtocol.capturedRequests.count == callsAfterPriming + 1, "after invalidating, the read must hit the network")
    }

    @Test("Countries: fetchAllCountries returns expired cache on network failure")
    func countriesExpiredCacheFallback() async throws {
        MockURLProtocol.reset()
        MockURLProtocol.handler = MockSession.jsonResponse(statusCode: 500, json: #"{"error":"server","detail":"down"}"#)

        let (client, cache, _, _) = makeRepoEnv()
        await cache.set("countries_all", value: [Country(countryName: "Cached")], ttl: 0.01)
        try? await Task.sleep(nanoseconds: 50_000_000)

        let repo = CountriesRepositoryImpl(client: client, cache: cache)
        let countries = try await repo.fetchAllCountries()
        #expect(countries.count == 1)
        #expect(countries.first?.countryName == "Cached")
    }

    @Test("Countries: fetchPopularCountries hits /countries with region=Popular and keeps the server order")
    func countriesFetchPopular() async throws {
        MockURLProtocol.reset()
        MockURLProtocol.handler = MockSession.jsonResponse(json: #"{"count":2,"next":null,"previous":null,"results":[{"country_name":"Spain","country_name_slug":"spain","country_code":"ES","country_flag":"","country_flag_css":"","is_region":false},{"country_name":"France","country_name_slug":"france","country_code":"FR","country_flag":"","country_flag_css":"","is_region":false}]}"#)

        let (client, cache, _, _) = makeRepoEnv()
        let repo = CountriesRepositoryImpl(client: client, cache: cache)
        let countries = try await repo.fetchPopularCountries()
        #expect(countries.map(\.countryName) == ["Spain", "France"])

        let url = MockURLProtocol.capturedRequests.first?.url
        #expect(url?.path.contains("/countries") == true)
        let query = url.flatMap { URLComponents(url: $0, resolvingAgainstBaseURL: false)?.queryItems } ?? []
        #expect(query.contains(where: { $0.name == "region" && $0.value == "Popular" }))

        _ = try await repo.fetchPopularCountries()
        #expect(MockURLProtocol.capturedRequests.count == 1, "a warm cache must not hit the network")
    }

    @Test("Countries: searchCountries hits /search with search_term")
    func countriesSearch() async throws {
        MockURLProtocol.reset()
        MockURLProtocol.handler = MockSession.jsonResponse(json: #"{"count":0,"next":null,"previous":null,"results":[]}"#)

        let (client, cache, _, _) = makeRepoEnv()
        let repo = CountriesRepositoryImpl(client: client, cache: cache)
        _ = try await repo.searchCountries(searchTerm: "canada")

        let url = MockURLProtocol.capturedRequests.first?.url
        #expect(url?.path.contains("/search") == true)
        let query = url.flatMap { URLComponents(url: $0, resolvingAgainstBaseURL: false)?.queryItems } ?? []
        #expect(query.contains(where: { $0.name == "search_term" && $0.value == "canada" }))
    }

    // MARK: - Packages

    @Test("Packages: fetchPackagesForCountry hits /packages")
    func packagesForCountry() async throws {
        MockURLProtocol.reset()
        MockURLProtocol.handler = MockSession.jsonResponse(json: #"{"count":0,"results":[]}"#)

        let (client, cache, _, _) = makeRepoEnv()
        let repo = PackagesRepositoryImpl(client: client, cache: cache)
        let response = try await repo.fetchPackagesForCountry(countryCode: "US", countryNameSlug: "united-states")
        #expect(response.packages.isEmpty)

        let url = MockURLProtocol.capturedRequests.first?.url
        #expect(url?.path.contains("/packages") == true)
    }

    @Test("Packages: fetchPackagesForCountry with a promo code sends promo_code alongside country_name_slug")
    func packagesForCountryWithPromoCode() async throws {
        MockURLProtocol.reset()
        MockURLProtocol.handler = MockSession.jsonResponse(json: #"{"count":0,"results":[]}"#)

        let (client, cache, _, _) = makeRepoEnv()
        let repo = PackagesRepositoryImpl(client: client, cache: cache)
        let response = try await repo.fetchPackagesForCountry(countryCode: "AU", countryNameSlug: "australia", promoCode: "EXAMPLE10")
        #expect(response.packages.isEmpty)

        let url = MockURLProtocol.capturedRequests.first?.url
        #expect(url?.absoluteString.contains("/api/v2/packages/?") == true)
        let query = url.flatMap { URLComponents(url: $0, resolvingAgainstBaseURL: false)?.queryItems } ?? []
        #expect(query.contains(where: { $0.name == "country_name_slug" && $0.value == "australia" }))
        #expect(query.contains(where: { $0.name == "promo_code" && $0.value == "EXAMPLE10" }))
    }

    @Test("Packages: fetchPackagesForCountry without a promo code sends no promo_code")
    func packagesForCountryWithoutPromoCode() async throws {
        MockURLProtocol.reset()
        MockURLProtocol.handler = MockSession.jsonResponse(json: #"{"count":0,"results":[]}"#)

        let (client, cache, _, _) = makeRepoEnv()
        let repo = PackagesRepositoryImpl(client: client, cache: cache)
        _ = try await repo.fetchPackagesForCountry(countryCode: "AU", countryNameSlug: "australia")
        _ = try await repo.fetchPackagesForCountry(countryCode: "AU", countryNameSlug: "australia", promoCode: nil, forceRefresh: true)
        _ = try await repo.fetchPackagesForCountry(countryCode: "AU", countryNameSlug: "australia", promoCode: "", forceRefresh: true)

        #expect(MockURLProtocol.capturedRequests.count == 3)
        for request in MockURLProtocol.capturedRequests {
            let query = request.url.flatMap { URLComponents(url: $0, resolvingAgainstBaseURL: false)?.queryItems } ?? []
            #expect(query.contains(where: { $0.name == "country_name_slug" && $0.value == "australia" }))
            #expect(!query.contains(where: { $0.name == "promo_code" }))
        }
    }

    @Test("Packages: a promo-coded list and a plain list are cached under different keys")
    func packagesForCountryPromoCodeCacheKey() async throws {
        MockURLProtocol.reset()
        MockURLProtocol.handler = MockSession.jsonResponse(json: #"{"count":0,"results":[]}"#)

        let (client, cache, _, _) = makeRepoEnv()
        let repo = PackagesRepositoryImpl(client: client, cache: cache)

        _ = try await repo.fetchPackagesForCountry(countryCode: "AU", countryNameSlug: "australia", promoCode: "EXAMPLE10")
        #expect(MockURLProtocol.capturedRequests.count == 1)

        _ = try await repo.fetchPackagesForCountry(countryCode: "AU", countryNameSlug: "australia", promoCode: "EXAMPLE10")
        #expect(MockURLProtocol.capturedRequests.count == 1, "a warm promo cache must not hit the network")

        _ = try await repo.fetchPackagesForCountry(countryCode: "AU", countryNameSlug: "australia")
        #expect(MockURLProtocol.capturedRequests.count == 2, "a plain list must never be served from the promo cache")

        _ = try await repo.fetchPackagesForCountry(countryCode: "AU", countryNameSlug: "australia", promoCode: "EXAMPLE10")
        _ = try await repo.fetchPackagesForCountry(countryCode: "AU", countryNameSlug: "australia")
        #expect(MockURLProtocol.capturedRequests.count == 2, "both lists are now warm")
    }

    @Test("Packages: fetchPackagesForTopUpEsim throws the server error when nothing is cached")
    func packagesTopUpErrorThrows() async throws {
        MockURLProtocol.reset()
        MockURLProtocol.handler = MockSession.jsonResponse(statusCode: 500, json: #"{"error":"x","detail":"y"}"#)

        let (client, cache, _, _) = makeRepoEnv()
        let repo = PackagesRepositoryImpl(client: client, cache: cache)
        do {
            _ = try await repo.fetchPackagesForTopUpEsim(iccid: "1234567890")
            Issue.record("Expected throw")
        } catch let SdkError.apiError(statusCode, message, _) {
            #expect(statusCode == 500)
            #expect(message == "y")
        }
    }

    // MARK: - Esims

    @Test("Esims: fetchEsims hits /customer/esims with archived param")
    func esimsFetch() async throws {
        MockURLProtocol.reset()
        MockURLProtocol.handler = MockSession.jsonResponse(json: #"{"count":0,"results":[]}"#)

        let (client, cache, _, _) = makeRepoEnv()
        let repo = EsimsRepositoryImpl(client: client, cache: cache)
        _ = try await repo.fetchEsims(archivedEsims: true)

        let url = MockURLProtocol.capturedRequests.first?.url
        #expect(url?.path.contains("/customer/esims") == true)
    }

    @Test("Esims: updateEsimName returns on success and invalidates cache")
    func esimsUpdateName() async throws {
        MockURLProtocol.reset()
        MockURLProtocol.handler = MockSession.jsonResponse(json: #"{"message":"eSIM updated successfully"}"#)

        let (client, cache, _, _) = makeRepoEnv()
        await cache.set("esim_details_X_qrfalse", value: "stale", ttl: 3600)

        let repo = EsimsRepositoryImpl(client: client, cache: cache)
        try await repo.updateEsimName(customName: "My SIM", iccid: "X")

        let cached: String? = await cache.get("esim_details_X_qrfalse")
        #expect(cached == nil)
    }

    @Test("eSIMs: an omitted showLegacy sends no show_legacy parameter")
    func esimsOmitsShowLegacyWhenNil() async throws {
        MockURLProtocol.reset()
        MockURLProtocol.handler = MockSession.jsonResponse(json: #"{"count":0,"results":[]}"#)

        let (client, cache, _, _) = makeRepoEnv()
        let repo = EsimsRepositoryImpl(client: client, cache: cache)
        _ = try await repo.fetchEsims(archivedEsims: true, forceRefresh: true)

        let query = MockURLProtocol.capturedRequests.first?.url?.query ?? ""
        #expect(query.contains("show_archived_esims=true"))
        #expect(!query.contains("show_legacy"))
    }

    @Test("eSIMs: an explicit showLegacy is still sent", arguments: [true, false])
    func esimsSendsExplicitShowLegacy(showLegacy: Bool) async throws {
        MockURLProtocol.reset()
        MockURLProtocol.handler = MockSession.jsonResponse(json: #"{"count":0,"results":[]}"#)

        let (client, cache, _, _) = makeRepoEnv()
        let repo = EsimsRepositoryImpl(client: client, cache: cache)
        _ = try await repo.fetchEsims(archivedEsims: false, showLegacy: showLegacy, forceRefresh: true)

        let query = MockURLProtocol.capturedRequests.first?.url?.query ?? ""
        #expect(query.contains("show_legacy=\(showLegacy)"))
    }

    // MARK: - Orders

    @Test("Orders: fetchOrders hits /customer/orders")
    func ordersFetchAll() async throws {
        MockURLProtocol.reset()
        MockURLProtocol.handler = MockSession.jsonResponse(json: #"{"count":0,"results":[]}"#)

        let (client, cache, _, _) = makeRepoEnv()
        let repo = OrdersRepositoryImpl(client: client, cache: cache)
        let orders = try await repo.fetchOrders(withLoyaltyPoints: false)
        #expect(orders.isEmpty)

        let url = MockURLProtocol.capturedRequests.first?.url
        #expect(url?.path.contains("/customer/orders") == true)
    }

    @Test("Orders: fetchOrders with loyalty points adds used_points=true")
    func ordersWithLoyaltyPoints() async throws {
        MockURLProtocol.reset()
        MockURLProtocol.handler = MockSession.jsonResponse(json: #"{"count":0,"results":[]}"#)

        let (client, cache, _, _) = makeRepoEnv()
        let repo = OrdersRepositoryImpl(client: client, cache: cache)
        _ = try await repo.fetchOrders(withLoyaltyPoints: true)

        let url = MockURLProtocol.capturedRequests.first?.url
        let query = url.flatMap { URLComponents(url: $0, resolvingAgainstBaseURL: false)?.queryItems } ?? []
        #expect(query.contains(where: { $0.name == "used_points" && $0.value == "true" }))
    }

    @Test("Orders: trackedOrder POSTs the order and returns on success")
    func ordersTrackedSucceeds() async throws {
        MockURLProtocol.reset()
        MockURLProtocol.handler = MockSession.jsonResponse(json: #"{"detail":"ok","conversion_tracked":true}"#)

        let (client, cache, _, _) = makeRepoEnv()
        let repo = OrdersRepositoryImpl(client: client, cache: cache)
        try await repo.trackedOrder(orderUUID: "uuid-abc")

        let request = MockURLProtocol.capturedRequests.first
        #expect(request?.httpMethod == "POST")
        #expect(request?.url?.path.hasSuffix("/customer/orders/uuid-abc") == true)
    }

    @Test("Orders: trackedOrder throws the server error instead of swallowing it")
    func ordersTrackedThrows() async throws {
        MockURLProtocol.reset()
        MockURLProtocol.handler = MockSession.jsonResponse(statusCode: 500, json: #"{"error":"x","detail":"y","code":"track_failed"}"#)

        let (client, cache, _, _) = makeRepoEnv()
        let repo = OrdersRepositoryImpl(client: client, cache: cache)
        do {
            try await repo.trackedOrder(orderUUID: "uuid-abc")
            Issue.record("Expected throw")
        } catch let SdkError.apiError(statusCode, message, apiCode) {
            #expect(statusCode == 500)
            #expect(message == "y")
            #expect(apiCode == "track_failed")
        }
    }

    @Test("Orders: trackedOrder throws noInternetConnection when offline")
    func ordersTrackedThrowsOffline() async {
        MockURLProtocol.reset()
        MockURLProtocol.handler = { _ in throw URLError(.notConnectedToInternet) }

        let (client, cache, _, _) = makeRepoEnv()
        let repo = OrdersRepositoryImpl(client: client, cache: cache)
        do {
            try await repo.trackedOrder(orderUUID: "uuid-abc")
            Issue.record("Expected throw")
        } catch {
            #expect((error as? SdkError)?.isOffline == true)
        }
    }

    // MARK: - Payments

    @Test("Payments: fetchPayment hits /payments with POST")
    func paymentsCreate() async throws {
        MockURLProtocol.reset()
        let json = #"{"detail":"ok","data":{"uri":"pi_secret","order_id":"o1","is_intent":true}}"#
        MockURLProtocol.handler = MockSession.jsonResponse(json: json)

        let (client, _, session, _) = makeRepoEnv()
        let repo = PaymentsRepositoryImpl(client: client, sessionProvider: session)
        let data = try await repo.fetchPayment(
            transactionType: .buy,
            packageTypeId: 42,
            iccid: nil,
            autoTopUp: false,
            savePaymentDetail: true,
            loyaltyPointsAmount: nil
        )
        #expect(data.uri == "pi_secret")
        #expect(data.orderID == "o1")

        let captured = MockURLProtocol.capturedRequests.first
        #expect(captured?.httpMethod == "POST")
        #expect(captured?.url?.path.contains("/payments") == true)
    }

    @Test("Payments: startSmartPayPayment POSTs /payments with smartpay and redirect_url")
    func paymentsSmartPay() async throws {
        MockURLProtocol.reset()
        MockURLProtocol.handler = MockSession.jsonResponse(statusCode: 201, json: #"{"detail":"ok","data":{"uri":"https://osim.stage.esimplified.io/api/v2/payments/smartpay/checkout/tok/","order_id":"o1","is_intent":false}}"#)
        let (client, _, session, _) = makeRepoEnv()
        let repo = PaymentsRepositoryImpl(client: client, sessionProvider: session)
        let data = try await repo.startSmartPayPayment(transactionType: .buy, packageTypeId: 46576, iccid: nil,
                                                       loyaltyPointsAmount: nil, redirectUrl: "https://osim-preview.vercel.app/order")
        #expect(data.orderID == "o1")
        #expect(data.uri?.contains("/payments/smartpay/checkout/") == true)
        let firstBody: Data? = MockURLProtocol.capturedBodies.first ?? nil
        let body = try #require(firstBody)
        let json = try JSONSerialization.jsonObject(with: body) as? [String: Any]
        #expect(json?["payment_method"] as? String == "smartpay")
        #expect(json?["redirect_url"] as? String == "https://osim-preview.vercel.app/order")
        #expect(json?["auto_top_up"] as? Bool == false)
        #expect(json?["save_payment_method"] == nil)
        #expect(json?["stored_payment_method"] == nil)
        #expect(json?["package_type_id"] as? String == "46576")
    }

    @Test("Payments: sendKredsQuote hits /payments/quote")
    func paymentsKredsQuoteEndpoint() async throws {
        MockURLProtocol.reset()
        MockURLProtocol.handler = MockSession.jsonResponse(statusCode: 400, json: #"{"error":"x","detail":"sentinel"}"#)

        let (client, _, session, _) = makeRepoEnv()
        let repo = PaymentsRepositoryImpl(client: client, sessionProvider: session)

        do {
            _ = try await repo.sendKredsQuote(packageTypeId: 42, loyaltyPointsAmount: 10.0)
            Issue.record("Expected throw")
        } catch let SdkError.apiError(_, message, _) {
            #expect(message == "sentinel")
        }

        let url = MockURLProtocol.capturedRequests.first?.url
        #expect(url?.path.contains("/payments/quote") == true)
    }

    @Test("Payments: fetchPaymentMethods GETs /customer/payment-methods/ and decodes the saved cards")
    func paymentsSavedMethods() async throws {
        MockURLProtocol.reset()
        let json = #"[{"payment_method_id":"pm_1","card_brand":"visa","card_last4":"4242","card_exp_month":2,"card_exp_year":2044}]"#
        MockURLProtocol.handler = MockSession.jsonResponse(json: json)

        let (client, _, session, _) = makeRepoEnv()
        let repo = PaymentsRepositoryImpl(client: client, sessionProvider: session)
        let methods = try await repo.fetchPaymentMethods(discountCode: nil)

        #expect(methods == [SavedPaymentMethod(paymentMethodID: "pm_1", cardBrand: "visa", cardLast4: "4242", cardExpMonth: 2, cardExpYear: 2044)])
        let captured = MockURLProtocol.capturedRequests.first
        #expect(captured?.httpMethod == "GET")
        #expect(captured?.url?.absoluteString.hasSuffix("/api/v2/customer/payment-methods/") == true)
        #expect(captured?.url?.query == nil)
        #expect(captured?.value(forHTTPHeaderField: "Authorization") == "Bearer a")
    }

    @Test("Payments: payWithStoredPaymentMethod POSTs /payments with stored_payment_method and no save or auto top-up flags")
    func paymentsStoredMethod() async throws {
        MockURLProtocol.reset()
        MockURLProtocol.handler = MockSession.jsonResponse(json: #"{"detail":"ok","data":{"order_id":"o9"}}"#)

        let (client, _, session, _) = makeRepoEnv()
        let repo = PaymentsRepositoryImpl(client: client, sessionProvider: session)
        let data = try await repo.payWithStoredPaymentMethod("pm_1", transactionType: .topUp, packageTypeId: 42, iccid: "8901")

        #expect(data.orderID == "o9")
        let captured = MockURLProtocol.capturedRequests.first
        #expect(captured?.httpMethod == "POST")
        #expect(captured?.url?.absoluteString.hasSuffix("/api/v2/payments/") == true)
        #expect(captured?.value(forHTTPHeaderField: "Authorization") == "Bearer a")
        let firstBody: Data? = MockURLProtocol.capturedBodies.first ?? nil
        let body = try #require(firstBody)
        let json = try #require(try JSONSerialization.jsonObject(with: body) as? [String: Any])
        #expect(json["stored_payment_method"] as? String == "pm_1")
        #expect(json["payment_method"] as? String == "stripe_intent")
        #expect(json["package_type_id"] as? String == "42")
        #expect(json["iccid"] as? String == "8901")
        #expect(json["auto_top_up"] == nil)
        #expect(json["save_payment_method"] == nil)
    }

    @Test("Payments: fetchPaymentMethods(discountCode:) GETs /customer/payment-methods/ filtered by discount_code")
    func paymentsSavedMethodsEligibleForDiscount() async throws {
        MockURLProtocol.reset()
        let json = #"[{"payment_method_id":"pm_1","card_brand":"visa","card_last4":"4242","card_exp_month":2,"card_exp_year":2044}]"#
        MockURLProtocol.handler = MockSession.jsonResponse(json: json)

        let (client, _, session, _) = makeRepoEnv()
        let repo = PaymentsRepositoryImpl(client: client, sessionProvider: session)
        let methods = try await repo.fetchPaymentMethods(discountCode: "EXAMPLE10")

        #expect(methods == [SavedPaymentMethod(paymentMethodID: "pm_1", cardBrand: "visa", cardLast4: "4242", cardExpMonth: 2, cardExpYear: 2044)])
        let captured = MockURLProtocol.capturedRequests.first
        #expect(captured?.httpMethod == "GET")
        #expect(captured?.url?.absoluteString.hasSuffix("/api/v2/customer/payment-methods/?discount_code=EXAMPLE10") == true)
        #expect(captured?.value(forHTTPHeaderField: "Authorization") == "Bearer a")
    }

    @Test("Payments: deletePaymentMethod DELETEs /customer/payment-methods/{id}/ and returns the confirmation")
    func paymentsDeleteMethodConfirmation() async throws {
        MockURLProtocol.reset()
        MockURLProtocol.handler = MockSession.jsonResponse(json: #"{"detail":"Payment method removed."}"#)

        let (client, _, session, _) = makeRepoEnv()
        let repo = PaymentsRepositoryImpl(client: client, sessionProvider: session)
        let response = try await repo.deletePaymentMethod("pm_1")
        #expect(response.detail == "Payment method removed.")

        let captured = MockURLProtocol.capturedRequests.first
        #expect(captured?.httpMethod == "DELETE")
        #expect(captured?.url?.absoluteString.hasSuffix("/api/v2/customer/payment-methods/pm_1/") == true)
        #expect(captured?.value(forHTTPHeaderField: "Authorization") == "Bearer a")
        let firstBody: Data? = MockURLProtocol.capturedBodies.first ?? nil
        #expect(firstBody == nil)
    }

    @Test("Payments: deletePaymentMethod accepts a 200 with an empty JSON object")
    func paymentsDeleteMethodJsonBody() async throws {
        MockURLProtocol.reset()
        MockURLProtocol.handler = MockSession.jsonResponse(json: "{}")

        let (client, _, session, _) = makeRepoEnv()
        let repo = PaymentsRepositoryImpl(client: client, sessionProvider: session)
        let response = try await repo.deletePaymentMethod("pm_1")

        #expect(response.detail == nil)
        #expect(MockURLProtocol.capturedRequests.count == 1)
    }

    @Test("Payments: deletePaymentMethod surfaces a 404 as apiError")
    func paymentsDeleteMethodNotFound() async throws {
        MockURLProtocol.reset()
        MockURLProtocol.handler = MockSession.jsonResponse(statusCode: 404, json: #"{"error":"not_found","detail":"Payment method not found."}"#)

        let (client, _, session, _) = makeRepoEnv()
        let repo = PaymentsRepositoryImpl(client: client, sessionProvider: session)

        do {
            _ = try await repo.deletePaymentMethod("pm_missing")
            Issue.record("Expected throw")
        } catch let SdkError.apiError(statusCode, message, _) {
            #expect(statusCode == 404)
            #expect(message == "Payment method not found.")
        }
    }

    @Test("Payments: createPaymentMethodSetupIntent POSTs /customer/payment-methods/setup-intent/ with no body")
    func paymentsCreateSetupIntent() async throws {
        MockURLProtocol.reset()
        let json = #"{"client_secret":"seti_1_secret_2","customer_id":"cus_9"}"#
        MockURLProtocol.handler = MockSession.jsonResponse(statusCode: 201, json: json)

        let (client, _, session, _) = makeRepoEnv()
        let repo = PaymentsRepositoryImpl(client: client, sessionProvider: session)
        let intent = try await repo.createPaymentMethodSetupIntent()

        #expect(intent == PaymentMethodSetupIntent(clientSecret: "seti_1_secret_2", customerID: "cus_9"))
        let captured = MockURLProtocol.capturedRequests.first
        #expect(captured?.httpMethod == "POST")
        #expect(captured?.url?.absoluteString.hasSuffix("/api/v2/customer/payment-methods/setup-intent/") == true)
        #expect(captured?.value(forHTTPHeaderField: "Authorization") == "Bearer a")
        let firstBody: Data? = MockURLProtocol.capturedBodies.first ?? nil
        #expect(firstBody == nil)
    }

    @Test("Payments: verifyPaymentMethod POSTs /customer/payment-methods/verify/ with the card and discount code")
    func paymentsVerifyMethod() async throws {
        MockURLProtocol.reset()
        let json = #"{"payment_method_id":"pm_1","card_brand":"visa","card_last4":"4242","card_exp_month":2,"card_exp_year":2044}"#
        MockURLProtocol.handler = MockSession.jsonResponse(json: json)

        let (client, _, session, _) = makeRepoEnv()
        let repo = PaymentsRepositoryImpl(client: client, sessionProvider: session)
        let method = try await repo.verifyPaymentMethod("pm_1", discountCode: "EXAMPLE10")

        #expect(method == SavedPaymentMethod(paymentMethodID: "pm_1", cardBrand: "visa", cardLast4: "4242", cardExpMonth: 2, cardExpYear: 2044))
        let captured = MockURLProtocol.capturedRequests.first
        #expect(captured?.httpMethod == "POST")
        #expect(captured?.url?.absoluteString.hasSuffix("/api/v2/customer/payment-methods/verify/") == true)
        #expect(captured?.value(forHTTPHeaderField: "Authorization") == "Bearer a")
        let firstBody: Data? = MockURLProtocol.capturedBodies.first ?? nil
        let body = try #require(firstBody)
        let sent = try #require(try JSONSerialization.jsonObject(with: body) as? [String: Any])
        #expect(sent["payment_method_id"] as? String == "pm_1")
        #expect(sent["discount_code"] as? String == "EXAMPLE10")
        #expect(sent.count == 2)
    }

    @Test("Payments: verifyPaymentMethod surfaces an ineligible card as a 400 with the backend detail")
    func paymentsVerifyMethodIneligible() async throws {
        MockURLProtocol.reset()
        let detail = "This offer is only available with eligible partner bank cards. Please pay with an eligible card to claim the offer."
        MockURLProtocol.handler = MockSession.jsonResponse(statusCode: 400, json: #"{"error":"x","detail":"\#(detail)"}"#)

        let (client, _, session, _) = makeRepoEnv()
        let repo = PaymentsRepositoryImpl(client: client, sessionProvider: session)

        do {
            _ = try await repo.verifyPaymentMethod("pm_1", discountCode: "EXAMPLE10")
            Issue.record("Expected throw")
        } catch let SdkError.apiError(statusCode, message, _) {
            #expect(statusCode == 400)
            #expect(message == detail)
        }
    }

    @Test("Payments: payWithStoredPaymentMethod with a discount code sends discount_code and no save or auto top-up flags")
    func paymentsStoredMethodWithDiscountCode() async throws {
        MockURLProtocol.reset()
        MockURLProtocol.handler = MockSession.jsonResponse(json: #"{"detail":"ok","data":{"order_id":"o9"}}"#)

        let (client, _, session, _) = makeRepoEnv()
        let repo = PaymentsRepositoryImpl(client: client, sessionProvider: session)
        let data = try await repo.payWithStoredPaymentMethod("pm_1", transactionType: .buy, packageTypeId: 42, iccid: nil, discountCode: "EXAMPLE10")

        #expect(data.orderID == "o9")
        let captured = MockURLProtocol.capturedRequests.first
        #expect(captured?.httpMethod == "POST")
        #expect(captured?.url?.absoluteString.hasSuffix("/api/v2/payments/") == true)
        let firstBody: Data? = MockURLProtocol.capturedBodies.first ?? nil
        let body = try #require(firstBody)
        let json = try #require(try JSONSerialization.jsonObject(with: body) as? [String: Any])
        #expect(json["stored_payment_method"] as? String == "pm_1")
        #expect(json["discount_code"] as? String == "EXAMPLE10")
        #expect(json["payment_method"] as? String == "stripe_intent")
        #expect(json["package_type_id"] as? String == "42")
        #expect(json["auto_top_up"] == nil)
        #expect(json["save_payment_method"] == nil)
    }

    @Test("Payments: payWithStoredPaymentMethod without a discount code sends no discount_code")
    func paymentsStoredMethodWithoutDiscountCode() async throws {
        MockURLProtocol.reset()
        MockURLProtocol.handler = MockSession.jsonResponse(json: #"{"detail":"ok","data":{"order_id":"o9"}}"#)

        let (client, _, session, _) = makeRepoEnv()
        let repo = PaymentsRepositoryImpl(client: client, sessionProvider: session)
        _ = try await repo.payWithStoredPaymentMethod("pm_1", transactionType: .buy, packageTypeId: 42, iccid: nil)

        let firstBody: Data? = MockURLProtocol.capturedBodies.first ?? nil
        let body = try #require(firstBody)
        let json = try #require(try JSONSerialization.jsonObject(with: body) as? [String: Any])
        #expect(json["stored_payment_method"] as? String == "pm_1")
        #expect(json["discount_code"] == nil)
    }

    // MARK: - PromoCode

    @Test("PromoCode: applyPromocode hits promo_code endpoint")
    func promoCodeApply() async throws {
        MockURLProtocol.reset()
        let json = #"{"valid":true,"discount_code":"SAVE","discount_percentage":0.1,"detail":"applied"}"#
        MockURLProtocol.handler = MockSession.jsonResponse(json: json)

        let (client, _, _, _) = makeRepoEnv()
        let repo = PromoCodeRepositoryImpl(client: client)
        let response = try await repo.applyPromocode(code: "SAVE")
        #expect(response.isValid == true)
        #expect(response.discountCode == "SAVE")

        let url = MockURLProtocol.capturedRequests.first?.url
        #expect(url?.path.contains("promo_code") == true)
    }

    @Test("PromoCode: deletePromocode uses DELETE method")
    func promoCodeDelete() async throws {
        MockURLProtocol.reset()
        let json = #"{"valid":false,"discount_code":"","discount_percentage":0,"detail":"removed"}"#
        MockURLProtocol.handler = MockSession.jsonResponse(json: json)

        let (client, _, _, _) = makeRepoEnv()
        let repo = PromoCodeRepositoryImpl(client: client)
        _ = try await repo.deletePromocode()

        let req = MockURLProtocol.capturedRequests.first
        #expect(req?.httpMethod == "DELETE")
        #expect(req?.httpBody == nil)
        #expect(req?.url?.query == nil)
    }

    // MARK: - Loyalty / Mokafaa

    @Test("Loyalty: fetchKredsBalance hits /customer/loyalty")
    func loyaltyKredsBalance() async throws {
        MockURLProtocol.reset()
        MockURLProtocol.handler = MockSession.jsonResponse(statusCode: 400, json: #"{"error":"x","detail":"loyalty-hit"}"#)

        let (client, cache, _, _) = makeRepoEnv()
        let repo = LoyaltyRepositoryImpl(client: client, cache: cache)

        do {
            _ = try await repo.fetchKredsBalance(forceRefresh: true, cacheTTL: 3600)
            Issue.record("Expected throw")
        } catch let SdkError.apiError(_, message, _) {
            #expect(message == "loyalty-hit")
        }

        let url = MockURLProtocol.capturedRequests.first?.url
        #expect(url?.path.contains("/customer/loyalty") == true)
    }

    @Test("Loyalty: initiateOtp hits mokafaa initiate endpoint")
    func mokafaaInitiate() async throws {
        MockURLProtocol.reset()
        let json = #"{"session_id":"sess-1","expires_at":"2026-12-31","masked_phone_number":"+966*****1234"}"#
        MockURLProtocol.handler = MockSession.jsonResponse(json: json)

        let (client, cache, _, _) = makeRepoEnv()
        let repo = LoyaltyRepositoryImpl(client: client, cache: cache)
        let response = try await repo.initiateOtp(purpose: .enrollment)
        #expect(response.sessionId == "sess-1")
        #expect(response.maskedPhoneNumber == "+966*****1234")

        let url = MockURLProtocol.capturedRequests.first?.url
        #expect(url?.path.contains("loyalty/mokafaa/otp/initiate") == true)
    }

    @Test("Loyalty: validateOtp hits mokafaa validate endpoint and returns status")
    func mokafaaValidate() async throws {
        MockURLProtocol.reset()
        let json = #"{"status":"confirmed","points_redeemed":500,"points_balance":1500}"#
        MockURLProtocol.handler = MockSession.jsonResponse(json: json)

        let (client, cache, _, _) = makeRepoEnv()
        let repo = LoyaltyRepositoryImpl(client: client, cache: cache)
        let response = try await repo.validateOtp(sessionId: "sess-1", otp: "123456", points: 500)
        #expect(response.status == .confirmed)
        #expect(response.pointsRedeemed == 500)
        #expect(response.pointsBalance == 1500)

        let url = MockURLProtocol.capturedRequests.first?.url
        #expect(url?.path.contains("loyalty/mokafaa/otp/validate") == true)
    }

    // MARK: - User

    @Test("User: fetchProfile hits GET customer/ and reads referral_code")
    func userFetchProfile() async throws {
        MockURLProtocol.reset()
        let json = #"{"email":"a@b.com","referral_code":"REF123","signed_in_with_provider":true,"receive_marketing_email":true,"receive_viber_messages":false,"loyalty_provider":"kreds"}"#
        MockURLProtocol.handler = MockSession.jsonResponse(json: json)

        let (client, _, _, _) = makeRepoEnv()
        let repo = UserRepositoryImpl(client: client)
        let user = try await repo.fetchProfile()
        #expect(user.referralCode == "REF123")
        #expect(user.signedInWithProvider == true)
        #expect(user.receiveMarketingEmail == true)
        #expect(user.receiveViberMessages == false)
        #expect(user.loyaltyProvider == .kreds)

        let request = MockURLProtocol.capturedRequests.first
        #expect(request?.httpMethod == "GET")
        #expect(request?.url?.absoluteString.hasSuffix("/api/v2/customer/") == true)
    }

    @Test("User: the preferences response spells the referral code differently and still decodes")
    func userPreferencesReferralCodeAlias() async throws {
        MockURLProtocol.reset()
        let json = #"{"email":"a@b.com","unique_referral_code":"REF123","preferred_language":"zh-hans"}"#
        MockURLProtocol.handler = MockSession.jsonResponse(json: json)

        let (client, _, _, _) = makeRepoEnv()
        let repo = UserRepositoryImpl(client: client)
        let user = try await repo.updatePreferences(
            UpdateCustomerPreferencesRequest(preferredLanguage: "zh-hans", preferredCurrency: nil)
        )
        #expect(user.referralCode == "REF123")
    }

    @Test("User: updatePreferences hits preferences endpoint")
    func userUpdatePreferences() async throws {
        MockURLProtocol.reset()
        let json = #"{"email":"a@b.com","preferred_language":"en","preferred_currency":"USD"}"#
        MockURLProtocol.handler = MockSession.jsonResponse(json: json)

        let (client, _, _, _) = makeRepoEnv()
        let repo = UserRepositoryImpl(client: client)
        let user = try await repo.updatePreferences(
            UpdateCustomerPreferencesRequest(preferredLanguage: "en", preferredCurrency: "USD")
        )
        #expect(user.preferredLanguage == "en")

        let url = MockURLProtocol.capturedRequests.first?.url
        #expect(url?.path.contains("/customer/preferences") == true)
    }

    @Test("User: fetchUserLocation hits get_country endpoint")
    func userFetchLocation() async throws {
        MockURLProtocol.reset()
        let json = #"{"location":{"country":"United Arab Emirates","countryCode":"AE","city":"Dubai"}}"#
        MockURLProtocol.handler = MockSession.jsonResponse(json: json)

        let (client, _, _, _) = makeRepoEnv()
        let repo = UserRepositoryImpl(client: client)
        let response = try await repo.fetchUserLocation()
        #expect(response.location?.countryCode == "AE")

        let url = MockURLProtocol.capturedRequests.first?.url
        #expect(url?.path.contains("/get_country") == true)
    }

    // MARK: - Notification

    @Test("Notification: fetchNotificationSettings throws the server error instead of an empty list")
    func notificationFetchErrorThrows() async throws {
        MockURLProtocol.reset()
        MockURLProtocol.handler = MockSession.jsonResponse(statusCode: 500, json: #"{"error":"x","detail":"y"}"#)

        let (client, _, _, _) = makeRepoEnv()
        let repo = NotificationRepositoryImpl(client: client)
        do {
            _ = try await repo.fetchNotificationSettings()
            Issue.record("Expected throw")
        } catch let SdkError.apiError(statusCode, message, _) {
            #expect(statusCode == 500)
            #expect(message == "y")
        }
    }

    @Test("Notification: fetchNotificationSettings returns an empty list the server sent")
    func notificationFetchEmptyIsNotAFailure() async throws {
        MockURLProtocol.reset()
        MockURLProtocol.handler = MockSession.jsonResponse(json: "[]")

        let (client, _, _, _) = makeRepoEnv()
        let repo = NotificationRepositoryImpl(client: client)
        let settings = try await repo.fetchNotificationSettings()
        #expect(settings.isEmpty)
    }

    @Test("Notification: updateNotificationSettings hits notifications endpoint")
    func notificationUpdate() async throws {
        MockURLProtocol.reset()
        MockURLProtocol.handler = MockSession.jsonResponse(json: "[]")

        let (client, _, _, _) = makeRepoEnv()
        let repo = NotificationRepositoryImpl(client: client)
        try await repo.updateNotificationSettings(settings: [NotificationSettings(type: "marketing", enabled: true)])

        let url = MockURLProtocol.capturedRequests.first?.url
        #expect(url?.path.contains("/customer/notifications") == true)
    }

    // MARK: - VisaRewards

    @Test("VisaRewards: fetchVisaReward throws the server error so callers can read its code")
    func visaRewardThrowsOnError() async throws {
        MockURLProtocol.reset()
        MockURLProtocol.handler = MockSession.jsonResponse(statusCode: 500, json: #"{"error":"x","detail":"y"}"#)

        let (client, _, _, _) = makeRepoEnv()
        let repo = VisaRewardsRepositoryImpl(client: client)
        do {
            _ = try await repo.fetchVisaReward(isEU: false)
            Issue.record("Expected throw")
        } catch let SdkError.apiError(statusCode, message, _) {
            #expect(statusCode == 500)
            #expect(message == "y")
        }
    }

    @Test("VisaRewards: fetchVisaValidation throws the server error")
    func visaValidationThrowsOnError() async throws {
        MockURLProtocol.reset()
        MockURLProtocol.handler = MockSession.jsonResponse(statusCode: 500, json: #"{"error":"x","detail":"y"}"#)

        let (client, _, _, _) = makeRepoEnv()
        let repo = VisaRewardsRepositoryImpl(client: client)
        do {
            _ = try await repo.fetchVisaValidation(token: "abc")
            Issue.record("Expected throw")
        } catch let SdkError.apiError(statusCode, _, _) {
            #expect(statusCode == 500)
        }
    }

    @Test("VisaRewards: redeemVisaReward throws on error (does throw)")
    func visaRedeemThrowsOnError() async throws {
        MockURLProtocol.reset()
        MockURLProtocol.handler = MockSession.jsonResponse(statusCode: 400, json: #"{"error":"x","detail":"bad"}"#)

        let (client, _, _, _) = makeRepoEnv()
        let repo = VisaRewardsRepositoryImpl(client: client)
        await #expect(throws: SdkError.self) {
            _ = try await repo.redeemVisaReward(token: "tok", rewardCode: "GLOBAL_1GB", iccid: nil)
        }
    }

    @Test("VisaRewards: redeemVisaReward PATCHes reward_type and the iccid when given")
    func visaRedeemSendsTypedFields() async throws {
        MockURLProtocol.reset()
        MockURLProtocol.handler = MockSession.jsonResponse(json: "{}")

        let (client, _, _, _) = makeRepoEnv()
        let repo = VisaRewardsRepositoryImpl(client: client)
        _ = try await repo.redeemVisaReward(token: "tok", rewardCode: "GLOBAL_1GB", iccid: "8901")
        _ = try await repo.redeemVisaReward(token: "tok", rewardCode: "LOCAL_1GB", iccid: nil)

        let requests = MockURLProtocol.capturedRequests
        let bodies = MockURLProtocol.capturedBodies.map { $0.flatMap { try? JSONSerialization.jsonObject(with: $0) as? [String: String] } }
        #expect(requests.count == 2)
        #expect(requests.allSatisfy { $0.httpMethod == "PATCH" && $0.url?.path.hasSuffix("/customer/promotions/validate/tok") == true })
        #expect(bodies.first ?? nil == ["reward_type": "GLOBAL_1GB", "iccid": "8901"])
        #expect(bodies.last ?? nil == ["reward_type": "LOCAL_1GB"])
    }

    // MARK: - Vouchers

    @Test("Vouchers: redeemVoucher hits voucher endpoint and decodes response")
    func voucherRedeem() async throws {
        MockURLProtocol.reset()
        let json = #"{"redeemed":true,"redirect_url":"https://example.com/x"}"#
        MockURLProtocol.handler = MockSession.jsonResponse(json: json)

        let (client, _, _, _) = makeRepoEnv()
        let repo = VouchersRepositoryImpl(client: client)
        let response = try await repo.redeemVoucher(code: "VOUCHER123")
        #expect(response.redeemed == true)
        #expect(response.redirectUrl == "https://example.com/x")

        let url = MockURLProtocol.capturedRequests.first?.url
        #expect(url?.path.contains("/customer/promotions/voucher") == true)
    }

    @Test("Vouchers: previewGiftCard posts the PIN to the preview endpoint and decodes the package")
    func giftCardPreview() async throws {
        MockURLProtocol.reset()
        let json = #"{"package":{"package_type_id":990268,"name":"Australia 3 GB 10 Days","country":"AU","data":"3 GB","validity_days":10}}"#
        MockURLProtocol.handler = MockSession.jsonResponse(json: json)

        let (client, _, _, _) = makeRepoEnv()
        let repo = VouchersRepositoryImpl(client: client)
        let response = try await repo.previewGiftCard(pin: "99954819342337407")
        #expect(response.package?.packageTypeId == 990268)
        #expect(response.package?.name == "Australia 3 GB 10 Days")
        #expect(response.package?.country == "AU")
        #expect(response.package?.data == "3 GB")
        #expect(response.package?.validityDays == 10)

        let request = try #require(MockURLProtocol.capturedRequests.first)
        #expect(request.httpMethod == "POST")
        #expect(request.url?.path.contains("/customer/promotions/gift-card/preview") == true)
        let firstBody: Data? = MockURLProtocol.capturedBodies.first ?? nil
        let body = try #require(firstBody)
        let sent = try #require(try JSONSerialization.jsonObject(with: body) as? [String: Any])
        #expect(sent["pin"] as? String == "99954819342337407")
    }

    @Test("Vouchers: redeemGiftCard sends only the PIN and source for a signed-in customer and decodes the 200")
    func giftCardRedeemVerifiedCustomer() async throws {
        MockURLProtocol.reset()
        let json = #"{"redeemed":true,"order_uuid":"7d1e","package":{"package_type_id":990268,"name":"Australia 3 GB 10 Days"},"redirect_url":"order/1001?id=7d1e"}"#
        MockURLProtocol.handler = MockSession.jsonResponse(json: json)

        let (client, _, _, _) = makeRepoEnv()
        let repo = VouchersRepositoryImpl(client: client)
        let response = try await repo.redeemGiftCard(request: GiftCardRedeemRequest(pin: "99954819342337407"))
        #expect(response.isRedeemed)
        #expect(!response.awaitsEmailVerification)
        #expect(response.orderUUID == "7d1e")
        #expect(response.package?.packageTypeId == 990268)

        let request = try #require(MockURLProtocol.capturedRequests.first)
        #expect(request.url?.path.contains("/customer/promotions/gift-card/redeem") == true)
        let firstBody: Data? = MockURLProtocol.capturedBodies.first ?? nil
        let body = try #require(firstBody)
        let sent = try #require(try JSONSerialization.jsonObject(with: body) as? [String: Any])
        #expect(sent["pin"] as? String == "99954819342337407")
        #expect(sent["acquisition_source"] as? String == "gift-card")
        #expect(sent["email"] == nil)
        #expect(sent["first_name"] == nil)
    }

    @Test("Vouchers: redeemGiftCard decodes the 201 for a new customer as awaiting email verification")
    func giftCardRedeemNewCustomer() async throws {
        MockURLProtocol.reset()
        let json = #"{"success":true,"message":"Check your email","customer_id":42,"email":"new@example.com","order_uuid":"9a2c"}"#
        MockURLProtocol.handler = MockSession.jsonResponse(statusCode: 201, json: json)

        let (client, _, _, _) = makeRepoEnv()
        let repo = VouchersRepositoryImpl(client: client)
        let request = GiftCardRedeemRequest(pin: "91782013336802787", firstName: "Ada", lastName: "Lovelace", email: "new@example.com", marketingOptIn: true)
        let response = try await repo.redeemGiftCard(request: request)
        #expect(!response.isRedeemed)
        #expect(response.awaitsEmailVerification)
        #expect(response.email == "new@example.com")
        #expect(response.orderUUID == "9a2c")

        let firstBody: Data? = MockURLProtocol.capturedBodies.first ?? nil
        let body = try #require(firstBody)
        let sent = try #require(try JSONSerialization.jsonObject(with: body) as? [String: Any])
        #expect(sent["first_name"] as? String == "Ada")
        #expect(sent["marketing_opt_in"] as? Bool == true)
    }

    @Test("Vouchers: a signed-in customer redeems a gift card with the Bearer token")
    func giftCardRedeemSendsBearerWhenSignedIn() async throws {
        MockURLProtocol.reset()
        MockURLProtocol.handler = MockSession.jsonResponse(json: #"{"redeemed":true,"order_uuid":"7d1e"}"#)

        let (client, _, _, _) = makeRepoEnv()
        let repo = VouchersRepositoryImpl(client: client)
        _ = try await repo.redeemGiftCard(request: GiftCardRedeemRequest(pin: "99954819342337407"))

        let request = try #require(MockURLProtocol.capturedRequests.first)
        #expect(request.value(forHTTPHeaderField: "Authorization") == "Bearer a")
    }

    @Test("Vouchers: a guest redeems a gift card with the client's Basic credentials and gets the 201")
    func giftCardRedeemGuestUsesBasic() async throws {
        MockURLProtocol.reset()
        let json = #"{"success":true,"message":"Check your email","customer_id":42,"email":"new@example.com","order_uuid":"9a2c"}"#
        MockURLProtocol.handler = MockSession.jsonResponse(statusCode: 201, json: json)

        let (client, _, session, config) = makeRepoEnv(initial: .unauthenticated)
        let repo = VouchersRepositoryImpl(client: client)
        let request = GiftCardRedeemRequest(pin: "91782013336802787", firstName: "Ada", lastName: "Lovelace", email: "new@example.com", marketingOptIn: false)
        let response = try await repo.redeemGiftCard(request: request)
        #expect(response.awaitsEmailVerification)
        #expect(response.orderUUID == "9a2c")

        let captured = try #require(MockURLProtocol.capturedRequests.first)
        let expected = Data("\(config.clientId):\(config.clientSecret)".utf8).base64EncodedString()
        #expect(captured.value(forHTTPHeaderField: "Authorization") == "Basic \(expected)")
        #expect(session.authenticationFailedCalls == 0)
    }

    @Test("Vouchers: a guest preview also sends Basic credentials")
    func giftCardPreviewGuestUsesBasic() async throws {
        MockURLProtocol.reset()
        MockURLProtocol.handler = MockSession.jsonResponse(json: #"{"package":{"package_type_id":990268,"name":"Australia 3 GB 10 Days"}}"#)

        let (client, _, _, _) = makeRepoEnv(initial: .unauthenticated)
        let repo = VouchersRepositoryImpl(client: client)
        _ = try await repo.previewGiftCard(pin: "99954819342337407")

        let captured = try #require(MockURLProtocol.capturedRequests.first)
        #expect(captured.value(forHTTPHeaderField: "Authorization")?.hasPrefix("Basic ") == true)
    }

    @Test("Vouchers: a 400 verdict on the gift card surfaces its code")
    func giftCardRedeemVerdict() async throws {
        MockURLProtocol.reset()
        let json = #"{"detail":"This gift card has already been redeemed.","code":"gift_card_already_redeemed"}"#
        MockURLProtocol.handler = MockSession.jsonResponse(statusCode: 400, json: json)

        let (client, _, _, _) = makeRepoEnv()
        let repo = VouchersRepositoryImpl(client: client)
        do {
            _ = try await repo.redeemGiftCard(request: GiftCardRedeemRequest(pin: "99954819342337407"))
            Issue.record("expected a thrown error")
        } catch let error as SdkError {
            #expect(error.statusCode == 400)
            #expect(error.hasApiCode(.giftCardAlreadyRedeemed))
            #expect(error.errorDescription == "This gift card has already been redeemed.")
        }
    }

    // MARK: - StoreReview

    @Test("StoreReview: fetchStoreReview hits /reviews and decodes")
    func storeReviewFetch() async throws {
        MockURLProtocol.reset()
        let json = #"{"average_rating":"4.5","review_count":1000}"#
        MockURLProtocol.handler = MockSession.jsonResponse(json: json)

        let (client, cache, _, _) = makeRepoEnv()
        let repo = StoreReviewRepositoryImpl(client: client, cache: cache)
        let response = try await repo.fetchStoreReview(forceRefresh: false, cacheTTL: 60)
        #expect(response.averageRating == "4.5")
        #expect(response.reviewCount == 1000)

        let url = MockURLProtocol.capturedRequests.first?.url
        #expect(url?.path.contains("/reviews") == true)
    }

    @Test("StoreReview: caches result on success")
    func storeReviewCaches() async throws {
        MockURLProtocol.reset()
        let json = #"{"average_rating":"4.5","review_count":1000}"#
        MockURLProtocol.handler = MockSession.jsonResponse(json: json)

        let (client, cache, _, _) = makeRepoEnv()
        let repo = StoreReviewRepositoryImpl(client: client, cache: cache)
        _ = try await repo.fetchStoreReview(forceRefresh: false, cacheTTL: 60)

        // Second fetch should hit cache, not network
        MockURLProtocol.handler = MockSession.jsonResponse(statusCode: 500, json: #"{"error":"x","detail":"y"}"#)
        let cached = try await repo.fetchStoreReview(forceRefresh: false, cacheTTL: 60)
        #expect(cached.averageRating == "4.5")
    }
}
