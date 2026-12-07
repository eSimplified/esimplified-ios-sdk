//
//  TrackedOrderResponse.swift
//  KnowRoaming
//
//  Created by Kieran on 2025/03/23.
//

import Foundation

// MARK: Tracked Order Response

public struct TrackedOrderResponse: Codable {
    public var detail: String?
    public var conversionTracked: Bool

    public init(detail: String? = nil, conversionTracked: Bool = false) {
        self.detail = detail
        self.conversionTracked = conversionTracked
    }

    public init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        detail = try container.decodeIfPresent(String.self, forKey: .detail)
        conversionTracked = try container.decodeIfPresent(Bool.self, forKey: .conversionTracked) ?? false
    }

    enum CodingKeys: String, CodingKey {
        case detail
        case conversionTracked = "conversion_tracked"
    }
}
