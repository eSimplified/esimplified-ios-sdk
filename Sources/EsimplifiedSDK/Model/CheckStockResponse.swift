//
//  CheckStockResponse.swift
//  KnowRoaming
//
//  Created by Kieran on 2025/04/05.
//

import Foundation

// MARK: Check Stock Response

public struct CheckStockResponse: Codable {
    public let stock: Bool
    public let package: Package?
    public var promoCode: PromoCodeResponse?

    public init(stock: Bool = false, package: Package? = nil, promoCode: PromoCodeResponse? = nil) {
        self.stock = stock
        self.package = package
        self.promoCode = promoCode
    }

    public init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        stock = try container.decodeIfPresent(Bool.self, forKey: .stock) ?? false
        package = try container.decodeIfPresent(Package.self, forKey: .package)
        promoCode = try container.decodeIfPresent(PromoCodeResponse.self, forKey: .promoCode)
    }

    enum CodingKeys: String, CodingKey {
        case stock, package
        case promoCode = "promo_code"
    }
}
