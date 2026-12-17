//
//  ApiErrorMessageTests.swift
//  EsimplifiedSDK
//  Created by Kieran on 2026/09/07.
//

import Testing
import Foundation
@testable import EsimplifiedSDK

@Suite("Api Error Message")
struct ApiErrorMessageTests {

    private func parse(_ json: String) -> String {
        ApiErrorMessage.parse(Data(json.utf8))
    }

    @Test("code is read from the body when present")
    func codeField() {
        #expect(ApiErrorMessage.code(Data(#"{"code":"invalid_code","detail":"Wrong"}"#.utf8)) == "invalid_code")
        #expect(ApiErrorMessage.code(Data(#"{"detail":"Wrong"}"#.utf8)) == nil)
        #expect(ApiErrorMessage.code(Data(#"{"code":""}"#.utf8)) == nil)
    }

    @Test("message key wins")
    func messageKey() {
        #expect(parse(#"{"message":"Card declined"}"#) == "Card declined")
    }

    @Test("detail key is used when message is absent")
    func detailKey() {
        #expect(parse(#"{"detail":"Not found."}"#) == "Not found.")
    }

    @Test("field errors are labelled with the field name")
    func fieldErrors() {
        #expect(parse(#"{"phone_number":["This field may not be blank."]}"#) == "Phone number: This field may not be blank.")
    }

    @Test("multiple field errors are listed one per line, sorted by field")
    func multipleFieldErrors() {
        let message = parse(#"{"phone_number":["Enter a valid phone number."],"email":["Enter a valid email address."]}"#)
        #expect(message == "Email: Enter a valid email address.\nPhone number: Enter a valid phone number.")
    }

    @Test("non_field_errors are not labelled")
    func nonFieldErrors() {
        #expect(parse(#"{"non_field_errors":["Unable to log in with provided credentials."]}"#) == "Unable to log in with provided credentials.")
    }

    @Test("nested error objects are flattened")
    func nestedErrors() {
        #expect(parse(#"{"errors":{"phone_number":["Required."]}}"#) == "Phone number: Required.")
    }

    @Test("plain text bodies are returned as is")
    func plainText() {
        #expect(parse("Bad Gateway") == "Bad Gateway")
    }

    @Test("an HTML or XML error page is not the message")
    func markupPage() {
        let gateway = "<html>\r\n<head><title>502 Bad Gateway</title></head>\r\n<body>\r\n<center><h1>502 Bad Gateway</h1></center>\r\n</body>\r\n</html>\r\n"
        let unavailable = "\n<!DOCTYPE html>\n<html lang=\"en\"><head><title>503 Service Temporarily Unavailable</title></head><body><h1>Service Unavailable</h1></body></html>"
        let xml = "<?xml version=\"1.0\" encoding=\"UTF-8\"?><Error><Code>AccessDenied</Code></Error>"

        #expect(parse(gateway) == ApiErrorMessage.fallback)
        #expect(parse(unavailable) == ApiErrorMessage.fallback)
        #expect(parse(xml) == ApiErrorMessage.fallback)
    }

    @Test("plain text that only mentions a tag is still returned as is")
    func plainTextWithAngleBrackets() {
        #expect(parse("Rate limit <100/min> exceeded") == "Rate limit <100/min> exceeded")
    }

    @Test("empty bodies fall back")
    func emptyBody() {
        #expect(parse("") == ApiErrorMessage.fallback)
        #expect(parse("{}") == ApiErrorMessage.fallback)
    }
}
