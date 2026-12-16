//
//  SecretsStayOutOfPrintedValuesTests.swift
//  EsimplifiedSDK
//

import Foundation
import Testing
@testable import EsimplifiedSDK

@Suite("Secrets stay out of printed values")
struct SecretsStayOutOfPrintedValuesTests {

    private func everyPrintedForm(of value: Any) -> String {
        var dumped = ""
        dump(value, to: &dumped)
        return [String(describing: value), String(reflecting: value), "\(value)", "\([value])", dumped].joined(separator: "\n")
    }

    @Test("Refreshed tokens print their lifetime and no token")
    func refreshedTokens() {
        let printed = everyPrintedForm(of: RefreshedTokens(accessToken: "SECRET-ACCESS", refreshToken: "SECRET-REFRESH", expiresInSeconds: 3600))

        #expect(!printed.contains("SECRET"))
        #expect(printed.contains("3600"))
    }

    @Test("Refreshed tokens with the same values are still equal")
    func refreshedTokensStayEquatable() {
        let tokens = RefreshedTokens(accessToken: "a", refreshToken: "r", expiresInSeconds: 60)

        #expect(tokens == RefreshedTokens(accessToken: "a", refreshToken: "r", expiresInSeconds: 60))
        #expect(tokens != RefreshedTokens(accessToken: "other", refreshToken: "r", expiresInSeconds: 60))
    }

    @Test("The SDK config prints no client id, client secret or WAF token")
    func sdkConfig() {
        let config = SdkConfig(environment: .production, clientName: "acme", clientId: "SECRET-ID", clientSecret: "SECRET-CLIENT", awsWafToken: "SECRET-WAF")

        let printed = everyPrintedForm(of: config)

        #expect(!printed.contains("SECRET"))
        #expect(printed.contains("acme"))
        #expect(printed.contains("production"))
    }

    @Test("A signed-in state prints when it expires and no token")
    func authState() {
        let state = AuthState.authenticated(accessToken: "SECRET-ACCESS", refreshToken: "SECRET-REFRESH", expiresAt: Date(timeIntervalSince1970: 0))

        let printed = everyPrintedForm(of: state)

        #expect(!printed.contains("SECRET"))
        #expect(printed.contains("authenticated"))
        #expect(printed.contains("1970"))
        #expect(everyPrintedForm(of: AuthState.unauthenticated).contains("unauthenticated"))
        #expect(state.accessToken == "SECRET-ACCESS")
        #expect(state.refreshToken == "SECRET-REFRESH")
    }

    @Test("A sign-in response prints no token")
    func signInResponse() {
        let response = SignInCustomerResponse(accessToken: "SECRET-ACCESS", tokenExpiresIn: 3600, tokenType: "Bearer", scope: "all", refreshToken: "SECRET-REFRESH", user: nil, newUser: true)

        let printed = everyPrintedForm(of: response)

        #expect(!printed.contains("SECRET"))
        #expect(printed.contains("3600"))
        #expect(printed.contains("Bearer"))
    }

    @Test("Payment values print no client secret, payment link or key")
    func paymentValues() {
        let intent = PaymentMethodSetupIntent(clientSecret: "SECRET-CLIENT", customerID: "customer-1", publishableKey: "SECRET-KEY")
        let payment = PaymentData(uri: "SECRET-INTENT", orderID: "order-1", isIntent: true, customerRef: "SECRET-REF", ephemeralKey: "SECRET-EPHEMERAL", publishableKey: "SECRET-KEY", zeroCharge: false)

        let printed = everyPrintedForm(of: intent) + everyPrintedForm(of: payment)

        #expect(!printed.contains("SECRET"))
        #expect(printed.contains("customer-1"))
        #expect(printed.contains("order-1"))
    }

    @Test("Requests that carry a password print everything but the password")
    func passwordRequests() {
        let registration = UserRegistrationRequest(firstName: "Ada", lastName: "Lovelace", email: "ada@example.com", mobileNumber: "+27820000001", password: "SECRET-PASSWORD", marketingOptIn: true)
        let customer = RegisterCustomerRequest(firstName: "Ada", lastName: "Lovelace", email: "ada@example.com", mobileNumber: "+27820000001", referredBy: nil, password: "SECRET-PASSWORD", marketingOptIn: nil)
        let update = UpdateCustomerRequest(firstName: "Ada", password: "SECRET-PASSWORD")

        let printed = everyPrintedForm(of: registration) + everyPrintedForm(of: customer) + everyPrintedForm(of: update)

        #expect(!printed.contains("SECRET"))
        #expect(printed.contains("Ada"))
    }

    @Test("A request with a hidden password is still sent with it")
    func hiddenPasswordIsStillEncoded() throws {
        let update = UpdateCustomerRequest(firstName: "Ada", password: "SECRET-PASSWORD")

        let sent = String(decoding: try JSONEncoder().encode(update), as: UTF8.self)

        #expect(sent.contains("SECRET-PASSWORD"))
    }
}
