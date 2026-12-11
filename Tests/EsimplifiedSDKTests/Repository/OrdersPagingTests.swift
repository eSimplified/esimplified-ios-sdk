//
//  OrdersPagingTests.swift
//  EsimplifiedSDK
//  Created by Kieran on 2026/09/01.
//

import Testing
import Foundation
@testable import EsimplifiedSDK

extension NetworkSuite {

    private func makeOrdersEnv() -> (HTTPClient, SdkCache) {
        let config = SdkConfig(
            environment: .staging,
            clientName: "acme",
            clientId: "id",
            clientSecret: "secret"
        )
        let session = RecordingSessionProvider(
            initial: .authenticated(
                accessToken: "a",
                refreshToken: "r",
                expiresAt: Date().addingTimeInterval(3600)
            )
        )
        let client = HTTPClient(config: config, sessionProvider: session, session: MockSession.make())
        return (client, SdkCache())
    }

    private func ordersQuery() -> [String: String] {
        guard let url = MockURLProtocol.capturedRequests.first?.url,
              let items = URLComponents(url: url, resolvingAgainstBaseURL: false)?.queryItems else {
            return [:]
        }
        return Dictionary(items.compactMap { item in
            item.value.map { (item.name, $0) }
        }, uniquingKeysWith: { first, _ in first })
    }

    private static let emptyPage = #"{"count": 0, "next": null, "previous": null, "results": []}"#

    @Test("Orders: the unpaged read sends a limit, so it no longer stops at 25")
    func unpagedReadSendsALimit() async throws {
        MockURLProtocol.reset()
        MockURLProtocol.handler = MockSession.jsonResponse(json: Self.emptyPage)
        let (client, cache) = makeOrdersEnv()
        let repo = OrdersRepositoryImpl(client: client, cache: cache)

        _ = try await repo.fetchOrders(withLoyaltyPoints: false)

        let query = ordersQuery()
        #expect(query["limit"] != nil)
        #expect(query["limit"] != "25")
    }

    @Test("Orders: a page asks for exactly the limit and offset it was given")
    func pageSendsLimitAndOffset() async {
        MockURLProtocol.reset()
        MockURLProtocol.handler = MockSession.jsonResponse(json: Self.emptyPage)
        let (client, cache) = makeOrdersEnv()
        let repo = OrdersRepositoryImpl(client: client, cache: cache)

        _ = await repo.fetchOrdersPageResult(
            limit: 100,
            offset: 200,
            withLoyaltyPoints: false,
            forceRefresh: false,
            cacheTTL: 600
        )

        let query = ordersQuery()
        #expect(query["limit"] == "100")
        #expect(query["offset"] == "200")
    }

    @Test("Orders: a next URL means hasMore, and totalCount is the whole account")
    func nextUrlMeansHasMore() async {
        MockURLProtocol.reset()
        MockURLProtocol.handler = MockSession.jsonResponse(json: """
        {
          "count": 325,
          "next": "https://api/customer/orders/?limit=25&offset=25",
          "previous": null,
          "results": []
        }
        """)
        let (client, cache) = makeOrdersEnv()
        let repo = OrdersRepositoryImpl(client: client, cache: cache)

        let page = await repo.fetchOrdersPageResult(
            limit: 25,
            offset: 0,
            withLoyaltyPoints: false,
            forceRefresh: false,
            cacheTTL: 600
        ).value

        #expect(page.hasMore)
        #expect(page.totalCount == 325)
    }

    @Test("Orders: a null next means the last page")
    func nullNextMeansLastPage() async {
        MockURLProtocol.reset()
        MockURLProtocol.handler = MockSession.jsonResponse(json: Self.emptyPage)
        let (client, cache) = makeOrdersEnv()
        let repo = OrdersRepositoryImpl(client: client, cache: cache)

        let page = await repo.fetchOrdersPageResult(
            limit: 25,
            offset: 300,
            withLoyaltyPoints: false,
            forceRefresh: false,
            cacheTTL: 600
        ).value

        #expect(!page.hasMore)
    }

    @Test("Orders: each page caches under its own key")
    func pagesCacheSeparately() async {
        MockURLProtocol.reset()
        MockURLProtocol.handler = MockSession.jsonResponse(json: Self.emptyPage)
        let (client, cache) = makeOrdersEnv()
        let repo = OrdersRepositoryImpl(client: client, cache: cache)

        _ = await repo.fetchOrdersPageResult(limit: 25, offset: 0, withLoyaltyPoints: false, forceRefresh: false, cacheTTL: 600)
        let firstCallCount = MockURLProtocol.capturedRequests.count

        _ = await repo.fetchOrdersPageResult(limit: 25, offset: 25, withLoyaltyPoints: false, forceRefresh: false, cacheTTL: 600)

        #expect(MockURLProtocol.capturedRequests.count == firstCallCount + 1)
    }

    @Test("Orders: the plain page read returns the page")
    func plainPageReturnsThePage() async throws {
        MockURLProtocol.reset()
        MockURLProtocol.handler = MockSession.jsonResponse(json: """
        {"count": 325, "next": "https://api/customer/orders/?limit=25&offset=25", "previous": null, "results": []}
        """)
        let (client, cache) = makeOrdersEnv()
        let repo = OrdersRepositoryImpl(client: client, cache: cache)

        let page = try await repo.fetchOrdersPage(limit: 25, offset: 0, withLoyaltyPoints: false)

        #expect(page.hasMore)
        #expect(page.totalCount == 325)
        #expect(ordersQuery()["offset"] == "0")
    }

    @Test("Orders: the plain page read throws when the request fails and nothing is cached")
    func plainPageThrowsWithoutData() async {
        MockURLProtocol.reset()
        MockURLProtocol.handler = { _ in throw URLError(.notConnectedToInternet) }
        let (client, cache) = makeOrdersEnv()
        let repo = OrdersRepositoryImpl(client: client, cache: cache)

        await #expect(throws: SdkError.self) {
            _ = try await repo.fetchOrdersPage(limit: 25, offset: 0, withLoyaltyPoints: false)
        }
    }

    @Test("Orders: the plain page read returns the cached page when the refresh fails")
    func plainPageReturnsCacheWhenRefreshFails() async throws {
        MockURLProtocol.reset()
        MockURLProtocol.handler = { _ in throw URLError(.notConnectedToInternet) }
        let (client, cache) = makeOrdersEnv()
        await cache.set("orders_page_false_25_0", value: OrdersPage(orders: [], totalCount: 7, hasMore: true), ttl: 0)
        let repo = OrdersRepositoryImpl(client: client, cache: cache)

        let page = try await repo.fetchOrdersPage(limit: 25, offset: 0, withLoyaltyPoints: false)

        #expect(page.totalCount == 7)
        #expect(MockURLProtocol.capturedRequests.count == 1)
    }

    @Test("Orders: forceRefresh on the page convenience skips a valid cache")
    func pageForceRefreshSkipsCache() async throws {
        MockURLProtocol.reset()
        MockURLProtocol.handler = MockSession.jsonResponse(json: Self.emptyPage)
        let (client, cache) = makeOrdersEnv()
        await cache.set("orders_page_false_100_0", value: OrdersPage(orders: [], totalCount: 7, hasMore: true), ttl: 600)
        let repo = OrdersRepositoryImpl(client: client, cache: cache)

        let cached = await repo.fetchOrdersPageResult(withLoyaltyPoints: false)
        let refreshed = await repo.fetchOrdersPageResult(withLoyaltyPoints: false, forceRefresh: true)

        #expect(cached.value.totalCount == 7)
        #expect(refreshed.value.totalCount == 0)
        #expect(MockURLProtocol.capturedRequests.count == 1)
    }
}
