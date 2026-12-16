//
//  SignInCustomerResponse.swift
//  KnowRoaming
//
//  Created by Kieran on 2025/02/17.
//

import Foundation

// MARK: Sign In Customer Response

public struct SignInCustomerResponse: Codable, CustomReflectable {
    public var accessToken: String = ""
    public var tokenExpiresIn: Int = 0
    public var tokenType: String = ""
    public var scope: String = ""
    public var refreshToken: String? = ""
    public var user: User? = User()
    public var newUser: Bool?

    public init(accessToken: String = "", tokenExpiresIn: Int = 0, tokenType: String = "", scope: String = "", refreshToken: String? = "", user: User? = User(), newUser: Bool? = nil) {
        self.accessToken = accessToken
        self.tokenExpiresIn = tokenExpiresIn
        self.tokenType = tokenType
        self.scope = scope
        self.refreshToken = refreshToken
        self.user = user
        self.newUser = newUser
    }

    public var customMirror: Mirror {
        Mirror(self, children: [
            "accessToken": Redaction.placeholder,
            "tokenExpiresIn": tokenExpiresIn,
            "tokenType": tokenType,
            "scope": scope,
            "refreshToken": Redaction.hide(refreshToken),
            "user": user as Any,
            "newUser": newUser as Any,
        ], displayStyle: .struct)
    }

    enum CodingKeys: String, CodingKey {
        case user, scope
        case accessToken = "access_token"
        case tokenExpiresIn = "expires_in"
        case tokenType = "token_type"
        case refreshToken = "refresh_token"
        case newUser = "new_user"
    }
}
