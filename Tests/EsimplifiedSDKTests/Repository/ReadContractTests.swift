//
//  ReadContractTests.swift
//  EsimplifiedSDK
//

import Testing
import Foundation
@testable import EsimplifiedSDK

struct ContractRepos {
    let countries: CountriesRepositoryImpl
    let esims: EsimsRepositoryImpl
    let packages: PackagesRepositoryImpl
    let orders: OrdersRepositoryImpl
    let loyalty: LoyaltyRepositoryImpl
    let content: FaqAndSupportRepositoryImpl
    let localization: LocalizationRepositoryImpl
    let marketing: MarketingRepositoryImpl
    let theme: ThemeRepositoryImpl
    let storeReview: StoreReviewRepositoryImpl
    let notifications: NotificationRepositoryImpl
    let cache: SdkCache

    static func make() -> ContractRepos {
        let config = SdkConfig(environment: .staging, clientName: "acme", clientId: "id", clientSecret: "secret")
        let session = RecordingSessionProvider(
            initial: .authenticated(accessToken: "a", refreshToken: "r", expiresAt: Date().addingTimeInterval(3600))
        )
        let client = HTTPClient(config: config, sessionProvider: session, session: MockSession.make())
        let cache = SdkCache()
        return ContractRepos(
            countries: CountriesRepositoryImpl(client: client, cache: cache),
            esims: EsimsRepositoryImpl(client: client, cache: cache),
            packages: PackagesRepositoryImpl(client: client, cache: cache),
            orders: OrdersRepositoryImpl(client: client, cache: cache),
            loyalty: LoyaltyRepositoryImpl(client: client, cache: cache),
            content: FaqAndSupportRepositoryImpl(client: client, cache: cache),
            localization: LocalizationRepositoryImpl(client: client, cache: cache),
            marketing: MarketingRepositoryImpl(client: client, cache: cache),
            theme: ThemeRepositoryImpl(client: client, cache: cache),
            storeReview: StoreReviewRepositoryImpl(client: client, cache: cache),
            notifications: NotificationRepositoryImpl(client: client),
            cache: cache
        )
    }
}

struct PlainRead: CustomTestStringConvertible, Sendable {
    let name: String
    let cacheKey: String
    let cached: @Sendable () -> Any
    let read: @Sendable (ContractRepos) async throws -> String?

    var testDescription: String { name }

    static let marker = "cached"

    static let all: [PlainRead] = [
        PlainRead(name: "fetchAllCountries", cacheKey: "countries_all", cached: { [Country(countryName: marker)] }) {
            try await $0.countries.fetchAllCountries().first?.countryName
        },
        PlainRead(name: "fetchPopularCountries", cacheKey: "countries_popular", cached: { [Country(countryName: marker)] }) {
            try await $0.countries.fetchPopularCountries().first?.countryName
        },
        PlainRead(name: "fetchEsims", cacheKey: "esims_false_legacyany_primaryany_qrfalse", cached: { [Esim(iccid: marker)] }) {
            try await $0.esims.fetchEsims(archivedEsims: false).first?.iccid
        },
        PlainRead(name: "fetchEsimDetails", cacheKey: "esim_details_8901_qrfalse", cached: { Esim(iccid: marker) }) {
            try await $0.esims.fetchEsimDetails(iccid: "8901").iccid
        },
        PlainRead(
            name: "fetchPackagesForCountry",
            cacheKey: "packages_AD_andorra",
            cached: { PackageResponse(packages: [Package(name: marker, packageTypeID: 1)]) }
        ) {
            try await $0.packages.fetchPackagesForCountry(countryCode: "AD", countryNameSlug: "andorra").packages.first?.name
        },
        PlainRead(name: "fetchPackagesForTopUpEsim", cacheKey: "packages_topup_8901", cached: { [Package(name: marker, packageTypeID: 1)] }) {
            try await $0.packages.fetchPackagesForTopUpEsim(iccid: "8901").first?.name
        },
        PlainRead(
            name: "fetchCheckStockForPackage",
            cacheKey: "check_stock_5",
            cached: { CheckStockResponse(stock: true, package: Package(name: marker, packageTypeID: 5)) }
        ) {
            try await $0.packages.fetchCheckStockForPackage(packageTypeId: 5).package?.name
        },
        PlainRead(name: "fetchOrders", cacheKey: "orders_false", cached: { [Order(orderUUID: marker, country: nil)] }) {
            try await $0.orders.fetchOrders(withLoyaltyPoints: false).first?.orderUUID
        },
        PlainRead(
            name: "fetchOrdersPage",
            cacheKey: "orders_page_false_100_0",
            cached: { OrdersPage(orders: [Order(orderUUID: marker, country: nil)], totalCount: 1, hasMore: false) }
        ) {
            try await $0.orders.fetchOrdersPage(withLoyaltyPoints: false).orders.first?.orderUUID
        },
        PlainRead(name: "fetchOrder", cacheKey: "order_o-1", cached: { cachedOrder }) {
            try await $0.orders.fetchOrder(orderUUID: "o-1").orderNumber == 1001 ? marker : nil
        },
        PlainRead(
            name: "fetchKredsBalance",
            cacheKey: "kreds_balance",
            cached: { KredsLoyaltyBalanceResponse(totalLoyaltyPoints: 77) }
        ) {
            try await $0.loyalty.fetchKredsBalance(forceRefresh: false).totalLoyaltyPoints == 77 ? marker : nil
        },
        PlainRead(name: "fetchTerms", cacheKey: "terms_en", cached: { ContentDocument(language: "en", title: marker) }) {
            try await $0.content.fetchTerms(language: "en").title
        },
        PlainRead(name: "fetchPrivacy", cacheKey: "privacy_en", cached: { ContentDocument(language: "en", title: marker) }) {
            try await $0.content.fetchPrivacy(language: "en").title
        },
        PlainRead(name: "fetchFaqs", cacheKey: "faqs_en", cached: { ContentDocument(language: "en", title: marker) }) {
            try await $0.content.fetchFaqs(language: "en").title
        },
        PlainRead(name: "fetchDestinationFaqs", cacheKey: "faqs_destination_spain", cached: { [Faq(question: marker)] }) {
            try await $0.content.fetchDestinationFaqs(countryNameSlug: "spain").first?.question
        },
        PlainRead(name: "fetchLocalization", cacheKey: "localization_all", cached: { Localization(defaultCurrency: marker) }) {
            try await $0.localization.fetchLocalization().defaultCurrency
        },
        PlainRead(name: "fetchPromos", cacheKey: "marketing_en", cached: { [Promo(slug: marker, title: "Promo")] }) {
            try await $0.marketing.fetchPromos(language: "en").first?.slug
        },
        PlainRead(name: "fetchPageTheme", cacheKey: "theme_page_home", cached: { ThemePage(color: marker) }) {
            try await $0.theme.fetchPageTheme(page: "home")?.color
        },
        PlainRead(
            name: "fetchDestinationTheme",
            cacheKey: "theme_destination_es",
            cached: { ThemeDestination(gallery: [marker], countryCode: "es") }
        ) {
            try await $0.theme.fetchDestinationTheme(countryCode: "ES")?.gallery?.first
        },
        PlainRead(name: "fetchStoreReview", cacheKey: "store_review", cached: { StoreReviewResponse(storeName: marker) }) {
            try await $0.storeReview.fetchStoreReview().storeName
        }
    ]

    static var cachedOrder: OrderDetail {
        try! JSONDecoder().decode(OrderDetail.self, from: Data(OrderDetailJSON.make().utf8))
    }
}

extension NetworkSuite {

    @Test("Every plain cached read throws noInternetConnection when offline with nothing cached", arguments: PlainRead.all)
    func plainReadThrowsOfflineWithoutData(_ read: PlainRead) async {
        MockURLProtocol.reset()
        MockURLProtocol.handler = { _ in throw URLError(.notConnectedToInternet) }
        let repos = ContractRepos.make()

        do {
            let value = try await read.read(repos)
            Issue.record("\(read.name) returned \(String(describing: value)) instead of throwing")
        } catch {
            #expect((error as? SdkError)?.isOffline == true, "\(read.name) threw \(error)")
        }
        #expect(MockURLProtocol.capturedRequests.count == 1, "\(read.name)")
    }

    @Test("Every plain cached read throws the server's apiError with nothing cached", arguments: PlainRead.all)
    func plainReadThrowsApiErrorWithoutData(_ read: PlainRead) async {
        MockURLProtocol.reset()
        MockURLProtocol.handler = MockSession.jsonResponse(statusCode: 503, json: #"{"detail":"Down for maintenance","code":"maintenance"}"#)
        let repos = ContractRepos.make()

        do {
            let value = try await read.read(repos)
            Issue.record("\(read.name) returned \(String(describing: value)) instead of throwing")
        } catch {
            guard case .apiError(let statusCode, let message, let apiCode)? = error as? SdkError else {
                Issue.record("\(read.name) threw \(error), expected apiError")
                return
            }
            #expect(statusCode == 503, "\(read.name)")
            #expect(message == "Down for maintenance", "\(read.name)")
            #expect(apiCode == "maintenance", "\(read.name)")
        }
    }

    @Test("Every plain cached read returns the expired cache when the refresh fails", arguments: PlainRead.all)
    func plainReadReturnsCacheWhenRefreshFails(_ read: PlainRead) async throws {
        MockURLProtocol.reset()
        MockURLProtocol.handler = { _ in throw URLError(.notConnectedToInternet) }
        let repos = ContractRepos.make()
        await repos.cache.set(read.cacheKey, value: read.cached(), ttl: 0)

        let value = try await read.read(repos)

        #expect(value == PlainRead.marker, "\(read.name)")
        #expect(MockURLProtocol.capturedRequests.count == 1, "\(read.name) must try the network before serving the expired copy")
    }

    @Test("Every plain cached read returns a fresh cache entry without a request", arguments: PlainRead.all)
    func plainReadReturnsFreshCache(_ read: PlainRead) async throws {
        MockURLProtocol.reset()
        MockURLProtocol.handler = { _ in throw URLError(.notConnectedToInternet) }
        let repos = ContractRepos.make()
        await repos.cache.set(read.cacheKey, value: read.cached(), ttl: 600)

        let value = try await read.read(repos)

        #expect(value == PlainRead.marker, "\(read.name)")
        #expect(MockURLProtocol.capturedRequests.isEmpty, "\(read.name)")
    }

    @Test("fetchKredsBalance and its Result twin refresh by default, even with a fresh cache")
    func kredsBalanceRefreshesByDefault() async throws {
        MockURLProtocol.reset()
        MockURLProtocol.handler = MockSession.jsonResponse(json: #"{"total_loyalty_points":12}"#)
        let repos = ContractRepos.make()
        await repos.cache.set("kreds_balance", value: KredsLoyaltyBalanceResponse(totalLoyaltyPoints: 77), ttl: 600)

        let plain = try await repos.loyalty.fetchKredsBalance()
        let result = await repos.loyalty.fetchKredsBalanceResult()

        #expect(plain.totalLoyaltyPoints == 12)
        #expect(result.value?.totalLoyaltyPoints == 12)
        #expect(MockURLProtocol.capturedRequests.count == 2)
    }

    @Test("A plain list read returns an empty list the server sent, without throwing")
    func plainListReadReturnsServerEmptyList() async throws {
        MockURLProtocol.reset()
        MockURLProtocol.handler = MockSession.jsonResponse(json: #"{"count":0,"next":null,"previous":null,"results":[]}"#)
        let repos = ContractRepos.make()

        #expect(try await repos.countries.fetchAllCountries().isEmpty)
        #expect(try await repos.esims.fetchEsims(archivedEsims: false).isEmpty)
        #expect(try await repos.orders.fetchOrders(withLoyaltyPoints: false).isEmpty)
    }

    @Test("A cached empty list is data: when the refresh fails it is returned, marked stale, instead of an error")
    func cachedEmptyListIsReturnedWhenTheRefreshFails() async throws {
        MockURLProtocol.reset()
        MockURLProtocol.handler = { _ in throw URLError(.notConnectedToInternet) }
        let repos = ContractRepos.make()
        await repos.cache.set("countries_all", value: [Country](), ttl: 0)

        #expect(try await repos.countries.fetchAllCountries().isEmpty)
        let result = await repos.countries.fetchAllCountriesResult()
        #expect(result.value.isEmpty)
        #expect(result.isStale)
        #expect(result.isOffline)
    }

    @Test("A failed list read with nothing cached still throws, and its Result is not stale")
    func failedListReadWithNothingCachedThrows() async {
        MockURLProtocol.reset()
        MockURLProtocol.handler = { _ in throw URLError(.notConnectedToInternet) }
        let repos = ContractRepos.make()

        await #expect(throws: SdkError.self) {
            _ = try await repos.countries.fetchAllCountries()
        }
        let result = await repos.countries.fetchAllCountriesResult()
        #expect(result.value.isEmpty)
        #expect(result.isStale == false)
        #expect(result.isOffline)
    }

    @Test("A theme the server does not have is nil, not a failure")
    func missingThemeIsNil() async throws {
        MockURLProtocol.reset()
        MockURLProtocol.handler = MockSession.jsonResponse(json: #"{"pages":{},"destinations":{}}"#)
        let repos = ContractRepos.make()

        #expect(try await repos.theme.fetchPageTheme(page: "home") == nil)
        let result = await repos.theme.fetchPageThemeResult(page: "home")
        #expect(result.value == nil)
        #expect(result.didFail == false)
    }

    @Test("searchCountries throws instead of returning an empty list")
    func searchCountriesThrows() async throws {
        MockURLProtocol.reset()
        MockURLProtocol.handler = { _ in throw URLError(.notConnectedToInternet) }
        let repos = ContractRepos.make()

        do {
            _ = try await repos.countries.searchCountries(searchTerm: "spa")
            Issue.record("Expected throw")
        } catch {
            #expect((error as? SdkError)?.isOffline == true)
        }

        MockURLProtocol.reset()
        MockURLProtocol.handler = MockSession.jsonResponse(json: #"{"count":0,"next":null,"previous":null,"results":[]}"#)
        #expect(try await repos.countries.searchCountries(searchTerm: "zzz").isEmpty)
    }

    @Test("fetchNotificationSettings throws noInternetConnection when offline")
    func notificationSettingsThrowsOffline() async {
        MockURLProtocol.reset()
        MockURLProtocol.handler = { _ in throw URLError(.notConnectedToInternet) }
        let repos = ContractRepos.make()

        do {
            _ = try await repos.notifications.fetchNotificationSettings()
            Issue.record("Expected throw")
        } catch {
            #expect((error as? SdkError)?.isOffline == true)
        }
    }

    @Test("A cancelled plain read throws CancellationError, even with a cached copy")
    func cancelledPlainReadThrowsCancellation() async throws {
        MockURLProtocol.reset()
        MockURLProtocol.handler = MockSession.jsonResponse(json: #"{"count":0,"next":null,"previous":null,"results":[]}"#)
        let repos = ContractRepos.make()
        await repos.cache.set("countries_all", value: [Country(countryName: PlainRead.marker)], ttl: 0)

        let task = Task { () -> Error? in
            withUnsafeCurrentTask { $0?.cancel() }
            do {
                _ = try await repos.countries.fetchAllCountries()
                return nil
            } catch {
                return error
            }
        }
        let error = await task.value

        #expect(error is CancellationError, "got \(String(describing: error))")
    }

    @Test("A cancelled write throws CancellationError, not SdkError.unknown")
    func cancelledWriteThrowsCancellation() async throws {
        MockURLProtocol.reset()
        MockURLProtocol.handler = MockSession.jsonResponse(json: #"{"detail":"ok"}"#)
        let repos = ContractRepos.make()

        let task = Task { () -> Error? in
            withUnsafeCurrentTask { $0?.cancel() }
            do {
                try await repos.orders.trackedOrder(orderUUID: "o-1")
                return nil
            } catch {
                return error
            }
        }
        let error = await task.value

        #expect(error is CancellationError, "got \(String(describing: error))")
    }
}

struct ResultTwin: CustomTestStringConvertible, Sendable {
    let name: String
    let cacheKey: String
    let cached: @Sendable () -> Any
    let successJson: String
    let read: @Sendable (ContractRepos) async -> (value: String?, isStale: Bool, failure: SdkError?)
    let plain: @Sendable (ContractRepos) async throws -> String?

    var testDescription: String { name }

    static let all: [ResultTwin] = [
        ResultTwin(
            name: "fetchCheckStockForPackageResult",
            cacheKey: "check_stock_5",
            cached: { CheckStockResponse(stock: true, package: Package(name: PlainRead.marker, packageTypeID: 5)) },
            successJson: #"{"stock":true,"package":{"name":"fresh","package_type_id":5}}"#,
            read: { repos in
                let result = await repos.packages.fetchCheckStockForPackageResult(packageTypeId: 5)
                return (result.value?.package?.name, result.isStale, result.failure)
            },
            plain: { try await $0.packages.fetchCheckStockForPackage(packageTypeId: 5).package?.name }
        ),
        ResultTwin(
            name: "fetchOrderResult",
            cacheKey: "order_o-1",
            cached: { PlainRead.cachedOrder },
            successJson: OrderDetailJSON.make(),
            read: { repos in
                let result = await repos.orders.fetchOrderResult(orderUUID: "o-1")
                return (result.value.map { _ in result.isStale ? PlainRead.marker : "fresh" }, result.isStale, result.failure)
            },
            plain: { _ = try await $0.orders.fetchOrder(orderUUID: "o-1"); return "fresh" }
        ),
        ResultTwin(
            name: "fetchKredsBalanceResult",
            cacheKey: "kreds_balance",
            cached: { KredsLoyaltyBalanceResponse(totalLoyaltyPoints: 77) },
            successJson: #"{"total_loyalty_points":12}"#,
            read: { repos in
                let result = await repos.loyalty.fetchKredsBalanceResult(forceRefresh: false)
                return (result.value.map { $0.totalLoyaltyPoints == 77 ? PlainRead.marker : "fresh" }, result.isStale, result.failure)
            },
            plain: { try await $0.loyalty.fetchKredsBalance(forceRefresh: false).totalLoyaltyPoints == 77 ? PlainRead.marker : "fresh" }
        ),
        ResultTwin(
            name: "fetchPageThemeResult",
            cacheKey: "theme_page_home",
            cached: { ThemePage(color: PlainRead.marker) },
            successJson: #"{"pages":{"home":{"color":"fresh"}},"destinations":{}}"#,
            read: { repos in
                let result = await repos.theme.fetchPageThemeResult(page: "home")
                return (result.value?.color, result.isStale, result.failure)
            },
            plain: { try await $0.theme.fetchPageTheme(page: "home")?.color }
        ),
        ResultTwin(
            name: "fetchDestinationThemeResult",
            cacheKey: "theme_destination_es",
            cached: { ThemeDestination(gallery: [PlainRead.marker], countryCode: "es") },
            successJson: #"{"pages":{},"destinations":{"spain":{"gallery":["fresh"],"countryCode":"ES"}}}"#,
            read: { repos in
                let result = await repos.theme.fetchDestinationThemeResult(countryCode: "ES")
                return (result.value?.gallery?.first, result.isStale, result.failure)
            },
            plain: { try await $0.theme.fetchDestinationTheme(countryCode: "ES")?.gallery?.first }
        ),
        ResultTwin(
            name: "fetchStoreReviewResult",
            cacheKey: "store_review",
            cached: { StoreReviewResponse(storeName: PlainRead.marker) },
            successJson: #"{"store_name":"fresh","average_rating":"4.5","review_count":10}"#,
            read: { repos in
                let result = await repos.storeReview.fetchStoreReviewResult()
                return (result.value?.storeName, result.isStale, result.failure)
            },
            plain: { try await $0.storeReview.fetchStoreReview().storeName }
        )
    ]
}

extension NetworkSuite {

    @Test("Every new Result twin returns fresh data with no failure", arguments: ResultTwin.all)
    func resultTwinSuccess(_ twin: ResultTwin) async {
        MockURLProtocol.reset()
        MockURLProtocol.handler = MockSession.jsonResponse(json: twin.successJson)
        let repos = ContractRepos.make()

        let result = await twin.read(repos)

        #expect(result.value == "fresh", "\(twin.name)")
        #expect(result.isStale == false, "\(twin.name)")
        #expect(result.failure == nil, "\(twin.name)")
    }

    @Test("Every new Result twin returns nil and the failure when nothing is cached", arguments: ResultTwin.all)
    func resultTwinFailureWithoutCache(_ twin: ResultTwin) async {
        MockURLProtocol.reset()
        MockURLProtocol.handler = MockSession.jsonResponse(statusCode: 500, json: #"{"detail":"upstream exploded"}"#)
        let repos = ContractRepos.make()

        let result = await twin.read(repos)

        #expect(result.value == nil, "\(twin.name)")
        #expect(result.isStale == false, "\(twin.name)")
        #expect(result.failure?.statusCode == 500, "\(twin.name)")
        #expect(result.failure?.errorDescription == "upstream exploded", "\(twin.name)")
    }

    @Test("Every new Result twin returns the expired cache flagged stale, with the failure", arguments: ResultTwin.all)
    func resultTwinFailureWithCache(_ twin: ResultTwin) async {
        MockURLProtocol.reset()
        MockURLProtocol.handler = { _ in throw URLError(.notConnectedToInternet) }
        let repos = ContractRepos.make()
        await repos.cache.set(twin.cacheKey, value: twin.cached(), ttl: 0)

        let result = await twin.read(repos)

        #expect(result.value == PlainRead.marker, "\(twin.name)")
        #expect(result.isStale, "\(twin.name)")
        #expect(result.failure?.isOffline == true, "\(twin.name)")
    }

    @Test("Every new Result twin shares its cache with the plain read", arguments: ResultTwin.all)
    func resultTwinSharesCacheWithPlainRead(_ twin: ResultTwin) async throws {
        MockURLProtocol.reset()
        MockURLProtocol.handler = MockSession.jsonResponse(json: twin.successJson)
        let repos = ContractRepos.make()

        let plain = try await twin.plain(repos)
        let result = await twin.read(repos)

        #expect(plain == "fresh", "\(twin.name)")
        #expect(result.value == "fresh", "\(twin.name)")
        #expect(MockURLProtocol.capturedRequests.count == 1, "\(twin.name)")
    }

    @Test("A cancelled Result read reports the cancellation as its failure instead of a network error")
    func cancelledResultReadReportsCancellation() async {
        MockURLProtocol.reset()
        MockURLProtocol.handler = MockSession.jsonResponse(json: #"{"count":0,"next":null,"previous":null,"results":[]}"#)
        let repos = ContractRepos.make()

        let task = Task { () -> SdkError? in
            withUnsafeCurrentTask { $0?.cancel() }
            return await repos.countries.fetchAllCountriesResult().failure
        }
        let failure = await task.value

        #expect(failure?.isCancellation == true, "got \(String(describing: failure))")
    }
}
