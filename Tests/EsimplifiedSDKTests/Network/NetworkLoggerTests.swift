//
//  NetworkLoggerTests.swift
//  EsimplifiedSDK
//  Created by Kieran on 2026/11/11.
//

import Foundation
import Testing
@testable import EsimplifiedSDK

@Suite("Network Logger")
struct NetworkLoggerTests {

    @Test("A token or email in the address is logged redacted and the rest of the address is kept")
    func sensitiveQueryValuesAreRedacted() throws {
        let logged = NetworkLogger.redactURL("https://acme.live.esimplified.io/api/v2/customer/verify/?token=SECRET-TOKEN&email=private%40example.com&limit=5")

        #expect(!logged.contains("SECRET-TOKEN"))
        #expect(!logged.contains("private"))
        #expect(logged.contains("https://acme.live.esimplified.io/api/v2/customer/verify/"))
        #expect(logged.contains("limit=5"))
        #expect(logged.contains("token="))
    }

    @Test("An address with nothing sensitive in it is logged as it is", arguments: [
        "https://acme.live.esimplified.io/api/v2/countries/",
        "https://acme.live.esimplified.io/api/v2/packages/?country_code=ZA&limit=20",
    ])
    func plainAddressIsLoggedAsItIs(_ url: String) throws {
        #expect(NetworkLogger.redactURL(url) == url)
    }

    @Test("Identifiers that both SDKs hide are redacted in a body")
    func sharedIdentifiersAreRedacted() throws {
        let raw = #"{"id_token":"SECRET-1","full_name":"SECRET-2","customer_id":"SECRET-3","referral_code":"SECRET-4","external_reference":"SECRET-5","iccid":"SECRET-6","eid":"SECRET-7","imsi":"SECRET-8","msisdn":"SECRET-9","voucher_code":"SECRET-10","promo_code":"SECRET-11","country":"ZA"}"#

        let logged = NetworkLogger.redactBody(raw: raw, contentType: "application/json")

        #expect(!logged.contains("SECRET"))
        #expect(logged.contains("ZA"))
    }

    @Test("A gift-card request body logs the PIN and personal details redacted")
    func giftCardRequestIsRedacted() throws {
        let raw = #"{"pin":"99954819342337407","first_name":"Ada","last_name":"Lovelace","email":"ada@example.com","marketing_opt_in":true,"acquisition_source":"gift-card"}"#

        let logged = NetworkLogger.redactBody(raw: raw, contentType: "application/json")

        #expect(!logged.contains("99954819342337407"))
        #expect(!logged.contains("ada@example.com"))
        #expect(!logged.contains("Lovelace"))
        #expect(logged.contains("***REDACTED***"))
        #expect(logged.contains("gift-card"))
    }

    @Test("A gift-card response logs the package but not the customer's email")
    func giftCardResponseIsRedacted() throws {
        let raw = #"{"success":true,"message":"Check your email","customer_id":42,"email":"new@example.com","order_uuid":"9a2c","package":{"name":"Australia 3 GB 10 Days"}}"#

        let logged = NetworkLogger.redactBody(raw: raw, contentType: "application/json")

        #expect(!logged.contains("new@example.com"))
        #expect(logged.contains("Australia 3 GB 10 Days"))
        #expect(logged.contains("9a2c"))
    }

    @Test("A token response logs both tokens redacted")
    func tokenResponseIsRedacted() throws {
        let raw = #"{"access_token":"secret-access-1234567890","expires_in":3600,"token_type":"Bearer","scope":"all","refresh_token":"secret-refresh-0987654321"}"#

        let logged = NetworkLogger.redactBody(raw: raw, contentType: "application/json")

        #expect(!logged.contains("secret-access"))
        #expect(!logged.contains("secret-refresh"))
        #expect(logged.contains("Bearer"))
    }

    @Test("A token response that is not valid JSON never logs the tokens", arguments: [
        #"{"access_token":"secret-access-1234567890","expires_in":3600,"token_type":"Bearer","scope":"all","refresh_token":"secret-refresh-09876"#,
        #"{"access_token":"secret-access-1234567890","refresh_token":"secret-refresh-0987654321"} trailing"#,
        #"access_token=secret-access-1234567890&refresh_token=secret-refresh-0987654321"#
    ])
    func unreadableTokenResponseIsNotLogged(_ raw: String) throws {
        let logged = NetworkLogger.redactBody(raw: raw, contentType: "application/json")

        #expect(!logged.contains("secret-access"), "\(logged)")
        #expect(!logged.contains("secret-refresh"), "\(logged)")
    }

    @Test("A JSON body that cannot be read is logged as its size only")
    func unreadableJsonBodyIsLoggedAsItsSize() throws {
        let raw = "<html><head><title>502 Bad Gateway</title></head><body>nginx</body></html>"

        let logged = NetworkLogger.redactBody(raw: raw, contentType: "application/json")

        #expect(logged == "***REDACTED*** (not valid JSON, \(raw.utf8.count) bytes)")
    }

    @Test("A body that is a bare JSON value is logged without crashing", arguments: [
        ("true", "true"),
        ("42", "42"),
        ("null", "null"),
        (#""secret-access-1234567890""#, "***REDACTED*** (JSON text, 26 bytes)")
    ])
    func bareJsonValueIsLogged(_ raw: String, _ expected: String) throws {
        let logged = NetworkLogger.redactBody(raw: raw, contentType: "application/json")

        #expect(logged == expected)
    }

    @Test("A profile response logs names and phone numbers redacted")
    func profileIsRedacted() throws {
        let raw = #"{"first_name":"Ada","last_name":"Lovelace","email":"ada@example.com","mobile_number":"+27821234567","preferred_currency":"ZAR"}"#

        let logged = NetworkLogger.redactBody(raw: raw, contentType: "application/json")

        #expect(!logged.contains("Ada"))
        #expect(!logged.contains("+27821234567"))
        #expect(logged.contains("ZAR"))
    }
}
