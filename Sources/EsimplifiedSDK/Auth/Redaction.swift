//
//  Redaction.swift
//  EsimplifiedSDK
//

import Foundation

enum Redaction {

    static let placeholder = "***REDACTED***"

    static func hide(_ secret: String?) -> Any {
        secret == nil ? Optional<String>.none as Any : placeholder
    }
}
