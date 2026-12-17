//
//  NetworkLogger.swift
//  EsimplifiedSDK
//  Created by Kieran on 2026/06/04.
//

import Foundation
import OSLog

struct NetworkLogger {

    let isEnabled: Bool

    private static let signpost = Logger(subsystem: "io.esimplified.sdk", category: "network")

    func logRequest(method: String, url: String, headers: [String: String]?, body: Data?) {
        guard isEnabled else { return }
        print("🔵 REQUEST: \(method) - URL: \(Self.redactURL(url))")
        if let headers {
            for (key, value) in headers.sorted(by: { $0.key < $1.key }) {
                print("   📋 \(key): \(Self.redactHeaderValue(name: key, value: value))")
            }
        }
        if let body, let bodyString = String(data: body, encoding: .utf8) {
            let contentType = headers?.first(where: { $0.key.lowercased() == "content-type" })?.value ?? ""
            print("   📦 Body: \(Self.redactBody(raw: bodyString, contentType: contentType))")
        }
    }

    func logResponse(method: String, url: String, statusCode: Int, duration: TimeInterval, body: Data?) {
        guard isEnabled else { return }
        let emoji = (200...299).contains(statusCode) ? "✅" : "⚠️"
        let milliseconds = String(format: "%.0f", duration * 1000)
        let url = Self.redactURL(url)
        print("\(emoji) RESPONSE: \(url) - Status: \(statusCode) (\(milliseconds)ms)")
        Self.signpost.info("RESPONSE \(url, privacy: .public) status=\(statusCode, privacy: .public) duration=\(milliseconds, privacy: .public)ms")
        if let body, let bodyString = String(data: body, encoding: .utf8) {
            print("Response data: \(Self.redactBody(raw: bodyString, contentType: "application/json"))")
        }
    }

    func logError(method: String, url: String, error: Error) {
        guard isEnabled else { return }
        print("🔴 NETWORK ERROR: \(Self.redactURL(url)) - \(error)")
    }

    // MARK: Redaction

    private static let sensitiveHeaders: Set<String> = [
        "authorization",
        "x-auth-validation",
        "x-firebase-appcheck",
        "cookie",
        "set-cookie",
    ]

    private static let sensitiveBodyKeys: Set<String> = [
        "password",
        "current_password",
        "new_password",
        "old_password",
        "client_secret",
        "secret",
        "refresh_token",
        "access_token",
        "token",
        "ephemeral_key",
        "publishable_key",
        "activation_code",
        "qr_code",
        "sm_dp_address",
        "customer_ref",
        "pin",
        "email",
        "first_name",
        "last_name",
        "mobile_number",
        "phone_number",
        "phone",
        "id_token",
        "full_name",
        "customer_id",
        "referral_code",
        "external_reference",
        "iccid",
        "eid",
        "imsi",
        "msisdn",
        "voucher_code",
        "promo_code",
    ]

    private static let redactedPlaceholder = "***REDACTED***"

    static func redactURL(_ url: String) -> String {
        guard var components = URLComponents(string: url), let items = components.queryItems else { return url }
        guard items.contains(where: { sensitiveBodyKeys.contains($0.name.lowercased()) }) else { return url }
        components.queryItems = items.map { item in
            sensitiveBodyKeys.contains(item.name.lowercased()) ? URLQueryItem(name: item.name, value: redactedPlaceholder) : item
        }
        return components.string ?? redactedPlaceholder
    }

    static func redactHeaderValue(name: String, value: String) -> String {
        sensitiveHeaders.contains(name.lowercased()) ? redactedPlaceholder : value
    }

    static func redactBody(raw: String, contentType: String) -> String {
        guard !raw.isEmpty else { return raw }
        if contentType.range(of: "json", options: .caseInsensitive) != nil {
            return redactJSON(raw)
        }
        if contentType.range(of: "x-www-form-urlencoded", options: .caseInsensitive) != nil {
            return redactForm(raw)
        }
        return raw
    }

    private static func redactJSON(_ raw: String) -> String {
        guard let data = raw.data(using: .utf8),
              let parsed = try? JSONSerialization.jsonObject(with: data, options: .fragmentsAllowed) else {
            return "\(redactedPlaceholder) (not valid JSON, \(raw.utf8.count) bytes)"
        }
        let redacted = redactValue(parsed)
        guard JSONSerialization.isValidJSONObject(redacted) else {
            return parsed is String ? "\(redactedPlaceholder) (JSON text, \(raw.utf8.count) bytes)" : raw
        }
        guard let outputData = try? JSONSerialization.data(withJSONObject: redacted, options: .prettyPrinted),
              let outputString = String(data: outputData, encoding: .utf8) else {
            return raw
        }
        return outputString
    }

    private static func redactValue(_ value: Any) -> Any {
        if let dictionary = value as? [String: Any] {
            var output: [String: Any] = [:]
            for (key, nested) in dictionary {
                if sensitiveBodyKeys.contains(key.lowercased()), !(nested is NSNull) {
                    output[key] = redactedPlaceholder
                } else {
                    output[key] = redactValue(nested)
                }
            }
            return output
        }
        if let array = value as? [Any] {
            return array.map { redactValue($0) }
        }
        return value
    }

    private static func redactForm(_ raw: String) -> String {
        let pairs = raw.split(separator: "&").map { pair -> String in
            let parts = pair.split(separator: "=", maxSplits: 1, omittingEmptySubsequences: false)
            guard parts.count == 2 else { return String(pair) }
            let key = String(parts[0])
            let value = String(parts[1])
            if sensitiveBodyKeys.contains(key.lowercased()) {
                return "\(key)=\(redactedPlaceholder)"
            }
            return "\(key)=\(value)"
        }
        return pairs.joined(separator: "&")
    }
}
