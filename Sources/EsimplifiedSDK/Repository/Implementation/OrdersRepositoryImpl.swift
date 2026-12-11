//
//  OrdersRepositoryImpl.swift
//  EsimplifiedSDK
//  Created by Kieran on 2026/06/04.
//

import Foundation

final class OrdersRepositoryImpl: OrdersRepositoryType {

    private let client: HTTPClient
    private let cache: SdkCache
    private let orderParameters = [
        "include_base64_qr_code": "true",
        "show_esim_details": "true"
    ]

    private let retryPause: @Sendable (Duration) async -> Void

    init(
        client: HTTPClient,
        cache: SdkCache,
        retryPause: @escaping @Sendable (Duration) async -> Void = { try? await Task.sleep(for: $0) }
    ) {
        self.client = client
        self.cache = cache
        self.retryPause = retryPause
    }

    func fetchOrdersResult(forceRefresh: Bool, withLoyaltyPoints: Bool, cacheTTL: TimeInterval) async -> RepositoryResult<[Order]> {
        var parameters: [String: String] = withLoyaltyPoints ? ["used_points": "true"] : [:]
        parameters["limit"] = "\(Self.unpagedLimit)"
        return await cachedListRead(cache, key: "orders_\(withLoyaltyPoints)", forceRefresh: forceRefresh, cacheTTL: cacheTTL) {
            let response: OrdersResponse = try await client.fetch(
                endpoint: .customerOrders,
                method: .GET,
                parameters: parameters
            )
            return response.orders
        }
    }

    func fetchOrders(forceRefresh: Bool, withLoyaltyPoints: Bool, cacheTTL: TimeInterval) async throws -> [Order] {
        try await fetchOrdersResult(forceRefresh: forceRefresh, withLoyaltyPoints: withLoyaltyPoints, cacheTTL: cacheTTL).valueOrThrow()
    }

    private static let unpagedLimit = 500

    func fetchOrdersPageResult(
        limit: Int,
        offset: Int,
        withLoyaltyPoints: Bool,
        forceRefresh: Bool,
        cacheTTL: TimeInterval
    ) async -> RepositoryResult<OrdersPage> {
        var parameters: [String: String] = withLoyaltyPoints ? ["used_points": "true"] : [:]
        parameters["limit"] = "\(limit)"
        parameters["offset"] = "\(offset)"
        let result = await cachedRead(
            cache,
            key: "orders_page_\(withLoyaltyPoints)_\(limit)_\(offset)",
            forceRefresh: forceRefresh,
            cacheTTL: cacheTTL
        ) {
            let response: OrdersResponse = try await client.fetch(
                endpoint: .customerOrders,
                method: .GET,
                parameters: parameters
            )
            return OrdersPage(
                orders: response.orders,
                totalCount: response.count,
                hasMore: response.next?.isEmpty == false
            )
        }
        return RepositoryResult(
            value: result.value ?? OrdersPage(orders: [], totalCount: 0, hasMore: false),
            isStale: result.isStale,
            failure: result.failure
        )
    }

    func fetchOrdersPage(
        limit: Int,
        offset: Int,
        withLoyaltyPoints: Bool,
        forceRefresh: Bool,
        cacheTTL: TimeInterval
    ) async throws -> OrdersPage {
        try await fetchOrdersPageResult(
            limit: limit,
            offset: offset,
            withLoyaltyPoints: withLoyaltyPoints,
            forceRefresh: forceRefresh,
            cacheTTL: cacheTTL
        ).valueOrThrow()
    }

    func fetchInvoice(orderUUID: String) async throws -> Data {
        try await client.fetchData(endpoint: .orderInvoice, method: .GET, id: orderUUID)
    }

    func fetchOrderResult(orderUUID: String, forceRefresh: Bool, cacheTTL: TimeInterval) async -> RepositoryResult<OrderDetail?> {
        await cachedRead(cache, key: "order_\(orderUUID)", forceRefresh: forceRefresh, cacheTTL: cacheTTL) {
            try await fetchOrderRetryingWhilePending(orderUUID: orderUUID)
        }
    }

    func fetchOrder(orderUUID: String, forceRefresh: Bool, cacheTTL: TimeInterval) async throws -> OrderDetail {
        try await fetchOrderResult(orderUUID: orderUUID, forceRefresh: forceRefresh, cacheTTL: cacheTTL).requiredValue()
    }

    private func fetchOrderRetryingWhilePending(orderUUID: String) async throws -> OrderDetail {
        let maxRetries = 5
        var lastError: Error?
        for attempt in 1...maxRetries {
            do {
                let order: OrderDetail = try await client.fetch(
                    endpoint: .customerOrders,
                    method: .GET,
                    parameters: orderParameters,
                    id: orderUUID
                )
                if order.orderStatus != "pending" || attempt == maxRetries {
                    return order
                }
                await retryPause(.seconds(1))
            } catch let error as SdkError where error.isDecodingFailure {
                lastError = error
                if attempt == maxRetries { break }
                await retryPause(.milliseconds(1500))
            } catch {
                throw error
            }
        }
        if let lastError { throw lastError }
        throw SdkError.unknown(NSError(domain: "OrdersRepository", code: -1))
    }

    func awaitSettlement(
        orderUUID: String,
        interval: Duration,
        timeout: Duration,
        sleep: @Sendable (Duration) async throws -> Void
    ) async -> OrderSettlement {
        let startedIn = await cache.generation()
        let clock = ContinuousClock()
        let deadline = clock.now.advanced(by: timeout)
        let floor = interval / .seconds(1)
        while true {
            let budget = max((deadline - clock.now) / .seconds(1), floor)
            if let probe: OrderStatusProbe = try? await client.fetch(
                endpoint: .customerOrders,
                method: .GET,
                parameters: orderParameters,
                id: orderUUID,
                timeout: budget
            ) {
                if probe.isSettlementFailure {
                    return .failed(await fetchOrderOnce(orderUUID: orderUUID, timeout: budget))
                }
                if probe.isFulfilled,
                   let order = await fetchOrderOnce(orderUUID: orderUUID, timeout: budget),
                   order.isFulfilled {
                    await cache.set("order_\(orderUUID)", value: order, ttl: 300, ifStill: startedIn)
                    return .fulfilled(order)
                }
            }
            if clock.now >= deadline { return .pending(nil) }
            do { try await sleep(interval) } catch { return .pending(nil) }
        }
    }

    private func fetchOrderOnce(orderUUID: String, timeout: TimeInterval? = nil) async -> OrderDetail? {
        try? await client.fetch(
            endpoint: .customerOrders,
            method: .GET,
            parameters: orderParameters,
            id: orderUUID,
            timeout: timeout
        )
    }

    func trackedOrder(orderUUID: String) async throws {
        let _: TrackedOrderResponse = try await client.fetch(
            endpoint: .customerOrders,
            method: .POST,
            id: orderUUID
        )
    }

    func invalidateCache() async {
        await cache.removeWithPrefix("orders_")
        await cache.removeWithPrefix("order_")
    }
}
