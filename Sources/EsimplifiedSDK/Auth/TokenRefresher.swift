//
//  TokenRefresher.swift
//  EsimplifiedSDK
//

import Foundation

public protocol TokenRefresher {
    func refreshTokens() async throws -> RefreshedTokens
}

public struct RefreshedTokens: Equatable {
    public let accessToken: String
    public let refreshToken: String
    public let expiresInSeconds: Int

    public init(accessToken: String, refreshToken: String, expiresInSeconds: Int) {
        self.accessToken = accessToken
        self.refreshToken = refreshToken
        self.expiresInSeconds = expiresInSeconds
    }
}
