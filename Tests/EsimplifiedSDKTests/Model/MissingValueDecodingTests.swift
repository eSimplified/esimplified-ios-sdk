//
//  MissingValueDecodingTests.swift
//  EsimplifiedSDK
//  Created by Kieran on 2026/12/07.
//

import Testing
import Foundation
@testable import EsimplifiedSDK

@Suite("Responses With Missing Values")
struct MissingValueDecodingTests {

    private func decode<T: Decodable>(_ json: String) throws -> T {
        try JSONDecoder().decode(T.self, from: Data(json.utf8))
    }

    @Test("A plan with only its id decodes, and every other value is nil")
    func planWithOnlyItsID() throws {
        let plan: Package = try decode(#"{"package_type_id":656899}"#)

        #expect(plan.packageTypeID == 656899)
        #expect(plan.name == nil)
        #expect(plan.price == nil)
        #expect(plan.dataGB == nil)
        #expect(plan.country == nil)
        #expect(plan.currencyObject == nil)
        #expect(plan.validityDays == nil)
        #expect(plan.formattedData == nil)
        #expect(plan.formattedDataAndValidity == nil)
    }

    @Test("A plan with no id is rejected")
    func planWithoutID() {
        #expect(throws: DecodingError.self) {
            let _: Package = try decode(#"{"name":"5 GB"}"#)
        }
    }

    @Test("An order with only its id decodes")
    func orderWithOnlyItsID() throws {
        let order: Order = try decode(#"{"order_uuid":"4cf03e26"}"#)

        #expect(order.orderUUID == "4cf03e26")
        #expect(order.orderNumber == nil)
        #expect(order.esim == nil)
        #expect(order.finalPrice == nil)
        #expect(order.paymentMethod == nil)
        #expect(order.purchaseCurrencyObject == nil)
    }

    @Test("Order details with only the order number decode")
    func orderDetailWithOnlyItsNumber() throws {
        let detail: OrderDetail = try decode(#"{"order_number":8084}"#)

        #expect(detail.orderNumber == 8084)
        #expect(detail.orderStatus == nil)
        #expect(detail.package == nil)
        #expect(detail.packageValidity == nil)
        #expect(detail.orderTypeEnum == nil)
        #expect(detail.packagePurchaseDate == nil)
        #expect(detail.packageExpiryDate == nil)
        #expect(detail.isSettlementFailure == false)
        #expect(detail.isFulfilled == false)
    }

    @Test("A country with only its code decodes")
    func countryWithOnlyItsCode() throws {
        let country: Country = try decode(#"{"country_code":"ZA"}"#)

        #expect(country.countryCode == "ZA")
        #expect(country.countryName == nil)
        #expect(country.countryFlag == nil)
        #expect(country.isRegion == nil)
    }

    @Test("A list response keeps its items when the count is missing")
    func listWithoutCount() throws {
        let response: EsimsResponse = try decode(#"{"results":[{"iccid":"8910300000000000001"}]}"#)

        #expect(response.count == nil)
        #expect(response.esims.count == 1)
        #expect(response.esims.first?.archived == nil)
        #expect(response.esims.first?.isPrimary == nil)
        #expect(response.esims.first?.assignedDate == nil)
    }

    @Test("A list response with no list is rejected")
    func listWithoutResults() {
        #expect(throws: DecodingError.self) {
            let _: EsimsResponse = try decode(#"{"count":1}"#)
        }
    }

    @Test("A payment response with no payment data is rejected")
    func paymentWithoutData() {
        #expect(throws: DecodingError.self) {
            let _: PaymentResponse = try decode(#"{"detail":"ok"}"#)
        }
    }

    @Test("An empty action result decodes with nothing set")
    func emptyActionResults() throws {
        let deleted: DeleteAccountResponse = try decode("{}")
        let changed: ChangePasswordResponse = try decode("{}")
        let forgot: ForgotPasswordResponse = try decode("{}")
        let verified: VerifyEmailResponse = try decode("{}")
        let registered: RegisterCustomerResponse = try decode("{}")
        let updated: UpdateCustomerResponse = try decode("{}")
        let visa: VisaValidateResponse = try decode("{}")

        #expect(deleted.deleted == nil)
        #expect(changed.password_reset == nil)
        #expect(forgot.email == nil)
        #expect(forgot.detail == nil)
        #expect(verified.email_verified == nil)
        #expect(registered.success == nil)
        #expect(updated.updated == nil)
        #expect(visa.eligible == nil)
    }

    @Test("A stock check with no values decodes")
    func stockCheckWithNoValues() throws {
        let stock: CheckStockResponse = try decode("{}")

        #expect(stock.stock == nil)
        #expect(stock.package == nil)
    }

    @Test("A Kreds balance with no values decodes")
    func kredsBalanceWithNoValues() throws {
        let balance: KredsLoyaltyBalanceResponse = try decode("{}")

        #expect(balance.totalLoyaltyPoints == nil)
        #expect(balance.totalLoyaltyPointsDetail == nil)
    }
}
