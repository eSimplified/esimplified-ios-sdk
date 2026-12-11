//
//  OrdersRepositoryType.swift
//  EsimplifiedSDK
//  Created by Kieran on 2026/06/04.
//

import Foundation

public protocol OrdersRepositoryType {
    func fetchOrders(forceRefresh: Bool, withLoyaltyPoints: Bool, cacheTTL: TimeInterval) async throws -> [Order]
    func fetchOrdersResult(forceRefresh: Bool, withLoyaltyPoints: Bool, cacheTTL: TimeInterval) async -> RepositoryResult<[Order]>
    func fetchOrdersPage(limit: Int, offset: Int, withLoyaltyPoints: Bool, forceRefresh: Bool, cacheTTL: TimeInterval) async throws -> OrdersPage
    func fetchOrdersPageResult(limit: Int, offset: Int, withLoyaltyPoints: Bool, forceRefresh: Bool, cacheTTL: TimeInterval) async -> RepositoryResult<OrdersPage>
    func fetchOrder(orderUUID: String, forceRefresh: Bool, cacheTTL: TimeInterval) async throws -> OrderDetail
    func fetchOrderResult(orderUUID: String, forceRefresh: Bool, cacheTTL: TimeInterval) async -> RepositoryResult<OrderDetail?>
    func fetchInvoice(orderUUID: String) async throws -> Data
    func awaitSettlement(orderUUID: String, interval: Duration, timeout: Duration, sleep: @Sendable (Duration) async throws -> Void) async -> OrderSettlement
    func trackedOrder(orderUUID: String) async throws
    func invalidateCache() async
}

public extension OrdersRepositoryType {

    func fetchOrders(forceRefresh: Bool = false, withLoyaltyPoints: Bool) async throws -> [Order] {
        try await fetchOrders(forceRefresh: forceRefresh, withLoyaltyPoints: withLoyaltyPoints, cacheTTL: 600)
    }

    func fetchOrdersResult(forceRefresh: Bool = false, withLoyaltyPoints: Bool) async -> RepositoryResult<[Order]> {
        await fetchOrdersResult(forceRefresh: forceRefresh, withLoyaltyPoints: withLoyaltyPoints, cacheTTL: 600)
    }

    func fetchOrdersPage(
        limit: Int = 100,
        offset: Int = 0,
        withLoyaltyPoints: Bool,
        forceRefresh: Bool = false
    ) async throws -> OrdersPage {
        try await fetchOrdersPage(
            limit: limit,
            offset: offset,
            withLoyaltyPoints: withLoyaltyPoints,
            forceRefresh: forceRefresh,
            cacheTTL: 600
        )
    }

    func fetchOrdersPageResult(
        limit: Int = 100,
        offset: Int = 0,
        withLoyaltyPoints: Bool,
        forceRefresh: Bool = false
    ) async -> RepositoryResult<OrdersPage> {
        await fetchOrdersPageResult(
            limit: limit,
            offset: offset,
            withLoyaltyPoints: withLoyaltyPoints,
            forceRefresh: forceRefresh,
            cacheTTL: 600
        )
    }

    func fetchOrder(orderUUID: String, forceRefresh: Bool = false) async throws -> OrderDetail {
        try await fetchOrder(orderUUID: orderUUID, forceRefresh: forceRefresh, cacheTTL: 300)
    }

    func fetchOrderResult(orderUUID: String, forceRefresh: Bool = false) async -> RepositoryResult<OrderDetail?> {
        await fetchOrderResult(orderUUID: orderUUID, forceRefresh: forceRefresh, cacheTTL: 300)
    }

    func awaitSettlement(
        orderUUID: String,
        interval: Duration,
        timeout: Duration,
        sleep: @Sendable (Duration) async throws -> Void
    ) async -> OrderSettlement {
        let clock = ContinuousClock()
        let deadline = clock.now.advanced(by: timeout)
        var last: OrderDetail?
        while true {
            let result = await fetchOrderResult(orderUUID: orderUUID, forceRefresh: true, cacheTTL: 0)
            if !result.didFail, let order = result.value {
                if order.isSettlementFailure { return .failed(order) }
                if order.isFulfilled { return .fulfilled(order) }
                last = order
            }
            if clock.now >= deadline { return .pending(last) }
            do { try await sleep(interval) } catch { return .pending(last) }
        }
    }

    func awaitSettlement(orderUUID: String) async -> OrderSettlement {
        await awaitSettlement(
            orderUUID: orderUUID,
            interval: .seconds(3),
            timeout: .seconds(120),
            sleep: { try await Task.sleep(for: $0) }
        )
    }
}

public struct OrdersPage: Codable {

    public let orders: [Order]
    public let totalCount: Int
    public let hasMore: Bool

    public init(orders: [Order], totalCount: Int, hasMore: Bool) {
        self.orders = orders
        self.totalCount = totalCount
        self.hasMore = hasMore
    }
}
