//
//  PaymentMethodSetupIntent.swift
//  EsimplifiedSDK
//  Created by Kieran on 2026/10/22.
//

import Foundation

// MARK: Payment Method Setup Intent

public struct PaymentMethodSetupIntent: Codable, Equatable, CustomReflectable {
    public let clientSecret: String
    public let customerID: String?
    public let publishableKey: String?

    public init(clientSecret: String, customerID: String? = nil, publishableKey: String? = nil) {
        self.clientSecret = clientSecret
        self.customerID = customerID
        self.publishableKey = publishableKey
    }

    public var customMirror: Mirror {
        Mirror(self, children: [
            "clientSecret": Redaction.placeholder,
            "customerID": customerID as Any,
            "publishableKey": Redaction.hide(publishableKey),
        ], displayStyle: .struct)
    }

    enum CodingKeys: String, CodingKey {
        case clientSecret = "client_secret"
        case customerID = "customer_id"
        case publishableKey = "publishable_key"
    }
}
