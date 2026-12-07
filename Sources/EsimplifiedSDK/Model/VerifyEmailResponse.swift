//
//  VerifyEmailResponse.swift
//  KnowRoaming
//
//  Created by Kieran on 2025/02/17.
//

import Foundation

// MARK: Verify Email Response

public struct VerifyEmailResponse: Codable {
    public var email: String?
    public var email_verified: Bool

    public init(email: String? = nil, email_verified: Bool = false) {
        self.email = email
        self.email_verified = email_verified
    }

    public init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        email = try container.decodeIfPresent(String.self, forKey: .email)
        email_verified = try container.decodeIfPresent(Bool.self, forKey: .email_verified) ?? false
    }
}
