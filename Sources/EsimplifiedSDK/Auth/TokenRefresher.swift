//
//  TokenRefresher.swift
//  EsimplifiedSDK
//

import Foundation

public protocol TokenRefresher {
    func refreshTokens() async throws -> RefreshedTokens
}

public struct RefreshedTokens: Equatable, CustomReflectable {
    public let accessToken: String
    public let refreshToken: String
    public let expiresInSeconds: Int

    public init(accessToken: String, refreshToken: String, expiresInSeconds: Int) {
        self.accessToken = accessToken
        self.refreshToken = refreshToken
        self.expiresInSeconds = expiresInSeconds
    }

    public var customMirror: Mirror {
        Mirror(self, children: [
            "accessToken": Redaction.placeholder,
            "refreshToken": Redaction.placeholder,
            "expiresInSeconds": expiresInSeconds,
        ], displayStyle: .struct)
    }
}
