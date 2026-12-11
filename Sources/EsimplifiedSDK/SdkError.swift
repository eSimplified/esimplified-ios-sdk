//
//  SdkError.swift
//  EsimplifiedSDK
//  Created by Kieran on 2026/06/04.
//

import Foundation

public enum SdkError: Error, LocalizedError, CustomDebugStringConvertible {
    case apiError(statusCode: Int, message: String, apiCode: String? = nil)
    case decodingError(Error)
    case authenticationRequired
    case noInternetConnection
    case invalidURL
    case unknown(Error)

    public var isOffline: Bool {
        if case .noInternetConnection = self { return true }
        return false
    }

    public var statusCode: Int? {
        if case .apiError(let statusCode, _, _) = self { return statusCode }
        return nil
    }

    public var apiCode: String? {
        if case .apiError(_, _, let apiCode) = self { return apiCode }
        return nil
    }

    public func hasApiCode(_ code: ApiErrorCode) -> Bool {
        apiCode == code.rawValue
    }

    public var isEmailNotVerified: Bool {
        if hasApiCode(.emailNotVerified) { return true }
        guard case .apiError(_, let message, let apiCode) = self, apiCode == "invalid_grant" else { return false }
        return message.localizedCaseInsensitiveContains("not verified")
    }

    var isCancellation: Bool {
        if case .unknown(let error) = self { return error is CancellationError }
        return false
    }

    var isDecodingFailure: Bool {
        if case .decodingError = self { return true }
        return false
    }

    static func wrapping(_ error: Error) -> SdkError {
        error as? SdkError ?? .unknown(error)
    }

    public var debugDescription: String {
        switch self {
        case .decodingError(let error): return "Decoding failed: \(Self.describe(error))"
        default: return errorDescription ?? "\(self)"
        }
    }

    private static func describe(_ error: Error) -> String {
        guard let decodingError = error as? DecodingError else { return error.localizedDescription }
        switch decodingError {
        case .keyNotFound(let key, let context):
            return "missing key '\(key.stringValue)'\(path(context))"
        case .valueNotFound(let type, let context):
            return "null value for \(type)\(path(context))"
        case .typeMismatch(let type, let context):
            return "expected \(type)\(path(context))"
        case .dataCorrupted(let context):
            return "corrupted data\(path(context)) — \(context.debugDescription)"
        @unknown default:
            return decodingError.localizedDescription
        }
    }

    private static func path(_ context: DecodingError.Context) -> String {
        let keys = context.codingPath.map(\.stringValue)
        return keys.isEmpty ? "" : " at \(keys.joined(separator: "."))"
    }

    public var errorDescription: String? {
        switch self {
        case .apiError(_, let message, _): return message
        case .decodingError: return "Something went wrong. Please try again."
        case .authenticationRequired: return "Authentication required"
        case .noInternetConnection: return "No internet connection"
        case .invalidURL: return "Invalid URL"
        case .unknown(let error): return error.localizedDescription
        }
    }
}

// MARK: Api Error Code

public enum ApiErrorCode: String {
    case invalidCode = "invalid_code"
    case codeExpired = "code_expired"
    case phoneAlreadyVerified = "phone_already_verified"
    case noPendingVerification = "no_pending_verification"
    case tooManyRequests = "too_many_requests"
    case providerError = "provider_error"
    case phoneVerificationRequired = "phone_verification_required"
    case emailNotVerified = "email_not_verified"
    case giftCardPinRequired = "gift_card_pin_required"
    case giftCardInvalid = "gift_card_invalid"
    case giftCardAlreadyRedeemed = "gift_card_already_redeemed"
    case giftCardNotActive = "gift_card_not_active"
    case giftCardUnusable = "gift_card_unusable"
    case giftCardProductNotFound = "gift_card_product_not_found"
    case giftCardNotAvailable = "gift_card_not_available"
    case giftCardInProgress = "gift_card_in_progress"
    case giftCardUnavailable = "gift_card_unavailable"
}
