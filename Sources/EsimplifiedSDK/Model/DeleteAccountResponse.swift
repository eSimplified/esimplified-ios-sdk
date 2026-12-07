//
//  DeleteAccountResponse.swift
//  KnowRoaming
//
//  Created by Kieran on 2025/02/17.
//

import Foundation

// MARK: Delete Account Response

public struct DeleteAccountResponse: Codable {
    public var deleted: Bool?

    public init(deleted: Bool? = nil) {
        self.deleted = deleted
    }
}
