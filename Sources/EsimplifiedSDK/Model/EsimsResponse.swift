//
//  EsimsResponse.swift
//  KnowRoaming
//
//  Created by Kieran on 2025/03/06.
//

import Foundation

// MARK: Esim Response

public struct EsimsResponse: Codable {
    public let count: Int
    public let next: String?
    public let previous: String?
    public let esims: [Esim]

    public init(count: Int = 0, next: String? = nil, previous: String? = nil, esims: [Esim]) {
        self.count = count
        self.next = next
        self.previous = previous
        self.esims = esims
    }

    public init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        count = try container.decodeIfPresent(Int.self, forKey: .count) ?? 0
        next = try container.decodeIfPresent(String.self, forKey: .next)
        previous = try container.decodeIfPresent(String.self, forKey: .previous)
        esims = try container.decode([Esim].self, forKey: .esims)
    }

    enum CodingKeys: String, CodingKey {
        case count, next, previous
        case esims = "results"
    }
}

// MARK: Esim Model

public struct Esim: Codable, Identifiable, Hashable {
    public var id: String { iccid }
    public let iccid: String
    public let country: Country?
    public let orderUUID: String?
    public let androidSha: Bool
    public let archived: Bool
    public let orderNumber: String?
    public let assignedDate: String
    public var packageDetails: [PackageDetail]?
    public var dataUsageRemainingBytes: Int
    public var dataUsageRemainingGigabytes: Double
    public let dateActivatedEpoch: Int?
    public let dateExpiryEpoch: Int?
    public let daysLeftToExpiry: Int?
    public var profile: EsimProfile?
    public let esimName: String?
    public let autoTopUp: Bool
    public let isPrimary: Bool
    @DefaultFalse public var isUniversal: Bool

    public let smDpAddress: String?
    public let activationCode: String?
    public let qrCodeImageBase64: String?
    public let esimProvider: String?

    public init(iccid: String, country: Country? = nil, orderUUID: String? = nil, androidSha: Bool = false, archived: Bool = false, orderNumber: String? = nil, assignedDate: String = "", packageDetails: [PackageDetail]? = nil, dataUsageRemainingBytes: Int = 0, dataUsageRemainingGigabytes: Double = 0, dateActivatedEpoch: Int? = nil, dateExpiryEpoch: Int? = nil, daysLeftToExpiry: Int? = nil, profile: EsimProfile? = nil, esimName: String? = nil, autoTopUp: Bool = false, isPrimary: Bool = false, isUniversal: Bool = false, smDpAddress: String? = nil, activationCode: String? = nil, qrCodeImageBase64: String? = nil, esimProvider: String? = nil) {
        self.iccid = iccid
        self.country = country
        self.orderUUID = orderUUID
        self.androidSha = androidSha
        self.archived = archived
        self.orderNumber = orderNumber
        self.assignedDate = assignedDate
        self.packageDetails = packageDetails
        self.dataUsageRemainingBytes = dataUsageRemainingBytes
        self.dataUsageRemainingGigabytes = dataUsageRemainingGigabytes
        self.dateActivatedEpoch = dateActivatedEpoch
        self.dateExpiryEpoch = dateExpiryEpoch
        self.daysLeftToExpiry = daysLeftToExpiry
        self.profile = profile
        self.esimName = esimName
        self.autoTopUp = autoTopUp
        self.isPrimary = isPrimary
        self.isUniversal = isUniversal
        self.smDpAddress = smDpAddress
        self.activationCode = activationCode
        self.qrCodeImageBase64 = qrCodeImageBase64
        self.esimProvider = esimProvider
    }

    public init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        iccid = try container.decode(String.self, forKey: .iccid)
        country = try container.decodeIfPresent(Country.self, forKey: .country)
        orderUUID = try container.decodeIfPresent(String.self, forKey: .orderUUID)
        androidSha = try container.decodeIfPresent(Bool.self, forKey: .androidSha) ?? false
        archived = try container.decodeIfPresent(Bool.self, forKey: .archived) ?? false
        orderNumber = try container.decodeIfPresent(String.self, forKey: .orderNumber)
        assignedDate = try container.decodeIfPresent(String.self, forKey: .assignedDate) ?? ""
        packageDetails = try container.decodeIfPresent([PackageDetail].self, forKey: .packageDetails)
        dataUsageRemainingBytes = try container.decodeIfPresent(Int.self, forKey: .dataUsageRemainingBytes) ?? 0
        dataUsageRemainingGigabytes = try container.decodeIfPresent(Double.self, forKey: .dataUsageRemainingGigabytes) ?? 0
        dateActivatedEpoch = try container.decodeIfPresent(Int.self, forKey: .dateActivatedEpoch)
        dateExpiryEpoch = try container.decodeIfPresent(Int.self, forKey: .dateExpiryEpoch)
        daysLeftToExpiry = try container.decodeIfPresent(Int.self, forKey: .daysLeftToExpiry)
        profile = try container.decodeIfPresent(EsimProfile.self, forKey: .profile)
        esimName = try container.decodeIfPresent(String.self, forKey: .esimName)
        autoTopUp = try container.decodeIfPresent(Bool.self, forKey: .autoTopUp) ?? false
        isPrimary = try container.decodeIfPresent(Bool.self, forKey: .isPrimary) ?? false
        _isUniversal = DefaultFalse(wrappedValue: try container.decodeIfPresent(Bool.self, forKey: .isUniversal) ?? false)
        smDpAddress = try container.decodeIfPresent(String.self, forKey: .smDpAddress)
        activationCode = try container.decodeIfPresent(String.self, forKey: .activationCode)
        qrCodeImageBase64 = try container.decodeIfPresent(String.self, forKey: .qrCodeImageBase64)
        esimProvider = try container.decodeIfPresent(String.self, forKey: .esimProvider)
    }

    public var canInstallDirectly: Bool {
        guard let smDpAddress, let activationCode else { return false }
        return !smDpAddress.isEmpty && !activationCode.isEmpty
    }

    public var hasUnlimitedPackage: Bool {
        dataUsageRemainingGigabytes == -1
    }

    enum CodingKeys: String, CodingKey {
        case iccid, country, archived, profile
        case orderUUID = "order_uuid"
        case androidSha = "android_sha"
        case orderNumber = "order_number"
        case assignedDate = "assigned_date"
        case packageDetails = "package_details"
        case dataUsageRemainingBytes = "data_usage_remaining_bytes"
        case dataUsageRemainingGigabytes = "data_usage_remaining_gigabytes"
        case dateActivatedEpoch = "date_activated_epoch"
        case dateExpiryEpoch = "date_expiry_epoch"
        case daysLeftToExpiry = "days_left_to_expiry"
        case esimName = "esim_name"
        case autoTopUp = "auto_top_up"
        case isPrimary = "is_primary"
        case isUniversal = "is_universal"
        case smDpAddress = "sm_dp_address"
        case activationCode = "activation_code"
        case qrCodeImageBase64 = "qr_code_image_base64"
        case esimProvider = "esim_provider"
    }
}

// MARK: Package Detail Model

public struct PackageDetail: Codable, Identifiable, Hashable {
    public var id = UUID()
    public let status: String
    public let dateCreatedEpoch: Int?
    public let windowActivationStartEpoch: Int
    public let windowActivationEndEpoch: Int
    public let voiceUsageRemainingSeconds: Int
    public let smsUsageRemainingNums: Int
    public let timeAllowanceSeconds: Int
    public let timeAllowanceDays: Int
    public let packageCountryName: String?
    public let packageCountryCode: String?
    public let packageTypeID: Int?
    public let dateExpiryEpoch: Int?
    public let dateTerminatedEpoch: Int?
    public let dateActivatedEpoch: Int?
    public let dataAllowanceBytes: Int
    public let dataUsageRemainingBytes: Int
    public let dataAllowanceGigabytes: Int
    public var dataUsedBytes: Int?
    public let statusMessage: String

    public init(status: String = "", dateCreatedEpoch: Int? = nil, windowActivationStartEpoch: Int = 0, windowActivationEndEpoch: Int = 0, voiceUsageRemainingSeconds: Int = 0, smsUsageRemainingNums: Int = 0, timeAllowanceSeconds: Int = 0, timeAllowanceDays: Int = 0, packageCountryName: String? = nil, packageCountryCode: String? = nil, packageTypeID: Int? = nil, dateExpiryEpoch: Int? = nil, dateTerminatedEpoch: Int? = nil, dateActivatedEpoch: Int? = nil, dataAllowanceBytes: Int = 0, dataUsageRemainingBytes: Int = 0, dataAllowanceGigabytes: Int = 0, dataUsedBytes: Int? = nil, statusMessage: String = "") {
        self.status = status
        self.dateCreatedEpoch = dateCreatedEpoch
        self.windowActivationStartEpoch = windowActivationStartEpoch
        self.windowActivationEndEpoch = windowActivationEndEpoch
        self.voiceUsageRemainingSeconds = voiceUsageRemainingSeconds
        self.smsUsageRemainingNums = smsUsageRemainingNums
        self.timeAllowanceSeconds = timeAllowanceSeconds
        self.timeAllowanceDays = timeAllowanceDays
        self.packageCountryName = packageCountryName
        self.packageCountryCode = packageCountryCode
        self.packageTypeID = packageTypeID
        self.dateExpiryEpoch = dateExpiryEpoch
        self.dateTerminatedEpoch = dateTerminatedEpoch
        self.dateActivatedEpoch = dateActivatedEpoch
        self.dataAllowanceBytes = dataAllowanceBytes
        self.dataUsageRemainingBytes = dataUsageRemainingBytes
        self.dataAllowanceGigabytes = dataAllowanceGigabytes
        self.dataUsedBytes = dataUsedBytes
        self.statusMessage = statusMessage
    }

    public init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        status = try container.decodeIfPresent(String.self, forKey: .status) ?? ""
        dateCreatedEpoch = try container.decodeIfPresent(Int.self, forKey: .dateCreatedEpoch)
        windowActivationStartEpoch = try container.decodeIfPresent(Int.self, forKey: .windowActivationStartEpoch) ?? 0
        windowActivationEndEpoch = try container.decodeIfPresent(Int.self, forKey: .windowActivationEndEpoch) ?? 0
        voiceUsageRemainingSeconds = try container.decodeIfPresent(Int.self, forKey: .voiceUsageRemainingSeconds) ?? 0
        smsUsageRemainingNums = try container.decodeIfPresent(Int.self, forKey: .smsUsageRemainingNums) ?? 0
        timeAllowanceSeconds = try container.decodeIfPresent(Int.self, forKey: .timeAllowanceSeconds) ?? 0
        timeAllowanceDays = try container.decodeIfPresent(Int.self, forKey: .timeAllowanceDays) ?? 0
        packageCountryName = try container.decodeIfPresent(String.self, forKey: .packageCountryName)
        packageCountryCode = try container.decodeIfPresent(String.self, forKey: .packageCountryCode)
        packageTypeID = try container.decodeIfPresent(Int.self, forKey: .packageTypeID)
        dateExpiryEpoch = try container.decodeIfPresent(Int.self, forKey: .dateExpiryEpoch)
        dateTerminatedEpoch = try container.decodeIfPresent(Int.self, forKey: .dateTerminatedEpoch)
        dateActivatedEpoch = try container.decodeIfPresent(Int.self, forKey: .dateActivatedEpoch)
        dataAllowanceBytes = try container.decodeIfPresent(Int.self, forKey: .dataAllowanceBytes) ?? 0
        dataUsageRemainingBytes = try container.decodeIfPresent(Int.self, forKey: .dataUsageRemainingBytes) ?? 0
        dataAllowanceGigabytes = try container.decodeIfPresent(Int.self, forKey: .dataAllowanceGigabytes) ?? 0
        dataUsedBytes = try container.decodeIfPresent(Int.self, forKey: .dataUsedBytes)
        statusMessage = try container.decodeIfPresent(String.self, forKey: .statusMessage) ?? ""
    }

    public var dataUsageRemainingGigabytes: Int {
        dataUsageRemainingBytes / 1073741824
    }

    public var dataUsedGigabytes: Int {
        guard let dataUsedBytes else { return 0 }
            return dataUsedBytes / 1073741824
    }

    public var hasUnlimitedPackage: Bool {
        dataAllowanceGigabytes == -1 || dataUsageRemainingGigabytes == -1
    }

    public var displayStatus: String {
        switch status {
        case "ACTIVE":
            return "Package Activated"
        case "TERMINATED":
            return "Package Expired"
        case "NOT_ACTIVE":
            return "Package Ready"
        default:
            return status
        }
    }

    public var showActivated: Bool {
        status == "ACTIVE"
    }

    public var showExpires: Bool {
        status == "ACTIVE" || status == "TERMINATED"
    }

    public var showExpiredLabel: Bool {
        status == "TERMINATED"
    }

    public var showDataRemaining: Bool {
        status == "ACTIVE" && !hasUnlimitedPackage
    }

    public var showDataUsed: Bool {
        status == "ACTIVE"
    }

    public var showActivationWindowEnds: Bool {
        status == "NOT_ACTIVE"
    }

    enum CodingKeys: String, CodingKey {
        case status
        case dateCreatedEpoch = "date_created_epoch"
        case windowActivationStartEpoch = "window_activation_start_epoch"
        case windowActivationEndEpoch = "window_activation_end_epoch"
        case voiceUsageRemainingSeconds = "voice_usage_remaining_seconds"
        case smsUsageRemainingNums = "sms_usage_remaining_nums"
        case timeAllowanceSeconds = "time_allowance_seconds"
        case timeAllowanceDays = "time_allowance_days"
        case packageCountryName = "package_country_name"
        case packageCountryCode = "package_country_code"
        case packageTypeID = "package_type_id"
        case dateExpiryEpoch = "date_expiry_epoch"
        case dateTerminatedEpoch = "date_terminated_epoch"
        case dateActivatedEpoch = "date_activated_epoch"
        case dataAllowanceBytes = "data_allowance_bytes"
        case dataUsageRemainingBytes = "data_usage_remaining_bytes"
        case dataAllowanceGigabytes = "data_allowance_gigabytes"
        case dataUsedBytes = "data_usage_bytes"
        case statusMessage = "status_message"

    }
}

// MARK: Esim Profile Model

public struct EsimProfile: Codable, Hashable {
    public let state: String?
    public let lastOperationDate: Int?
    public let activationCode: String?
    public let reuseRemainingCount: Int?
    public let reuseEnabled: Bool?
    public let ccRequired: Bool?
    public let releaseDate: Int?
    public let stateMessage: String?
    public let lastOperationDateUTC: String?
    public let releaseDateUTC: String?

    public init(state: String? = nil, lastOperationDate: Int? = nil, activationCode: String? = nil, reuseRemainingCount: Int? = nil, reuseEnabled: Bool? = nil, ccRequired: Bool? = nil, releaseDate: Int? = nil, stateMessage: String? = nil, lastOperationDateUTC: String? = nil, releaseDateUTC: String? = nil) {
        self.state = state
        self.lastOperationDate = lastOperationDate
        self.activationCode = activationCode
        self.reuseRemainingCount = reuseRemainingCount
        self.reuseEnabled = reuseEnabled
        self.ccRequired = ccRequired
        self.releaseDate = releaseDate
        self.stateMessage = stateMessage
        self.lastOperationDateUTC = lastOperationDateUTC
        self.releaseDateUTC = releaseDateUTC
    }

    public init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        state = try container.decodeIfPresent(String.self, forKey: .state)
        lastOperationDate = try container.decodeIfPresent(Int.self, forKey: .lastOperationDate)
        activationCode = try container.decodeIfPresent(String.self, forKey: .activationCode)
        reuseRemainingCount = try container.decodeIfPresent(Int.self, forKey: .reuseRemainingCount)
        reuseEnabled = try container.decodeIfPresent(Bool.self, forKey: .reuseEnabled)
        ccRequired = try container.decodeIfPresent(Bool.self, forKey: .ccRequired)
        releaseDate = try container.decodeIfPresent(Int.self, forKey: .releaseDate)
        stateMessage = try container.decodeIfPresent(String.self, forKey: .stateMessage)
        lastOperationDateUTC = try container.decodeIfPresent(String.self, forKey: .lastOperationDateUTC)
        releaseDateUTC = try container.decodeIfPresent(String.self, forKey: .releaseDateUTC)
    }

    public var esimStatus: EsimStatus? {
        state.map { EsimStatus(rawValue: $0) ?? .enabled }
    }

    enum CodingKeys: String, CodingKey {
        case state
        case lastOperationDate = "last_operation_date"
        case activationCode = "activation_code"
        case reuseRemainingCount = "reuse_remaining_count"
        case reuseEnabled = "reuse_enabled"
        case ccRequired = "cc_required"
        case releaseDate = "release_date"
        case stateMessage = "state_message"
        case lastOperationDateUTC = "last_operation_date_utc"
        case releaseDateUTC = "release_date_utc"
    }
}

// MARK: Esim Status Enum

public enum EsimStatus: String {
    case enabled = "ENABLED"
    case installed = "INSTALLED"
    case downloaded = "DOWNLOADED"
    case released = "RELEASED"
    case disabled = "DISABLED"
    case error = "ERROR"
    case deleted = "DELETED"
}
