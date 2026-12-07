//
//  DeleteAccountResponse.swift
//  KnowRoaming
//
//  Created by Kieran on 2025/02/17.
//

import Foundation

// MARK: Delete Account Response

public struct DeleteAccountResponse: Codable {
    public var deleted: Bool

    public init(deleted: Bool = false) {
        self.deleted = deleted
    }

    public init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        deleted = try container.decodeIfPresent(Bool.self, forKey: .deleted) ?? false
    }
}
