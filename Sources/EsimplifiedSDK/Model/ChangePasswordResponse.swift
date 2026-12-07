//
//  ChangePasswordResponse.swift
//  KnowRoaming
//
//  Created by Kieran on 2025/03/30.
//

// MARK: Change Password Response

public struct ChangePasswordResponse: Codable {
    public var password_reset: Bool

    public init(password_reset: Bool = false) {
        self.password_reset = password_reset
    }

    public init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        password_reset = try container.decodeIfPresent(Bool.self, forKey: .password_reset) ?? false
    }

    enum codingKeys: String {
        case passwordReset = "password_reset"
    }
}
