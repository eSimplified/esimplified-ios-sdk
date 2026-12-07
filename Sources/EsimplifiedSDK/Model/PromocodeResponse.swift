//
//  PromoCodeResponse.swift
//  KnowRoaming
//
//  Created by Kieran on 2025/02/17.
//

import Foundation

// MARK: Promo Code Response

public struct PromoCodeResponse: Codable, Hashable {
    public var isValid: Bool
    public let discountCode: String?
    public let discountPercentage: Double?
    public let detail: String?
    public let productType: String?

    public init(isValid: Bool = false, discountCode: String? = nil, discountPercentage: Double? = nil, detail: String? = nil, productType: String? = nil) {
        self.isValid = isValid
        self.discountCode = discountCode
        self.discountPercentage = discountPercentage
        self.detail = detail
        self.productType = productType
    }

    public init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        isValid = try container.decodeIfPresent(Bool.self, forKey: .isValid) ?? false
        discountCode = try container.decodeIfPresent(String.self, forKey: .discountCode)
        discountPercentage = try container.decodeIfPresent(Double.self, forKey: .discountPercentage)
        detail = try container.decodeIfPresent(String.self, forKey: .detail)
        productType = try container.decodeIfPresent(String.self, forKey: .productType)
    }

    enum CodingKeys: String, CodingKey {
        case detail
        case isValid = "valid"
        case discountCode = "discount_code"
        case discountPercentage = "discount_percentage"
        case productType = "product_type"
    }
}
