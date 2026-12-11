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
    private var refreshTask: Task<Void, Error>?

    init(config: SdkConfig, sessionProvider: SessionProvider, tokenRefresher: TokenRefresher? = nil, session: URLSession? = nil) {
        self.config = config
        self.sessionProvider = sessionProvider
        self.tokenRefresher = tokenRefresher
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
        let url = try constructURL(endpoint: endpoint, id: id, parameters: parameters)
        var request = URLRequest(url: url)
        request.httpMethod = method.rawValue
        if let timeout {
            request.timeoutInterval = max(timeout, 1)
        }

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

        logger.logRequest(method: method.rawValue, url: url.absoluteString, headers: request.allHTTPHeaderFields, body: request.httpBody)
        let start = Date()

        do {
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
                    staleAccessToken: bearerToken(of: request), timeout: timeout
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
        let url = try constructURL(endpoint: endpoint, id: id, parameters: parameters)
        var request = URLRequest(url: url)
        request.httpMethod = method.rawValue
        try await addHeaders(to: &request, requiresAuth: requiresAuth)

        logger.logRequest(method: method.rawValue, url: url.absoluteString, headers: request.allHTTPHeaderFields, body: nil)
        let start = Date()

        do {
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
                try await serializedRefresh(staleAccessToken: bearerToken(of: request))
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
        if sendsUserToken, sessionProvider.getAuthState().isExpired, sessionProvider.getRefreshToken() != nil {
            try await serializedRefresh(staleAccessToken: nil)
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

    private func serializedRefresh(staleAccessToken: String?) async throws {
        if let inFlight = refreshTask {
            do {
                try await inFlight.value
            } catch SdkError.authenticationRequired where tokenRefresher != nil {
                throw SdkError.authenticationRequired
            } catch {}
            return try await serializedRefresh(staleAccessToken: staleAccessToken)
        }

        if let staleAccessToken {
            if let currentAccessToken = sessionProvider.getAccessToken(),
               !currentAccessToken.isEmpty,
               currentAccessToken != staleAccessToken {
                return
            }
        } else if !sessionProvider.getAuthState().isExpired {
            return
        }

        guard let refreshToken = sessionProvider.getRefreshToken() else {
            sessionProvider.onAuthenticationFailed()
            throw SdkError.authenticationRequired
        }

        let task = Task {
            defer { self.refreshTask = nil }
            if let tokenRefresher = self.tokenRefresher {
                try await self.executeHookRefresh(tokenRefresher)
            } else {
                try await self.executeRefresh(refreshToken: refreshToken)
            }
        }
        refreshTask = task
        try await task.value
    }

    private func executeRefresh(refreshToken: String) async throws {
        let tokenBody: [String: String] = [
            "grant_type": "refresh_token",
            "refresh_token": refreshToken
        ]

        let response: SignInCustomerResponse
        do {
            response = try await fetch(
                endpoint: .auth,
                method: .POST,
                body: tokenBody,
                requiresAuth: false
            )
        } catch let error as SdkError {
            if case .apiError(let statusCode, _, _) = error,
               statusCode == 400 || statusCode == 401 || statusCode == 403 {
                sessionProvider.onAuthenticationFailed()
                throw SdkError.authenticationRequired
            }
            throw error
        }

        let expiresAt = Date().addingTimeInterval(TimeInterval(response.tokenExpiresIn))
        try sessionProvider.saveAuthState(.authenticated(
            accessToken: response.accessToken,
            refreshToken: response.refreshToken ?? refreshToken,
            expiresAt: expiresAt
        ))
        sessionProvider.onTokenRefreshed(response: response)
    }

    private func executeHookRefresh(_ tokenRefresher: TokenRefresher) async throws {
        let tokens: RefreshedTokens
        do {
            tokens = try await tokenRefresher.refreshTokens()
        } catch {
            if Self.isCancellation(error) {
                throw CancellationError()
            }
            sessionProvider.onAuthenticationFailed()
            throw SdkError.authenticationRequired
        }

        guard !tokens.accessToken.isEmpty else {
            sessionProvider.onAuthenticationFailed()
            throw SdkError.authenticationRequired
        }

        try sessionProvider.saveAuthState(.authenticated(
            accessToken: tokens.accessToken,
            refreshToken: tokens.refreshToken,
            expiresAt: Date().addingTimeInterval(TimeInterval(tokens.expiresInSeconds))
        ))
        sessionProvider.onTokenRefreshed(response: SignInCustomerResponse(
            accessToken: tokens.accessToken,
            tokenExpiresIn: tokens.expiresInSeconds,
            tokenType: "Bearer",
            refreshToken: tokens.refreshToken,
            user: nil
        ))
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
        timeout: TimeInterval? = nil
    ) async throws -> T {
        try await serializedRefresh(staleAccessToken: staleAccessToken)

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
