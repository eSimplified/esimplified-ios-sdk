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

    @Test("A plan with only its id decodes: text is empty, and values Android leaves out are nil")
    func planWithOnlyItsID() throws {
        let plan: Package = try decode(#"{"package_type_id":656899}"#)

        #expect(plan.packageTypeID == 656899)
        #expect(plan.name == "")
        #expect(plan.packageSlug == "")
        #expect(plan.price == nil)
        #expect(plan.dataGB == nil)
        #expect(plan.country == nil)
        #expect(plan.currencyObject == nil)
        #expect(plan.validityDays == nil)
        #expect(plan.formattedData == nil)
        #expect(plan.formattedDataAndValidity == "")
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
        #expect(order.paymentMethod == .unknown)
        #expect(order.packageName == "")
        #expect(order.conversionTracked == false)
        #expect(order.purchaseCurrencyObject == nil)
    }

    @Test("Order details with only the order number decode")
    func orderDetailWithOnlyItsNumber() throws {
        let detail: OrderDetail = try decode(#"{"order_number":8084}"#)

        #expect(detail.orderNumber == 8084)
        #expect(detail.orderStatus == "")
        #expect(detail.conversionTracked == false)
        #expect(detail.paymentMethod == .unknown)
        #expect(detail.package == nil)
        #expect(detail.packageValidity == nil)
        #expect(detail.orderTypeEnum == .buy)
        #expect(detail.packagePurchaseDate == nil)
        #expect(detail.packageExpiryDate == nil)
        #expect(detail.isSettlementFailure == false)
        #expect(detail.isFulfilled == false)
    }

    @Test("A country with only its code decodes")
    func countryWithOnlyItsCode() throws {
        let country: Country = try decode(#"{"country_code":"ZA"}"#)

        #expect(country.countryCode == "ZA")
        #expect(country.countryName == "")
        #expect(country.countryFlag == "")
        #expect(country.isRegion == false)
    }

    @Test("A list response keeps its items when the count is missing")
    func listWithoutCount() throws {
        let response: EsimsResponse = try decode(#"{"results":[{"iccid":"8910300000000000001"}]}"#)

        #expect(response.count == 0)
        #expect(response.esims.count == 1)
        #expect(response.esims.first?.archived == false)
        #expect(response.esims.first?.isPrimary == false)
        #expect(response.esims.first?.assignedDate == "")
        #expect(response.esims.first?.dataUsageRemainingBytes == 0)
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

    @Test("An empty action result decodes as not done")
    func emptyActionResults() throws {
        let deleted: DeleteAccountResponse = try decode("{}")
        let changed: ChangePasswordResponse = try decode("{}")
        let forgot: ForgotPasswordResponse = try decode("{}")
        let verified: VerifyEmailResponse = try decode("{}")
        let registered: RegisterCustomerResponse = try decode("{}")
        let updated: UpdateCustomerResponse = try decode("{}")
        let visa: VisaValidateResponse = try decode("{}")

        #expect(deleted.deleted == false)
        #expect(changed.password_reset == false)
        #expect(forgot.email == nil)
        #expect(forgot.detail == nil)
        #expect(verified.email_verified == false)
        #expect(registered.success == nil)
        #expect(updated.updated == nil)
        #expect(visa.eligible == false)
    }

    @Test("A restricted-country entry with no type is rejected")
    func restrictedCountryWithoutType() {
        #expect(throws: DecodingError.self) {
            let _: RestrictedCountry = try decode(#"{"country_code":"TR"}"#)
        }
    }

    @Test("A stock check with no values decodes")
    func stockCheckWithNoValues() throws {
        let stock: CheckStockResponse = try decode("{}")

        #expect(stock.stock == false)
        #expect(stock.package == nil)
    }

    @Test("A Kreds balance with no values decodes")
    func kredsBalanceWithNoValues() throws {
        let balance: KredsLoyaltyBalanceResponse = try decode("{}")

        #expect(balance.totalLoyaltyPoints == 0)
        #expect(balance.totalLoyaltyPointsDetail == nil)
    }
}
