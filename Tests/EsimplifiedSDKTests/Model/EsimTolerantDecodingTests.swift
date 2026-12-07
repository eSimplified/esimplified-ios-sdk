//
//  EsimTolerantDecodingTests.swift
//  EsimplifiedSDK
//  Created by Kieran on 2026/12/03.
//

import Testing
import Foundation
@testable import EsimplifiedSDK

@Suite("eSIM List Tolerant Decoding")
struct EsimTolerantDecodingTests {

    private static let esimKeys = [
        "country", "order_uuid", "android_sha", "archived", "order_number", "assigned_date",
        "package_details", "data_usage_remaining_bytes", "data_usage_remaining_gigabytes", "profile",
        "esim_name", "auto_top_up", "is_universal", "esim_provider", "is_primary", "sm_dp_address",
        "activation_code", "qr_code_image_base64"
    ]

    private static let packageKeys = [
        "status", "date_created_epoch", "window_activation_start_epoch", "window_activation_end_epoch",
        "voice_usage_remaining_seconds", "sms_usage_remaining_nums", "time_allowance_seconds",
        "time_allowance_days", "package_country_name", "package_country_code", "package_type_id",
        "date_expiry_epoch", "date_activated_epoch", "date_terminated_epoch", "data_allowance_bytes",
        "data_usage_bytes", "data_usage_remaining_bytes", "data_allowance_gigabytes", "status_message"
    ]

    private static let profileKeys = [
        "state", "last_operation_date", "activation_code", "reuse_remaining_count", "reuse_enabled",
        "cc_required", "release_date", "state_message", "last_operation_date_utc", "release_date_utc"
    ]

    private static let numericPackageKeys = [
        "date_created_epoch", "window_activation_start_epoch", "window_activation_end_epoch",
        "voice_usage_remaining_seconds", "sms_usage_remaining_nums", "time_allowance_seconds",
        "time_allowance_days", "package_type_id", "date_expiry_epoch", "date_activated_epoch",
        "date_terminated_epoch", "data_allowance_bytes", "data_usage_bytes", "data_usage_remaining_bytes",
        "data_allowance_gigabytes"
    ]

    private static let numericProfileKeys = ["last_operation_date", "reuse_remaining_count", "release_date"]

    private let response = """
    {"count":1,"next":null,"previous":null,"results":[{"iccid":"8910300000000000001",\
    "country":{"country_name":"Universal","country_code":"3A","country_flag":"","country_flag_css":"",\
    "country_name_slug":"","is_region":true},"order_uuid":"4cf03e26","android_sha":false,"archived":false,\
    "order_number":"8203","assigned_date":"2026-09-23T12:19:17.221563Z","package_details":[{\
    "package_id":"4c5c2204","status":"NOT_ACTIVE","date_created_epoch":1790165957000,\
    "window_activation_start_epoch":1790165957000,"window_activation_end_epoch":1797725957000,\
    "voice_usage_remaining_seconds":0,"sms_usage_remaining_nums":0,"time_allowance_seconds":1296000,\
    "time_allowance_days":15,"package_country_name":"South Africa","package_country_code":"ZA",\
    "package_type_id":656899,"date_expiry_epoch":1797725957000,"date_activated_epoch":0,\
    "date_terminated_epoch":0,"data_allowance_bytes":5368709120,"data_usage_bytes":0,\
    "data_usage_remaining_bytes":5368709120,"data_allowance_gigabytes":5,"status_message":"Not Active",\
    "apn":""}],"data_usage_remaining_bytes":5368709120,"data_usage_remaining_gigabytes":5.0,\
    "profile":{"imsi":"260012160557004","state":"RELEASED","last_operation_date":1795514637651,\
    "activation_code":"LPA:1$consumer.example$CODE","reuse_remaining_count":25,"reuse_enabled":true,\
    "profile_reuse_policy":{"reuse_type":"SAME_MID","max_count":"25"},"cc_required":false,\
    "release_date":1795514637663,"state_message":"eSIM Not Installed",\
    "last_operation_date_utc":"2026-11-24T10:03:57.651000Z","release_date_utc":"2026-11-24T10:03:57.663000Z"},\
    "esim_name":"My eSIM","auto_top_up":false,"is_universal":true,"esim_provider":"IMPERIUM",\
    "company":{"company_uuid":"f4101730","name":"Pre-paid"},"is_primary":true,\
    "sm_dp_address":"consumer.example","activation_code":"CODE","qr_code_image_base64":"QR"}]}
    """

    private enum Section {
        case esim, package, profile
    }

    private func decode(_ section: Section, _ change: (inout [String: Any]) -> Void) throws -> Esim {
        var root = try #require(JSONSerialization.jsonObject(with: Data(response.utf8)) as? [String: Any])
        var results = try #require(root["results"] as? [[String: Any]])
        var esim = results[0]
        switch section {
        case .esim:
            change(&esim)
        case .package:
            var packages = try #require(esim["package_details"] as? [[String: Any]])
            change(&packages[0])
            esim["package_details"] = packages
        case .profile:
            var profile = try #require(esim["profile"] as? [String: Any])
            change(&profile)
            esim["profile"] = profile
        }
        results[0] = esim
        root["results"] = results
        let data = try JSONSerialization.data(withJSONObject: root)
        let decoded = try JSONDecoder().decode(EsimsResponse.self, from: data)
        return try #require(decoded.esims.first)
    }

    @Test("A complete response keeps every value")
    func completeResponse() throws {
        let esim = try decode(.esim) { _ in }
        let package = try #require(esim.packageDetails?.first)
        let profile = try #require(esim.profile)

        #expect(esim.iccid == "8910300000000000001")
        #expect(esim.country?.countryName == "Universal")
        #expect(esim.orderUUID == "4cf03e26")
        #expect(esim.orderNumber == "8203")
        #expect(esim.assignedDate == "2026-09-23T12:19:17.221563Z")
        #expect(esim.dataUsageRemainingBytes == 5368709120)
        #expect(esim.dataUsageRemainingGigabytes == 5.0)
        #expect(esim.esimName == "My eSIM")
        #expect(esim.isUniversal)
        #expect(esim.isPrimary == true)
        #expect(esim.esimProvider == "IMPERIUM")
        #expect(esim.smDpAddress == "consumer.example")
        #expect(esim.activationCode == "CODE")
        #expect(esim.qrCodeImageBase64 == "QR")
        #expect(package.status == "NOT_ACTIVE")
        #expect(package.dateCreatedEpoch == 1790165957000)
        #expect(package.windowActivationEndEpoch == 1797725957000)
        #expect(package.timeAllowanceSeconds == 1296000)
        #expect(package.timeAllowanceDays == 15)
        #expect(package.packageCountryCode == "ZA")
        #expect(package.packageTypeID == 656899)
        #expect(package.dateExpiryEpoch == 1797725957000)
        #expect(package.dataAllowanceBytes == 5368709120)
        #expect(package.dataUsageRemainingBytes == 5368709120)
        #expect(package.dataAllowanceGigabytes == 5)
        #expect(package.dataUsedBytes == 0)
        #expect(package.statusMessage == "Not Active")
        #expect(profile.state == "RELEASED")
        #expect(profile.lastOperationDate == 1795514637651)
        #expect(profile.activationCode == "LPA:1$consumer.example$CODE")
        #expect(profile.reuseRemainingCount == 25)
        #expect(profile.reuseEnabled == true)
        #expect(profile.ccRequired == false)
        #expect(profile.releaseDate == 1795514637663)
        #expect(profile.stateMessage == "eSIM Not Installed")
        #expect(profile.releaseDateUTC == "2026-11-24T10:03:57.663000Z")
    }

    @Test("A null eSIM field does not fail the list", arguments: esimKeys)
    func nullEsimField(key: String) throws {
        let esim = try decode(.esim) { $0[key] = NSNull() }
        #expect(esim.iccid == "8910300000000000001")
    }

    @Test("A missing eSIM field does not fail the list", arguments: esimKeys)
    func missingEsimField(key: String) throws {
        let esim = try decode(.esim) { $0[key] = nil }
        #expect(esim.iccid == "8910300000000000001")
    }

    @Test("A null package field does not fail the list", arguments: packageKeys)
    func nullPackageField(key: String) throws {
        let esim = try decode(.package) { $0[key] = NSNull() }
        #expect(esim.packageDetails?.count == 1)
    }

    @Test("A missing package field does not fail the list", arguments: packageKeys)
    func missingPackageField(key: String) throws {
        let esim = try decode(.package) { $0[key] = nil }
        #expect(esim.packageDetails?.count == 1)
    }

    @Test("A decimal package number does not fail the list", arguments: numericPackageKeys)
    func decimalPackageField(key: String) throws {
        let esim = try decode(.package) { $0[key] = 2.5 }
        #expect(esim.packageDetails?.count == 1)
    }

    @Test("A null profile field does not fail the list", arguments: profileKeys)
    func nullProfileField(key: String) throws {
        let esim = try decode(.profile) { $0[key] = NSNull() }
        #expect(esim.profile != nil)
    }

    @Test("A missing profile field does not fail the list", arguments: profileKeys)
    func missingProfileField(key: String) throws {
        let esim = try decode(.profile) { $0[key] = nil }
        #expect(esim.profile != nil)
    }

    @Test("A decimal profile number does not fail the list", arguments: numericProfileKeys)
    func decimalProfileField(key: String) throws {
        let esim = try decode(.profile) { $0[key] = 2.5 }
        #expect(esim.profile != nil)
    }

    @Test("Missing package values are nil, and the rest of the package is kept")
    func missingPackageValues() throws {
        let esim = try decode(.package) { package in
            package["voice_usage_remaining_seconds"] = NSNull()
            package["sms_usage_remaining_nums"] = nil
            package["status_message"] = NSNull()
        }
        let package = try #require(esim.packageDetails?.first)

        #expect(package.voiceUsageRemainingSeconds == nil)
        #expect(package.smsUsageRemainingNums == nil)
        #expect(package.statusMessage == nil)
        #expect(package.dataAllowanceBytes == 5368709120)
    }

    @Test("Decimal numbers are cut to whole numbers")
    func decimalsAreTruncated() throws {
        let esim = try decode(.package) { package in
            package["data_allowance_gigabytes"] = 0.5
            package["time_allowance_days"] = 14.9
            package["data_usage_remaining_bytes"] = 536870912.0
        }
        let package = try #require(esim.packageDetails?.first)

        #expect(package.dataAllowanceGigabytes == 0)
        #expect(package.timeAllowanceDays == 14)
        #expect(package.dataUsageRemainingBytes == 536870912)
    }

    @Test("A missing balance is nil")
    func missingBalance() throws {
        let esim = try decode(.esim) { esim in
            esim["data_usage_remaining_bytes"] = nil
            esim["data_usage_remaining_gigabytes"] = nil
        }

        #expect(esim.dataUsageRemainingBytes == nil)
        #expect(esim.dataUsageRemainingGigabytes == nil)
    }

    @Test("An unlimited balance stays minus one")
    func unlimitedBalance() throws {
        let esim = try decode(.esim) { esim in
            esim["data_usage_remaining_bytes"] = -1
            esim["data_usage_remaining_gigabytes"] = -1
        }

        #expect(esim.hasUnlimitedPackage)
        #expect(esim.dataUsageRemainingBytes == -1)
    }

    @Test("Numbers sent as text are read as numbers")
    func numbersAsText() throws {
        let esim = try decode(.profile) { profile in
            profile["reuse_remaining_count"] = "25"
            profile["release_date"] = "1795514637663"
        }
        let profile = try #require(esim.profile)

        #expect(profile.reuseRemainingCount == 25)
        #expect(profile.releaseDate == 1795514637663)
    }

    @Test("A profile with no state still decodes")
    func profileWithoutState() throws {
        let esim = try decode(.profile) { profile in
            profile["state"] = nil
            profile["state_message"] = nil
        }
        let profile = try #require(esim.profile)

        #expect(profile.state == nil)
        #expect(profile.stateMessage == nil)
        #expect(profile.esimStatus == nil)
    }

    @Test("An installed, switched-off profile without a reuse count or release date decodes")
    func installedSwitchedOffProfile() throws {
        let esim = try decode(.profile) { profile in
            profile["state"] = "DISABLED"
            profile["state_message"] = "eSIM Installed but is off"
            profile["profile_reuse_policy"] = ["reuse_type": "SAME_EID_MID"]
            profile["imsi"] = nil
            profile["reuse_remaining_count"] = nil
            profile["release_date"] = nil
            profile["release_date_utc"] = nil
        }
        let profile = try #require(esim.profile)

        #expect(profile.state == "DISABLED")
        #expect(profile.stateMessage == "eSIM Installed but is off")
        #expect(profile.reuseEnabled == true)
        #expect(profile.reuseRemainingCount == nil)
        #expect(profile.releaseDate == nil)
        #expect(profile.releaseDateUTC == nil)
        #expect(profile.lastOperationDate == 1795514637651)
        #expect(esim.packageDetails?.count == 1)
    }

    @Test("An eSIM with no ICCID is still rejected")
    func missingIccid() {
        #expect(throws: (any Error).self) {
            _ = try decode(.esim) { $0["iccid"] = nil }
        }
    }
}
