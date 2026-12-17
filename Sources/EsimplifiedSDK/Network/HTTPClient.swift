//
//  HTTPClient.swift
//  EsimplifiedSDK
//  Created by Kieran on 2026/06/04.
//

import Foundation

actor HTTPClient {

    private let config: SdkConfig
    private let sessionProvider: SessionProvider
    private let tokenRefresher: TokenRefresher?
    private let logger: NetworkLogger
    private let session: URLSession
    private let hookTimeout: TimeInterval
    private var refreshTask: Task<RefreshOutcome, Error>?

    nonisolated let scope: SessionScope

    private enum RefreshOutcome {
        case refreshed(SignInCustomerResponse)
        case superseded
    }

    private struct HookTimedOut: Error {}

    static let defaultHookTimeout: TimeInterval = 60

    init(
        config: SdkConfig,
        sessionProvider: SessionProvider,
        tokenRefresher: TokenRefresher? = nil,
        session: URLSession? = nil,
        scope: SessionScope? = nil,
        hookTimeout: TimeInterval = HTTPClient.defaultHookTimeout
    ) {
        self.config = config
        self.sessionProvider = sessionProvider
        self.tokenRefresher = tokenRefresher
        self.scope = scope ?? SessionScope()
        self.hookTimeout = hookTimeout
        self.logger = NetworkLogger(isEnabled: config.enableLogging)
        if let session {
            self.session = session
        } else {
            self.session = URLSession(configuration: Self.makeDefaultSessionConfiguration())
        }
    }

    static func makeDefaultSessionConfiguration() -> URLSessionConfiguration {
        let sessionConfig = URLSessionConfiguration.default
        sessionConfig.timeoutIntervalForRequest = 60.0
        sessionConfig.timeoutIntervalForResource = 60.0
        sessionConfig.waitsForConnectivity = false
        sessionConfig.httpMaximumConnectionsPerHost = 5
        sessionConfig.requestCachePolicy = .useProtocolCachePolicy
        return sessionConfig
    }

    func fetch<T: Decodable>(
        endpoint: Endpoints,
        method: HTTPMethod = .GET,
        parameters: [String: String]? = nil,
        body: Encodable? = nil,
        id: String? = nil,
        requiresAuth: Bool = true,
        isRetry: Bool = false,
        timeout: TimeInterval? = nil
    ) async throws -> T {
        try Self.refuseCallFromTokenHook()
        let url = try constructURL(endpoint: endpoint, id: id, parameters: parameters)
        var request = URLRequest(url: url)
        request.httpMethod = method.rawValue
        if let timeout {
            request.timeoutInterval = max(timeout, 1)
        }

        do {
            if let body {
                if endpoint == .auth {
                    request.setValue("application/x-www-form-urlencoded", forHTTPHeaderField: "Content-Type")
                    if let dict = body as? [String: String] {
                        let allowed = CharacterSet.alphanumerics.union(CharacterSet(charactersIn: "~-_."))
                        let encoded = dict.map {
                            "\($0.key)=\($0.value.addingPercentEncoding(withAllowedCharacters: allowed) ?? $0.value)"
                        }.joined(separator: "&")
                        request.httpBody = encoded.data(using: .utf8)
                    }
                } else {
                    request.setValue("application/json; charset=utf-8", forHTTPHeaderField: "Content-Type")
                    let encoder = JSONEncoder()
                    request.httpBody = try encoder.encode(AnyEncodable(body))
                }
            }

            try await addHeaders(to: &request, requiresAuth: requiresAuth, forceBasicAuth: endpoint == .auth || endpoint == .theme)
            let sentFor = scope.currentCustomer

            logger.logRequest(method: method.rawValue, url: url.absoluteString, headers: request.allHTTPHeaderFields, body: request.httpBody)
            let start = Date()

            let (data, response) = try await session.data(for: request)
            guard let httpResponse = response as? HTTPURLResponse else {
                throw SdkError.unknown(URLError(.badServerResponse))
            }

            logger.logResponse(
                method: method.rawValue,
                url: url.absoluteString,
                statusCode: httpResponse.statusCode,
                duration: Date().timeIntervalSince(start),
                body: data
            )

            if !isRetry, shouldRefreshAndRetry(statusCode: httpResponse.statusCode, requiresAuth: requiresAuth, request: request, data: data) {
                return try await handleTokenRefreshAndRetry(
                    endpoint: endpoint, method: method, parameters: parameters,
                    body: body, id: id, requiresAuth: requiresAuth,
                    staleAccessToken: bearerToken(of: request), sentFor: sentFor, timeout: timeout
                )
            }

            guard (200..<300).contains(httpResponse.statusCode) else {
                if endpoint == .auth,
                   let serverError = try? JSONDecoder().decode(ServerErrorResponse.self, from: data) {
                    throw SdkError.apiError(
                        statusCode: httpResponse.statusCode,
                        message: serverError.errorDescription ?? serverError.error ?? "Authentication failed",
                        apiCode: ApiErrorMessage.code(data) ?? serverError.error
                    )
                }
                throw SdkError.apiError(
                    statusCode: httpResponse.statusCode,
                    message: ApiErrorMessage.parse(data),
                    apiCode: ApiErrorMessage.code(data)
                )
            }

            if let ignored = IgnoredResponseBody() as? T {
                return ignored
            }

            do {
                let decoder = JSONDecoder()
                return try decoder.decode(T.self, from: data)
            } catch {
                throw SdkError.decodingError(error)
            }
        } catch let error as SdkError {
            throw error
        } catch {
            if Self.isCancellation(error) {
                throw CancellationError()
            }
            logger.logError(method: method.rawValue, url: url.absoluteString, error: error)
            if let urlError = error as? URLError, urlError.isOffline {
                throw SdkError.noInternetConnection
            }
            throw SdkError.unknown(error)
        }
    }

    func fetchData(
        endpoint: Endpoints,
        method: HTTPMethod = .GET,
        parameters: [String: String]? = nil,
        id: String? = nil,
        requiresAuth: Bool = true,
        isRetry: Bool = false
    ) async throws -> Data {
        try Self.refuseCallFromTokenHook()
        let url = try constructURL(endpoint: endpoint, id: id, parameters: parameters)
        var request = URLRequest(url: url)
        request.httpMethod = method.rawValue

        do {
            try await addHeaders(to: &request, requiresAuth: requiresAuth)
            let sentFor = scope.currentCustomer

            logger.logRequest(method: method.rawValue, url: url.absoluteString, headers: request.allHTTPHeaderFields, body: nil)
            let start = Date()

            let (data, response) = try await session.data(for: request)
            guard let httpResponse = response as? HTTPURLResponse else {
                throw SdkError.unknown(URLError(.badServerResponse))
            }

            logger.logResponse(
                method: method.rawValue,
                url: url.absoluteString,
                statusCode: httpResponse.statusCode,
                duration: Date().timeIntervalSince(start),
                body: nil
            )

            if !isRetry, shouldRefreshAndRetry(statusCode: httpResponse.statusCode, requiresAuth: requiresAuth, request: request, data: data) {
                try await refreshForRetry(staleAccessToken: bearerToken(of: request), sentFor: sentFor)
                return try await fetchData(
                    endpoint: endpoint, method: method, parameters: parameters,
                    id: id, requiresAuth: requiresAuth, isRetry: true
                )
            }

            guard (200..<300).contains(httpResponse.statusCode) else {
                throw SdkError.apiError(
                    statusCode: httpResponse.statusCode,
                    message: ApiErrorMessage.parse(data),
                    apiCode: ApiErrorMessage.code(data)
                )
            }

            guard !data.isEmpty else {
                throw SdkError.apiError(statusCode: httpResponse.statusCode, message: "Empty response")
            }
            return data
        } catch let error as SdkError {
            throw error
        } catch {
            if Self.isCancellation(error) {
                throw CancellationError()
            }
            logger.logError(method: method.rawValue, url: url.absoluteString, error: error)
            if let urlError = error as? URLError, urlError.isOffline {
                throw SdkError.noInternetConnection
            }
            throw SdkError.unknown(error)
        }
    }

    // MARK: - Private

    private func constructURL(
        endpoint: Endpoints,
        id: String?,
        parameters: [String: String]?
    ) throws -> URL {
        let base = config.baseURL
        let pathPrefix = endpoint.rawValue.starts(with: "auth/") ? "/" : "/api/\(config.apiVersion)/"

        var path = endpoint.rawValue
        if let id, path.contains("placeholder") {
            path = path.replacingOccurrences(of: "placeholder", with: id)
        }

        var urlString = base + pathPrefix + path

        if let id, !endpoint.rawValue.contains("placeholder") {
            urlString += "/\(id)"
        } else if !urlString.hasSuffix("/") {
            urlString += "/"
        }

        guard var components = URLComponents(string: urlString) else {
            throw SdkError.invalidURL
        }

        if let parameters, !parameters.isEmpty {
            var allowed = CharacterSet.urlQueryAllowed
            allowed.remove(charactersIn: "/+&=?")
            components.percentEncodedQueryItems = parameters.map {
                URLQueryItem(
                    name: $0.key.addingPercentEncoding(withAllowedCharacters: allowed) ?? $0.key,
                    value: $0.value.addingPercentEncoding(withAllowedCharacters: allowed) ?? $0.value
                )
            }
        }

        guard let url = components.url else {
            throw SdkError.invalidURL
        }

        return url
    }

    private func addHeaders(to request: inout URLRequest, requiresAuth: Bool, forceBasicAuth: Bool = false) async throws {
        let sendsUserToken = requiresAuth || (!forceBasicAuth && sessionProvider.getAccessToken() != nil)
        let canRenew = sessionProvider.getRefreshToken() != nil || (tokenRefresher != nil && currentTokens() != nil)
        if sendsUserToken, canRenew, needsRenewal() {
            let customer = scope.currentCustomer
            try await serializedRefresh(staleAccessToken: nil)
            try refuseAnotherCustomer(than: customer)
        }

        if !forceBasicAuth, let token = sessionProvider.getAccessToken() {
            request.setValue("Bearer \(token)", forHTTPHeaderField: "Authorization")
        } else {
            let credentials = "\(config.clientId):\(config.clientSecret)"
            if let data = credentials.data(using: .utf8) {
                request.setValue("Basic \(data.base64EncodedString())", forHTTPHeaderField: "Authorization")
            }
        }

        if !config.awsWafToken.isEmpty {
            request.setValue(config.awsWafToken, forHTTPHeaderField: "x-auth-validation")
        }

        if let customHeaders = await config.customHeadersProvider?() {
            for (key, value) in customHeaders {
                request.setValue(value, forHTTPHeaderField: key)
            }
        }
    }

    private func shouldRefreshAndRetry(statusCode: Int, requiresAuth: Bool, request: URLRequest, data: Data) -> Bool {
        if requiresAuth {
            if statusCode == 403, ApiErrorMessage.code(data) != nil {
                return false
            }
            return statusCode == 401 || statusCode == 403
        }
        return statusCode == 401 && bearerToken(of: request) != nil
    }

    private func bearerToken(of request: URLRequest) -> String? {
        request.value(forHTTPHeaderField: "Authorization")
            .flatMap { $0.hasPrefix("Bearer ") ? String($0.dropFirst("Bearer ".count)) : nil }
    }

    func refreshSession() async throws -> SignInCustomerResponse {
        try Self.refuseCallFromTokenHook()
        for _ in 0..<2 {
            let outcome: RefreshOutcome
            if let inFlight = refreshTask {
                outcome = try await Self.value(of: inFlight)
            } else {
                guard let tokens = currentTokens(), tokenRefresher != nil || sessionProvider.getRefreshToken() != nil else {
                    throw SdkError.authenticationRequired
                }
                scope.forgetRejection()
                outcome = try await startRefresh(from: tokens)
            }
            if case .refreshed(let response) = outcome {
                return response
            }
        }
        throw SdkError.unknown(SessionRefreshFailure.sessionChanged)
    }

    private static func refuseCallFromTokenHook() throws {
        if TokenHookContext.isRunning {
            throw SdkError.unknown(SessionRefreshFailure.sdkCallInsideHook)
        }
    }

    private func needsRenewal() -> Bool {
        guard case .authenticated(let accessToken, _, let expiresAt) = sessionProvider.getAuthState() else { return true }
        return Date().addingTimeInterval(scope.renewalMargin(forAccessToken: accessToken)) >= expiresAt
    }

    private func currentTokens() -> SessionTokens? {
        let accessToken = sessionProvider.getAccessToken()
        let refreshToken = sessionProvider.getRefreshToken()
        guard accessToken != nil || refreshToken != nil else { return nil }
        return SessionTokens(accessToken: accessToken ?? "", refreshToken: refreshToken ?? "")
    }

    private func refreshForRetry(staleAccessToken: String?, sentFor customer: String?) async throws {
        try refuseAnotherCustomer(than: customer)
        try await serializedRefresh(staleAccessToken: staleAccessToken)
        try refuseAnotherCustomer(than: customer)
    }

    private func refuseAnotherCustomer(than customer: String?) throws {
        if let customer, let current = scope.currentCustomer, current != customer {
            throw SdkError.authenticationRequired
        }
    }

    private func serializedRefresh(staleAccessToken: String?) async throws {
        do {
            try await refreshIfNeeded(staleAccessToken: staleAccessToken)
        } catch where Self.isRejectedRefresh(error) {
            throw SdkError.authenticationRequired
        }
    }

    private func refreshIfNeeded(staleAccessToken: String?) async throws {
        if let inFlight = refreshTask {
            _ = try await Self.value(of: inFlight)
            return
        }

        if let staleAccessToken {
            if let currentAccessToken = sessionProvider.getAccessToken(),
               !currentAccessToken.isEmpty,
               currentAccessToken != staleAccessToken {
                return
            }
        } else if !needsRenewal() {
            return
        }

        guard let tokens = currentTokens(), !scope.wasRejected(tokens) else {
            throw SdkError.authenticationRequired
        }
        _ = try await startRefresh(from: tokens)
    }

    private func startRefresh(from tokens: SessionTokens) async throws -> RefreshOutcome {
        let task = Task { () throws -> RefreshOutcome in
            defer { self.refreshTask = nil }
            do {
                return try await self.refresh(from: tokens)
            } catch let error as SdkError {
                throw error
            } catch {
                throw SdkError.unknown(error)
            }
        }
        refreshTask = task
        return try await Self.value(of: task)
    }

    private func refresh(from tokens: SessionTokens) async throws -> RefreshOutcome {
        let response: SignInCustomerResponse
        do {
            if let tokenRefresher {
                response = try await hookTokens(tokenRefresher, replacing: tokens)
            } else {
                response = try await endpointTokens(replacing: tokens)
            }
        } catch {
            if let current = currentTokens(), current != tokens {
                return .superseded
            }
            throw error
        }

        guard let current = currentTokens() else {
            throw SdkError.authenticationRequired
        }
        guard current == tokens else {
            return .superseded
        }

        let lifetime = TimeInterval(response.tokenExpiresIn)
        do {
            try sessionProvider.renewSession(
                .authenticated(
                    accessToken: response.accessToken,
                    refreshToken: response.refreshToken ?? tokens.refreshToken,
                    expiresAt: Date().addingTimeInterval(lifetime)
                ),
                userEmail: response.customerEmail
            )
        } catch {
            throw SdkError.wrapping(error)
        }
        scope.sessionRefreshed(customer: response.customerKey, accessToken: response.accessToken, lifetime: lifetime)
        sessionProvider.onTokenRefreshed(response: response)
        return .refreshed(response)
    }

    private func endpointTokens(replacing tokens: SessionTokens) async throws -> SignInCustomerResponse {
        guard !tokens.refreshToken.isEmpty else {
            throw endSession(tokens)
        }
        let tokenBody: [String: String] = [
            "grant_type": "refresh_token",
            "refresh_token": tokens.refreshToken
        ]
        do {
            return try await fetch(
                endpoint: .auth,
                method: .POST,
                body: tokenBody,
                requiresAuth: false
            )
        } catch let error as SdkError {
            if Self.isRejectedRefresh(error) {
                _ = endSession(tokens)
            }
            throw error
        }
    }

    private static func isRejectedRefresh(_ error: Error) -> Bool {
        guard case .apiError(let statusCode, _, _)? = error as? SdkError else { return false }
        return statusCode == 400 || statusCode == 401 || statusCode == 403
    }

    private func hookTokens(_ tokenRefresher: TokenRefresher, replacing tokens: SessionTokens) async throws -> SignInCustomerResponse {
        let renewed: RefreshedTokens
        do {
            renewed = try await Self.run(tokenRefresher, timeout: hookTimeout)
        } catch is HookTimedOut {
            throw SdkError.unknown(URLError(.timedOut))
        } catch is CancellationError {
            throw SdkError.unknown(SessionRefreshFailure.hookCancelled)
        } catch {
            if let kept = Self.failureKeepingSession(error) {
                throw kept
            }
            throw endSession(tokens)
        }

        guard !renewed.accessToken.isEmpty else {
            throw endSession(tokens)
        }
        return SignInCustomerResponse(
            accessToken: renewed.accessToken,
            tokenExpiresIn: renewed.expiresInSeconds,
            tokenType: "Bearer",
            refreshToken: renewed.refreshToken,
            user: nil
        )
    }

    private static func failureKeepingSession(_ error: Error) -> SdkError? {
        if let sdkError = error as? SdkError {
            if case .authenticationRequired = sdkError { return nil }
            return isRejectedRefresh(sdkError) ? nil : sdkError
        }
        if let urlError = error as? URLError {
            return urlError.isOffline ? .noInternetConnection : .unknown(urlError)
        }
        return nil
    }

    private func endSession(_ tokens: SessionTokens) -> SdkError {
        guard currentTokens() == tokens else { return .authenticationRequired }
        sessionProvider.onAuthenticationFailed()
        if currentTokens() == tokens {
            scope.markRejected(tokens)
        }
        scope.invalidateCache()
        return .authenticationRequired
    }

    private static func run(_ tokenRefresher: TokenRefresher, timeout: TimeInterval) async throws -> RefreshedTokens {
        let race = ResumeOnce<RefreshedTokens>()
        let hook = Task {
            let hookRun = TokenHookRun()
            do {
                let tokens = try await TokenHookContext.$run.withValue(hookRun) {
                    defer { hookRun.finish() }
                    return try await tokenRefresher.refreshTokens()
                }
                race.resume(with: .success(tokens))
            } catch {
                race.resume(with: .failure(error))
            }
        }
        let timer = Task {
            try? await Task.sleep(nanoseconds: UInt64(max(0, timeout) * 1_000_000_000))
            if !Task.isCancelled, race.resume(with: .failure(HookTimedOut())) {
                hook.cancel()
            }
        }
        defer { timer.cancel() }
        return try await withCheckedThrowingContinuation { race.install($0) }
    }

    private static func value<Success>(of task: Task<Success, Error>) async throws -> Success {
        let waiter = ResumeOnce<Success>()
        return try await withTaskCancellationHandler {
            try await withCheckedThrowingContinuation { continuation in
                waiter.install(continuation)
                Task { waiter.resume(with: await task.result) }
            }
        } onCancel: {
            waiter.resume(with: .failure(CancellationError()))
        }
    }

    private static func isCancellation(_ error: Error) -> Bool {
        if error is CancellationError { return true }
        if let urlError = error as? URLError, urlError.code == .cancelled { return Task.isCancelled }
        return false
    }

    private func handleTokenRefreshAndRetry<T: Decodable>(
        endpoint: Endpoints,
        method: HTTPMethod,
        parameters: [String: String]?,
        body: Encodable?,
        id: String?,
        requiresAuth: Bool,
        staleAccessToken: String?,
        sentFor: String?,
        timeout: TimeInterval? = nil
    ) async throws -> T {
        try await refreshForRetry(staleAccessToken: staleAccessToken, sentFor: sentFor)

        return try await fetch(
            endpoint: endpoint,
            method: method,
            parameters: parameters,
            body: body,
            id: id,
            requiresAuth: requiresAuth,
            isRetry: true,
            timeout: timeout
        )
    }
}

final class ResumeOnce<Success>: @unchecked Sendable {

    private let lock = NSLock()
    private var continuation: CheckedContinuation<Success, Error>?
    private var outcome: Result<Success, Error>?

    func install(_ continuation: CheckedContinuation<Success, Error>) {
        lock.lock()
        if let outcome {
            lock.unlock()
            continuation.resume(with: outcome)
            return
        }
        self.continuation = continuation
        lock.unlock()
    }

    @discardableResult
    func resume(with outcome: Result<Success, Error>) -> Bool {
        lock.lock()
        guard self.outcome == nil else {
            lock.unlock()
            return false
        }
        self.outcome = outcome
        let continuation = self.continuation
        self.continuation = nil
        lock.unlock()
        continuation?.resume(with: outcome)
        return true
    }
}

struct IgnoredResponseBody: Decodable {}

// MARK: - Type-erased Encodable wrapper

struct AnyEncodable: Encodable {
    private let encode: (Encoder) throws -> Void

    init(_ wrapped: Encodable) {
        self.encode = wrapped.encode
    }

    func encode(to encoder: Encoder) throws {
        try encode(encoder)
    }
}

// MARK: - Offline Detection

private extension URLError {

    var isOffline: Bool {
        [.notConnectedToInternet,
         .networkConnectionLost,
         .dataNotAllowed,
         .internationalRoamingOff].contains(code)
    }
}
