//
//  NotificationSettingsResponse.swift
//  KnowRoaming
//
//  Created by Kieran on 2025/08/14.
//

import Foundation

// MARK: Notification Settings

public struct NotificationSettings: Codable {
    public let type: String
    public let enabled: Bool

    public init(type: String, enabled: Bool = false) {
        self.type = type
        self.enabled = enabled
    }

    public init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        type = try container.decode(String.self, forKey: .type)
        enabled = try container.decodeIfPresent(Bool.self, forKey: .enabled) ?? false
    }
}
