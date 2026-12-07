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
    public var email_verified: Bool?

    public init(email: String? = nil, email_verified: Bool? = nil) {
        self.email = email
        self.email_verified = email_verified
    }
}
