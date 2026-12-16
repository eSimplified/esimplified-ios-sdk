//
//  SdkConfig.swift
//  EsimplifiedSDK
//  Created by Kieran on 2026/06/04.
//

import Foundation

public enum SdkEnvironment: Equatable {
    case staging
    case testing
    case production
}

public struct SdkConfig: CustomReflectable {
    public let environment: SdkEnvironment
    public let clientName: String
    public let apiVersion: String
    public let clientId: String
    public let clientSecret: String
    public let awsWafToken: String
    public let enableLogging: Bool
    public let enableCaching: Bool
    public let customHeadersProvider: (() async -> [String: String])?

    public init(
        environment: SdkEnvironment,
        clientName: String,
        apiVersion: String = "v2",
        clientId: String,
        clientSecret: String,
        awsWafToken: String = "",
        enableLogging: Bool = false,
        enableCaching: Bool = true,
        customHeadersProvider: (() async -> [String: String])? = nil
    ) {
        self.environment = environment
        self.clientName = clientName
        self.apiVersion = apiVersion
        self.clientId = clientId
        self.clientSecret = clientSecret
        self.awsWafToken = awsWafToken
        self.enableLogging = enableLogging
        self.enableCaching = enableCaching
        self.customHeadersProvider = customHeadersProvider
    }

    public var customMirror: Mirror {
        Mirror(self, children: [
            "environment": environment,
            "clientName": clientName,
            "apiVersion": apiVersion,
            "clientId": Redaction.placeholder,
            "clientSecret": Redaction.placeholder,
            "awsWafToken": Redaction.placeholder,
            "enableLogging": enableLogging,
            "enableCaching": enableCaching,
        ], displayStyle: .struct)
    }

    var baseURL: String {
        switch environment {
        case .staging:
            return "https://\(clientName).stage.esimplified.io"
        case .testing:
            return "https://\(clientName).test.esimplified.io"
        case .production:
            return "https://\(clientName).live.esimplified.io"
        }
    }
}
