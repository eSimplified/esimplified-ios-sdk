//
//  PackageResponse.swift
//  KnowRoaming
//
//  Created by Kieran on 2024/09/26.
//

import Foundation

// MARK: Package Response

public struct PackageResponse: Codable {
    public let count: Int
    public let next: String?
    public let previous: String?
    public let promoCode: PromoCodeResponse?
    public let packages: [Package]

    public init(count: Int = 0, next: String? = nil, previous: String? = nil, promoCode: PromoCodeResponse? = nil, packages: [Package]) {
        self.count = count
        self.next = next
        self.previous = previous
        self.promoCode = promoCode
        self.packages = packages
    }

    public init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        count = try container.decodeIfPresent(Int.self, forKey: .count) ?? 0
        next = try container.decodeIfPresent(String.self, forKey: .next)
        previous = try container.decodeIfPresent(String.self, forKey: .previous)
        promoCode = try container.decodeIfPresent(PromoCodeResponse.self, forKey: .promoCode)
        packages = try container.decode([Package].self, forKey: .packages)
    }

    enum CodingKeys: String, CodingKey {
        case count, next, previous
        case promoCode = "promo_code"
        case packages = "results"
    }
}

// MARK: Package Model

public struct Package: Codable, Hashable {
    public let name: String
    public let price: String?
    public let convertedPrice: Double?
    public let dataGB: String?
    public let country: Country?
    public let network: [String]?
    public let currency: String
    public let currencyObject: Currency?
    public let planType: String
    public let kycDisplay: String
    public let packageSlug: String
    public let validityDays: Int?
    public let validityDaysDisplay: String
    public let packageTypeID: Int
    public let bestConnectivity: String
    public let activationPolicy: String
    public let supportedCountries: [SupportedCountry]?
    public let nameAdditionalText: String
    public let discountLabel: String
    public let discountedPrice: String?
    public let discountPercentage: String?
    public let earnPercentage: Double?
    public let promoCode: PromoCodeResponse?
    public let dataCap: String?
    public let throttleSpeed: String?

    public var hasAddedPromoCode: Bool {
        discountedPrice != nil
    }

    public var formattedDataAndValidity: String {
        name.formattedPackageName
    }

    public var formattedData: String? {
        guard let dataGB else { return nil }
        return hasUnlimitedPackage ? "Unlimited" : "\((dataGB.dropLast(3))) GB"
    }

    public var hasUnlimitedPackage: Bool {
        dataGB == "-1.00"
    }

    enum CodingKeys: String, CodingKey {
        case name, price, country, network, currency
        case dataGB = "data_GB"
        case currencyObject = "currency_obj"
        case planType = "plan_type"
        case kycDisplay = "kyc_display"
        case packageSlug = "package_slug"
        case validityDays = "validity_days"
        case validityDaysDisplay = "validity_days_display"
        case packageTypeID = "package_type_id"
        case bestConnectivity = "best_connectivity"
        case activationPolicy = "activation_policy"
        case supportedCountries = "supported_countries"
        case nameAdditionalText = "name_additional_text"
        case convertedPrice = "converted_price"
        case discountLabel = "discount_label"
        case discountedPrice = "discounted_price"
        case discountPercentage = "discount_percentage"
        case promoCode = "promo_code"
        case dataCap = "data_cap"
        case throttleSpeed = "throttle_speed"
        case earnPercentage = "earn_percentage"
    }

    public init(
        name: String = "",
        price: String? = nil,
        convertedPrice: Double? = nil,
        dataGB: String? = nil,
        country: Country? = nil,
        network: [String]? = nil,
        currency: String = "",
        currencyObject: Currency? = nil,
        planType: String = "",
        kycDisplay: String = "",
        packageSlug: String = "",
        validityDays: Int? = nil,
        validityDaysDisplay: String = "",
        packageTypeID: Int,
        bestConnectivity: String = "",
        activationPolicy: String = "",
        supportedCountries: [SupportedCountry]? = nil,
        nameAdditionalText: String = "",
        discountLabel: String = "",
        discountedPrice: String? = nil,
        discountPercentage: String? = nil,
        earnPercentage: Double? = nil,
        promoCode: PromoCodeResponse? = nil,
        dataCap: String? = nil,
        throttleSpeed: String? = nil
    ) {
        self.name = name
        self.price = price
        self.convertedPrice = convertedPrice
        self.dataGB = dataGB
        self.country = country
        self.network = network
        self.currency = currency
        self.currencyObject = currencyObject
        self.planType = planType
        self.kycDisplay = kycDisplay
        self.packageSlug = packageSlug
        self.validityDays = validityDays
        self.validityDaysDisplay = validityDaysDisplay
        self.packageTypeID = packageTypeID
        self.bestConnectivity = bestConnectivity
        self.activationPolicy = activationPolicy
        self.supportedCountries = supportedCountries
        self.nameAdditionalText = nameAdditionalText
        self.discountLabel = discountLabel
        self.discountedPrice = discountedPrice
        self.discountPercentage = discountPercentage
        self.earnPercentage = earnPercentage
        self.promoCode = promoCode
        self.dataCap = dataCap
        self.throttleSpeed = throttleSpeed
    }

    public init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        name = try container.decodeIfPresent(String.self, forKey: .name) ?? ""
        price = try container.decodeIfPresent(String.self, forKey: .price)
        convertedPrice = try container.decodeIfPresent(Double.self, forKey: .convertedPrice)
        dataGB = try container.decodeIfPresent(String.self, forKey: .dataGB)
        network = try container.decodeIfPresent([String].self, forKey: .network)
        currency = try container.decodeIfPresent(String.self, forKey: .currency) ?? ""
        currencyObject = try container.decodeIfPresent(Currency.self, forKey: .currencyObject)
        planType = try container.decodeIfPresent(String.self, forKey: .planType) ?? ""
        kycDisplay = try container.decodeIfPresent(String.self, forKey: .kycDisplay) ?? ""
        packageSlug = try container.decodeIfPresent(String.self, forKey: .packageSlug) ?? ""
        validityDays = try container.decodeIfPresent(Int.self, forKey: .validityDays)
        validityDaysDisplay = try container.decodeIfPresent(String.self, forKey: .validityDaysDisplay) ?? ""
        packageTypeID = try container.decode(Int.self, forKey: .packageTypeID)
        bestConnectivity = try container.decodeIfPresent(String.self, forKey: .bestConnectivity) ?? ""
        activationPolicy = try container.decodeIfPresent(String.self, forKey: .activationPolicy) ?? ""
        supportedCountries = (try? container.decode([SupportedCountry].self, forKey: .supportedCountries)) ?? []
        nameAdditionalText = try container.decodeIfPresent(String.self, forKey: .nameAdditionalText) ?? ""
        discountLabel = try container.decodeIfPresent(String.self, forKey: .discountLabel) ?? ""
        discountPercentage = try container.decodeIfPresent(String.self, forKey: .discountPercentage)
        promoCode = try container.decodeIfPresent(PromoCodeResponse.self, forKey: .promoCode)
        dataCap = try container.decodeIfPresent(String.self, forKey: .dataCap)
        throttleSpeed = try container.decodeIfPresent(String.self, forKey: .throttleSpeed)
        earnPercentage = try container.decodeIfPresent(Double.self, forKey: .earnPercentage)

        if container.contains(.discountedPrice) {
            let rawValue = try container.decode(AnyCodable.self, forKey: .discountedPrice).value
            switch rawValue {
            case let string as String:
                discountedPrice = string
            case let double as Double:
                discountedPrice = String(double)
            case let int as Int:
                discountedPrice = String(int)
            default:
                discountedPrice = nil
            }
        } else {
            discountedPrice = nil
        }

        if let countryObject = try? container.decode(Country.self, forKey: .country) {
            country = countryObject
        } else if let countryName = try? container.decode(String.self, forKey: .country) {
            country = Country(countryName: countryName)
        } else {
            country = nil
        }
    }
}

// MARK: Currency Model

public struct Currency: Codable, Hashable {
    public let symbol: String
    public let iso: String

    public init(symbol: String = "", iso: String) {
        self.symbol = symbol
        self.iso = iso
    }

    public init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        symbol = try container.decodeIfPresent(String.self, forKey: .symbol) ?? ""
        iso = try container.decode(String.self, forKey: .iso)
    }
}

// MARK: Supported Country Model

public struct SupportedCountry: Codable, Hashable {
    public let countryName: String
    public let countryCode: String

    public init(countryName: String = "", countryCode: String) {
        self.countryName = countryName
        self.countryCode = countryCode
    }

    public init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        countryName = try container.decodeIfPresent(String.self, forKey: .countryName) ?? ""
        countryCode = try container.decode(String.self, forKey: .countryCode)
    }

    enum CodingKeys: String, CodingKey {
        case countryName = "country_name"
        case countryCode = "country_code"
    }
}

// Helper to decode Any type
private struct AnyCodable: Decodable {
    let value: Any

    init(from decoder: Decoder) throws {
        let container = try decoder.singleValueContainer()
        if let string = try? container.decode(String.self) {
            value = string
        } else if let double = try? container.decode(Double.self) {
            value = double
        } else if let int = try? container.decode(Int.self) {
            value = int
        } else {
            throw DecodingError.dataCorruptedError(
                in: container,
                debugDescription: "Cannot decode value as String, Double, or Int"
            )
        }
    }
}
