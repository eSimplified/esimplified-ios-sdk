# eSIMplified iOS SDK

[![CI](https://github.com/eSimplified/esimplified-ios-sdk/actions/workflows/ci.yml/badge.svg)](https://github.com/eSimplified/esimplified-ios-sdk/actions/workflows/ci.yml)
[![Latest Release](https://img.shields.io/github/v/release/eSimplified/esimplified-ios-sdk)](https://github.com/eSimplified/esimplified-ios-sdk/releases/latest)
[![Swift Versions](https://img.shields.io/endpoint?url=https%3A%2F%2Fswiftpackageindex.com%2Fapi%2Fpackages%2FeSimplified%2Fesimplified-ios-sdk%2Fbadge%3Ftype%3Dswift-versions)](https://swiftpackageindex.com/eSimplified/esimplified-ios-sdk)
[![Platforms](https://img.shields.io/endpoint?url=https%3A%2F%2Fswiftpackageindex.com%2Fapi%2Fpackages%2FeSimplified%2Fesimplified-ios-sdk%2Fbadge%3Ftype%3Dplatforms)](https://swiftpackageindex.com/eSimplified/esimplified-ios-sdk)
[![License](https://img.shields.io/badge/license-Proprietary-blue)](LICENSE)

Swift SDK for integrating the eSIMplified eSIM platform into iOS applications. Provides typed repository interfaces for authentication, eSIM management, package browsing, orders, payments, and more. All networking, authentication, and token management are handled internally — consuming apps interact only with clean Swift protocol interfaces.

**Package:** `https://github.com/eSimplified/esimplified-ios-sdk.git`

## Requirements

- iOS 16.0+ / macOS 13.0+
- Swift 5.9+
- Xcode 16+

## Prerequisites

To use the SDK you need credentials issued by eSimplified:

- **`clientName`** — your registered brand identifier (used to build your API base URL)
- **`clientId`** — your OAuth2 client ID
- **`clientSecret`** — your OAuth2 client secret
- **`awsWafToken`** — your AWS WAF validation token

Contact eSimplified to obtain these before integrating. See [Support](#support) below.

## Installation

> What changed between versions: **[Releases](https://github.com/eSimplified/esimplified-ios-sdk/releases)**.
>
> Upgrading from 3.x? **[MIGRATION.md](MIGRATION.md)** lists every change you have to make for 4.0.0.
>
> Integrating for the first time? **[SDK_API_REFERENCE.md](SDK_API_REFERENCE.md)** walks through setup and documents every method and model in one place.
>
> Prefer slides? **[Integration guide (PDF)](docs/eSimplified-iOS-SDK-integration-guide.pdf)** shows the same journey step by step, from install to a working eSIM store, and ends with a list of every repository.
>
> The documentation for each released version, as PDFs you can download: **[docs/releases](docs/releases/README.md)**.


Add via Swift Package Manager in Xcode:

1. **File → Add Package Dependencies**
2. Enter: `https://github.com/eSimplified/esimplified-ios-sdk.git`
3. Select version rule: **Up to Next Major Version** from `4.0.0`

This resolves to the newest 4.x release, so the instructions never go stale. The badge above links to the release you will get.

Or add to your `Package.swift`:

```swift
dependencies: [
    .package(url: "https://github.com/eSimplified/esimplified-ios-sdk.git", from: "4.0.0")
]
```

## Versioning

Releases follow semantic versioning, and the Xcode rule above takes everything below the next major automatically.

| Change | Example | What you do |
|---|---|---|
| A fix | `1.6.0` → `1.6.1` | nothing |
| Something added | `1.6.0` → `1.7.0` | nothing |
| Something you call changed or went away | `1.6.0` → `2.0.0` | update your code, then raise the version rule |

Anything below the next major will not break code that calls the SDK. If you implement one of the repository protocols yourself, usually to mock it in tests, a minor release can add a requirement you have to satisfy; those are always listed under Breaking changes in the [release notes](https://github.com/eSimplified/esimplified-ios-sdk/releases).

## Quick Start

### 1. Initialize the SDK

Call this once at app launch (e.g. in your `App.init()`).

> ⚠️ **Do not ship `clientId`, `clientSecret`, or `awsWafToken` as string literals in your app code.** They're trivially extractable from a shipped IPA. Fetch them at runtime from a server-controlled source — Firebase Remote Config is the recommended pattern, so you can rotate credentials without publishing a new app version.

```swift
import EsimplifiedSDK
import FirebaseRemoteConfig

// Fetch credentials from Firebase Remote Config at launch
let remoteConfig = RemoteConfig.remoteConfig()
_ = try? await remoteConfig.fetchAndActivate()

let sdk = EsimplifiedSdk.initialize(
    config: SdkConfig(
        environment: .production,                                       // .production, .staging or .testing
        clientName: "your-brand",                                       // issued by eSimplified
        clientId: remoteConfig["client_id"].stringValue,                // OAuth2 client ID
        clientSecret: remoteConfig["client_secret"].stringValue,        // OAuth2 client secret
        awsWafToken: remoteConfig["x_auth_validation"].stringValue,     // AWS WAF validation token
        enableLogging: false                                            // never enable in production
    )
)
```

That's it — sessions are persisted to the iOS Keychain by default and survive app launches and restarts. To customise persistence (e.g. swap to a different storage backend), supply a custom [`StorageProvider`](#custom-storage-provider) or [`SessionProvider`](#custom-session-provider).

If you can't use Remote Config, fetch from your own backend at launch. Avoid persisting these values long-term on device.

### 2. Use repositories

```swift
// Fetch countries (unauthenticated)
let countries = try await sdk.countriesRepository.fetchAllCountries()

// Fetch packages for a country (unauthenticated)
let response = try await sdk.packagesRepository.fetchPackagesForCountry(
    countryCode: "US",
    countryNameSlug: "united-states"
)

// Login
let session = try await sdk.authRepository.login(
    email: "user@example.com",
    password: "password"
)

// Fetch orders (authenticated)
let orders = try await sdk.ordersRepository.fetchOrders(withLoyaltyPoints: false)
```

## Common Recipe — Buy an eSIM

End-to-end flow for purchasing an eSIM package:

```swift
// 1. Browse destinations
let countries = try await sdk.countriesRepository.fetchAllCountries()

// 2. Show packages for selected country
let response = try await sdk.packagesRepository.fetchPackagesForCountry(
    countryCode: "US",
    countryNameSlug: "united-states"
)
let packages = response.packages

// 3. Authenticate the customer
_ = try await sdk.authRepository.login(email: email, password: password)

// 4. Create a Stripe payment intent
let payment = try await sdk.paymentsRepository.fetchPayment(
    transactionType: .buy,
    packageTypeId: packages.first!.packageTypeID,
    iccid: nil,
    autoTopUp: false,
    savePaymentDetail: true,
    loyaltyPointsAmount: nil
)
// payment.uri → Stripe client secret. Confirm via Stripe SDK in your app.

// 5. Once Stripe confirms, fetch the order to get the eSIM QR code
let order = try await sdk.ordersRepository.fetchOrder(orderUUID: payment.orderID!)
// order.qrCode → string to render as QR
// order.activationCode → manual activation code
// Both are optional and absent until the order leaves "pending" — see SDK_API_REFERENCE.md

// 6. Confirm conversion tracking
try await sdk.ordersRepository.trackedOrder(orderUUID: payment.orderID!)
```

### Pay with SmartPay (hosted checkout)

Start the payment with a `redirectUrl` (`https` on the tenant website host, 50 characters or fewer), open `payment.uri` in `ASWebAuthenticationSession` or another secure system browser, keep `payment.orderID`, then wait for the order to settle.

```swift
let payment = try await sdk.paymentsRepository.startSmartPayPayment(
    transactionType: .buy,
    packageTypeId: packages.first!.packageTypeID,
    iccid: nil,
    loyaltyPointsAmount: nil,
    redirectUrl: "https://your-tenant-host.example/checkout/return"
)

switch await sdk.ordersRepository.awaitSettlement(orderUUID: payment.orderID!) {
case .fulfilled(let order): print(order.qrCode ?? "")
case .failed(let order): print(order?.paymentStatus as Any)
case .pending: break
}
```

`awaitSettlement` checks the order's status roughly every 3 seconds for about 2 minutes and returns `.pending` if it is still unsettled, so check it again later. The eSIM list is cached for 24 hours and a purchase or top-up does not refresh it, so once the order has settled read it with `fetchEsims(archivedEsims: false, forceRefresh: true)`.

- `.fulfilled(order)`: `isFulfilled` is true, meaning the iccid is present and not empty and `payment_status` (or `order_status` when `payment_status` is missing or blank) is `success`.
- `.failed(order)`: `payment_status` or `order_status` is `failed`, `cancelled`, `canceled`, `declined` or `expired`. `order` is optional: it is `nil` when the failed order cannot be read as a full `OrderDetail`.
- `.pending`: polling stopped without a settled answer. The order may still be pending, or every status check may have failed, or the task was cancelled, so treat it as unknown rather than as unpaid and check the order again later.

## SDK Structure

```
Sources/EsimplifiedSDK/
├── EsimplifiedSdk.swift              # SDK entry point (initialize + access repositories)
├── SdkConfig.swift                    # Configuration struct
├── Model/                             # Public domain models + response types
├── Repository/                        # Public protocol interfaces
│   └── Implementation/                # Internal concrete implementations
├── Network/                           # Internal — URLSession client, endpoints, error types
│   ├── HTTPClient.swift
│   ├── HTTPMethod.swift
│   ├── Endpoints.swift
│   ├── NetworkLogger.swift
│   └── SdkCache.swift
└── Auth/                              # Public protocols + internal defaults
    ├── SessionProvider.swift           # Public protocol
    ├── StorageProvider.swift           # Public protocol
    ├── TokenRefresher.swift            # Public protocol for the optional token hook
    ├── AuthState.swift                 # Public enum
    ├── DefaultSessionProvider.swift    # Internal default
    └── DefaultStorageProvider.swift    # Internal default
```

## SdkConfig

```swift
SdkConfig(
    environment: SdkEnvironment,       // .staging, .testing or .production
    clientName: String,                 // Used to construct base URL
    apiVersion: String,                 // API version path segment (default: "v2")
    clientId: String,                   // OAuth2 client ID
    clientSecret: String,              // OAuth2 client secret
    awsWafToken: String,               // AWS WAF validation token (default: "")
    enableLogging: Bool,               // Enable request/response logging (default: false)
    enableCaching: Bool,               // Enable response caching (default: true)
    customHeadersProvider: (() async -> [String: String])?  // Dynamic headers (default: nil)
)
```

Printing an `SdkConfig`, `RefreshedTokens`, `AuthState`, `SignInCustomerResponse`, or a request or payment value that carries a password, token or key shows `***REDACTED***` in place of the secret, so one of them ending up in your own logs leaks nothing. With `enableLogging` on, the SDK's request log redacts the same values in headers, bodies and URLs.

**Base URL construction:**
- Staging: `https://{clientName}.stage.esimplified.io`
- Testing: `https://{clientName}.test.esimplified.io`
- Production: `https://{clientName}.live.esimplified.io`

## All Models

> Full field-by-field reference with JSON keys: **[SDK_API_REFERENCE.md](SDK_API_REFERENCE.md)**. The table below is a summary.


Every model is a `Codable` struct in `EsimplifiedSDK`.

| Model | Description |
|---|---|
| `User` | Customer profile (email, name, phone and whether it is verified, referral code, language/currency, the eight `receive_*` notification flags, loyalty provider). Decodes `unique_referral_code` as an alias for `referral_code` |
| `LoyaltyProvider` | Enum: kreds, mokafaa |
| `SignInCustomerResponse` | Login response (access token, refresh token, expiry, user, and `newUser` when a provider sign-in created the account) |
| `RegisterCustomerRequest` | Registration request (name, email, phone, password, marketing opt-in) |
| `RegisterCustomerResponse` | Registration result (success, email, referral code) |
| `UpdateCustomerRequest` | Profile update request (name, email, phone, password) |
| `UpdateCustomerResponse` | Profile update result (updated flag, customer) |
| `UpdateCustomerPreferencesRequest` | Preference update (language, currency) |
| `ForgotPasswordResponse` | Forgot password result (email, detail, customer ID) |
| `ChangePasswordResponse` | Password change/reset result |
| `VerifyEmailResponse` | Email verification result (email, verified flag) |
| `DeleteAccountResponse` | Account deletion result |
| `Country` | Destination country (name, code, flag, slug, region, pricing) |
| `CountryResponse` | Paginated country list response |
| `Currency` | Currency with symbol and ISO code |
| `SupportedCountry` | Minimal country reference (name + code) within a package |
| `Package` | eSIM data plan (name, price, data, validity, networks, discounts) |
| `PackageResponse` | Paginated package list with optional promo code |
| `CheckStockResponse` | Stock availability check result |
| `Esim` | Full eSIM assigned to a customer (ICCID, packages, balance, settings) |
| `EsimsResponse` | Paginated eSIM list response |
| `EsimProfile` | eSIM profile state from SM-DP+ platform |
| `PackageDetail` | Detailed package info with activation status and expiry |
| `Order` | Order summary (number, UUID, pricing, eSIM, payment method, loyalty) |
| `OrderDetail` | Full order with QR code, activation code, SM-DP+ address, package |
| `OrderSettlement` | Enum returned by `awaitSettlement`: fulfilled(OrderDetail), failed(OrderDetail?), pending(OrderDetail?) |
| `OrdersResponse` | Paginated order list response |
| `EsimInfo` | Basic eSIM metadata (ICCID, matching ID, SM-DP+ address) |
| `PurchaseCountry` | Country info on an order (ISO, name, flag, region) |
| `PaymentData` | Payment intent result (URI, order ID, ephemeral key, publishable key) |
| `PaymentResponse` | Payment response wrapper |
| `PaymentRequest` | Payment intent creation payload |
| `PaymentMethodSetupIntent` | Stripe setup intent for adding a card (client secret, customer ID, publishable key) |
| `PaymentMethodVerificationRequest` | Card verification payload (payment method ID, discount code) |
| `DeletePaymentMethodResponse` | Confirmation that a saved card was removed (detail message) |
| `PaymentMethod` | Enum: stripeIntent, stripeCheckout, smartpay, agentPayment, complimentary, voucher, splitPayment, paidWithPoints |
| `SavedPaymentMethod` | A saved card (payment method ID, brand, last 4 digits, expiry) |
| `TransactionType` | Enum: buy, topUp |
| `CustomerEmail` | Email-only payload for payment requests |
| `PromoCodeResponse` | Promo code result (valid, code, discount percentage, product type) |
| `KredsLoyaltyBalanceResponse` | Loyalty balance (total points + detail) |
| `LoyaltyPointsDetail` | Points detail (amount, currency, local currency, original USD) |
| `KredsQuoteResponse` | Kreds discount quote (pricing, points, notices) |
| `KredsQuoteRequest` | Quote request (package type ID, points amount) |
| `MokafaaOtpPurpose` | Enum: enrollment, checkout |
| `MokafaaOtpStatus` | Enum: confirmed, reversed, failed |
| `MokafaaOtpInitiateRequest` | Mokafaa OTP initiation request (purpose, platform) |
| `MokafaaOtpInitiateResponse` | Mokafaa OTP initiation result (session ID, expiry, masked phone) |
| `MokafaaOtpValidateRequest` | Mokafaa OTP validation request (session ID, OTP, optional points) |
| `MokafaaOtpValidateResponse` | Mokafaa OTP validation result (status, points redeemed, points balance) |
| `NotificationSettings` | Notification preference (type + enabled flag) |
| `VisaRewardResponse` | Visa rewards iframe URL and token |
| `VisaValidateResponse` | Visa reward eligibility (used count, reward type, remaining) |
| `RedeemVisaResponse` | Visa reward redemption result (redeemed, redirect URL) |
| `VoucherRedeemRequest` | Voucher code redemption request |
| `VoucherRedeemResponse` | Voucher redemption result (redeemed, redirect URL) |
| `GiftCardPreviewRequest` / `GiftCardPreviewResponse` / `GiftCardPackage` | Gift-card PIN preview: the request and the package the PIN unlocks |
| `GiftCardRedeemRequest` / `GiftCardRedeemResponse` | Gift-card redemption: the claim body and its 200 (redeemed, order) or 201 (awaiting email verification) result |
| `StoreReviewResponse` | App store rating data (reviews, stats, average rating) |
| `UserLocationResponse` | User's detected location (country, city, coordinates) |
| `LocationDetails` | Location detail (country, country code, city, lat, lon, timezone) |
| `RestrictedCountry` | Country with purchase restrictions (code, type, restricted for) |
| `ApiErrorResponse` | API error response (error, detail, code) — used for non-auth endpoints |
| `PhoneOtpChannel` / `PhoneOtpSendRequest` / `PhoneOtpSendResponse` / `PhoneOtpVerifyResponse` | Phone verification: the channel (`sms`, `whatsapp`), the send call and the two responses |
| `ServerErrorResponse` | OAuth2 error response (error, error_description) — used for auth endpoint |
| `TrackedOrderResponse` | Order tracking result (conversion tracked) |
| `UpdateEsimResponse` | eSIM update result (message) |
| `OrdersPage` | One page of orders (orders, total count, next offset) |
| `DestinationFaqResponse` | Destination FAQ payload (slug, name, language, faqs) |
| `Faq` | A single FAQ (question, answer) |
| `ThemePage` | Page theme from `/theme/?url=` (url path, featured image, colour) |
| `ThemeDestination` | Destination theme from `/theme/?url=` (image, gallery, country code) |
| `ThemeImage` | Themed image (url, accent colour) |
| `Localization` | Supported currencies and languages from `/localization/` (default currency, currencies, default language, languages) |
| `SupportedCurrency` | A currency the brand supports (code, name, symbol) |
| `SupportedLanguage` | A language the brand supports (code, name) |
| `LocalizationInclude` | Enum: currencies, languages |
| `ContentDocument` | Ready-to-render document from `/terms/`, `/privacy/` or `/faqs/` (language, id, title, description, updatedAt, blocks, children) |
| `ContentNode` | Section, category or article within a document (id, title, description, updatedAt, blocks, children) |
| `ContentBlock` | Enum: heading(String), paragraph(String), list(ContentList), unknown |
| `ContentList` | Ordered or bulleted list (ordered, marker, items) |
| `ContentListMarker` | Enum: decimal, alpha, bullet (unknown markers decode as bullet) |
| `ContentListItem` | List entry (text, nested items, nested ordered/marker when items are present) |

## All Repository Methods

> Every signature including overloads: **[SDK_API_REFERENCE.md](SDK_API_REFERENCE.md)**.


All repositories are accessed as properties on the `EsimplifiedSdk` instance.

### AuthRepository

Authentication, registration, password management, and profile operations.

| Method | Signature | Description |
|---|---|---|
| `login` | `func login(email: String, password: String) async throws -> SignInCustomerResponse` | Authenticate with email/password |
| `loginWithProvider` | `func loginWithProvider(firstName: String, lastName: String, fullName: String, email: String, provider: AuthProvider, providerAccountId: String, idToken: String) async throws -> SignInCustomerResponse` | Authenticate via Apple/Google Sign-In |
| `register` | `func register(request: RegisterCustomerRequest) async throws -> RegisterCustomerResponse` | Create a new customer account |
| `forgotPassword` | `func forgotPassword(email: String) async throws -> ForgotPasswordResponse` | Request a password reset email |
| `changePassword` | `func changePassword(email: String, currentPassword: String, newPassword: String) async throws -> ChangePasswordResponse` | Change password for authenticated user |
| `resetPassword` | `func resetPassword(email: String, token: String, newPassword: String) async throws -> ChangePasswordResponse` | Reset password using email token |
| `verifyEmail` | `func verifyEmail(email: String?, token: String?, code: String?, orderUUID: String?) async throws -> VerifyEmailResponse` | Verify the email address with the token from the link or the 6-digit code from the email |
| `deleteAccount` | `func deleteAccount() async throws -> DeleteAccountResponse` | Delete the authenticated user's account |
| `refreshSession` | `func refreshSession() async throws -> SignInCustomerResponse` | Force a token refresh (e.g. for Face ID login, auth state validation). It uses the same single refresh as automatic renewal, so it calls the token hook when one is set. A rejected refresh (400, 401 or 403) calls `onAuthenticationFailed()` and throws the backend's `apiError`; a failing token hook throws `authenticationRequired` |
| `logout` | `func logout() throws` | Clear the stored session and every cached read. Synchronous: call it with `try`, not `await` |

### CountriesRepository

Destination country browsing and search.

| Method | Signature | Description |
|---|---|---|
| `fetchAllCountries` | `func fetchAllCountries(forceRefresh: Bool = false) async throws -> [Country]` | Fetch all supported destination countries; throws only when there is no data at all |
| `fetchAllCountriesResult` | `func fetchAllCountriesResult(forceRefresh: Bool = false) async -> RepositoryResult<[Country]>` | Same, with the failure reported |
| `fetchPopularCountries` | `func fetchPopularCountries(forceRefresh: Bool = false) async throws -> [Country]` | The popular destinations, in the order the server returns them; throws only when there is no data at all |
| `fetchPopularCountriesResult` | `func fetchPopularCountriesResult(forceRefresh: Bool = false) async -> RepositoryResult<[Country]>` | Same, with the failure reported |
| `searchCountries` | `func searchCountries(searchTerm: String) async throws -> [Country]` | Search countries by name; an empty list means no match |

### PackagesRepository

eSIM data package browsing and stock checks.

| Method | Signature | Description |
|---|---|---|
| `fetchPackagesForCountry` | `func fetchPackagesForCountry(countryCode: String?, countryNameSlug: String, promoCode: String? = nil, forceRefresh: Bool = false) async throws -> PackageResponse` | Fetch packages for a destination, priced with a promo code when `promoCode` is given; throws only when there is no data at all |
| `fetchPackagesForCountryResult` | `func fetchPackagesForCountryResult(countryCode: String?, countryNameSlug: String, promoCode: String? = nil, forceRefresh: Bool = false) async -> RepositoryResult<PackageResponse?>` | Same, with the failure reported |
| `fetchPackagesForTopUpEsim` | `func fetchPackagesForTopUpEsim(iccid: String, forceRefresh: Bool = false) async throws -> [Package]` | Fetch top-up packages for an existing eSIM; throws only when there is no data at all |
| `fetchPackagesForTopUpEsimResult` | `func fetchPackagesForTopUpEsimResult(iccid: String, forceRefresh: Bool = false) async -> RepositoryResult<[Package]>` | Same, with the failure reported |
| `fetchCheckStockForPackage` | `func fetchCheckStockForPackage(packageTypeId: Int, forceRefresh: Bool = false) async throws -> CheckStockResponse` | Check if a specific package is in stock; throws only when there is no data at all |
| `fetchCheckStockForPackageResult` | `func fetchCheckStockForPackageResult(packageTypeId: Int, forceRefresh: Bool = false) async -> RepositoryResult<CheckStockResponse?>` | Same, with the failure reported |

### EsimsRepository

eSIM lifecycle management for authenticated users.

| Method | Signature | Description |
|---|---|---|
| `fetchEsims` | `func fetchEsims(archivedEsims: Bool, showLegacy: Bool? = nil, isPrimary: Bool? = nil, includeBase64QrCode: Bool = false, forceRefresh: Bool = false) async throws -> [Esim]` | Fetch the customer's eSIMs. `showLegacy` is sent only when non-nil — `true` returns legacy eSIMs, `false` returns universal ones, and omitting it lets the backend decide. `isPrimary` filters to the default device. `includeBase64QrCode` adds the QR image. Throws only when there is no data at all |
| `fetchEsimsResult` | `func fetchEsimsResult(archivedEsims: Bool, showLegacy: Bool? = nil, isPrimary: Bool? = nil, includeBase64QrCode: Bool = false, forceRefresh: Bool = false) async -> RepositoryResult<[Esim]>` | Same, with the failure reported |
| `fetchEsimDetails` | `func fetchEsimDetails(iccid: String, includeBase64QrCode: Bool = false, forceRefresh: Bool = false) async throws -> Esim` | Fetch a specific eSIM by ICCID; throws only when there is no data at all |
| `fetchEsimDetailsResult` | `func fetchEsimDetailsResult(iccid: String, includeBase64QrCode: Bool = false, forceRefresh: Bool = false) async -> RepositoryResult<Esim?>` | Same, with the failure reported |
| `updateEsimName` | `func updateEsimName(customName: String, iccid: String) async throws` | Update eSIM display name; throws when the change is not saved |
| `updateEsimAutoTopUpStatus` | `func updateEsimAutoTopUpStatus(status: Bool, iccid: String) async throws` | Toggle eSIM auto top-up; throws when the change is not saved |
| `updateEsimArchivedStatus` | `func updateEsimArchivedStatus(status: Bool, iccid: String) async throws` | Archive/unarchive an eSIM; throws when the change is not saved |
| `updateEsimPrimaryStatus` | `func updateEsimPrimaryStatus(status: Bool, iccid: String) async throws` | Make an eSIM the customer's default device (invalidates every cached eSIM list); throws when the change is not saved |

### OrdersRepository

Order history and tracking.

| Method | Signature | Description |
|---|---|---|
| `fetchOrders` | `func fetchOrders(forceRefresh: Bool = false, withLoyaltyPoints: Bool) async throws -> [Order]` | Fetch all past orders; throws only when there is no data at all |
| `fetchOrdersResult` | `func fetchOrdersResult(forceRefresh: Bool = false, withLoyaltyPoints: Bool) async -> RepositoryResult<[Order]>` | Same, with the failure reported |
| `fetchOrder` | `func fetchOrder(orderUUID: String, forceRefresh: Bool = false) async throws -> OrderDetail` | Fetch full order details (polls pending orders); throws only when there is no data at all |
| `fetchOrderResult` | `func fetchOrderResult(orderUUID: String, forceRefresh: Bool = false) async -> RepositoryResult<OrderDetail?>` | Same, with the failure reported |
| `trackedOrder` | `func trackedOrder(orderUUID: String) async throws` | Mark an order's conversion as tracked; throws when the backend does not record it |
| `fetchOrdersPage` | `func fetchOrdersPage(limit: Int = 100, offset: Int = 0, withLoyaltyPoints: Bool, forceRefresh: Bool = false) async throws -> OrdersPage` | Fetch one page of orders; throws only when there is no data at all |
| `fetchOrdersPageResult` | `func fetchOrdersPageResult(limit: Int = 100, offset: Int = 0, withLoyaltyPoints: Bool, forceRefresh: Bool = false) async -> RepositoryResult<OrdersPage>` | Same, with the failure reported |
| `fetchInvoice` | `func fetchInvoice(orderUUID: String) async throws -> Data` | Download an order's invoice PDF |
| `awaitSettlement` | `func awaitSettlement(orderUUID: String) async -> OrderSettlement` | Check a hosted-checkout order's status roughly every 3 s for about 2 minutes until it is fulfilled or failed, else return `pending` |

### PaymentsRepository

Payment intent creation for Stripe checkout, saved cards, adding, verifying and removing a card, and SmartPay hosted checkout.

| Method | Signature | Description |
|---|---|---|
| `fetchPayment` | `func fetchPayment(transactionType: TransactionType, packageTypeId: Int, iccid: String?, autoTopUp: Bool, savePaymentDetail: Bool, loyaltyPointsAmount: Double?) async throws -> PaymentData` | Create a payment intent for checkout |
| `sendKredsQuote` | `func sendKredsQuote(packageTypeId: Int, loyaltyPointsAmount: Double) async throws -> KredsQuoteResponse` | Get a discount quote for applying Kreds to a package |
| `fetchPaymentMethods` | `func fetchPaymentMethods(discountCode: String?) async throws -> [SavedPaymentMethod]` | List the customer's saved cards; with a `discountCode`, only those eligible for it. Pass `nil` for every card |
| `payWithStoredPaymentMethod` | `func payWithStoredPaymentMethod(_ paymentMethodID: String, transactionType: TransactionType, packageTypeId: Int, iccid: String?, discountCode: String?) async throws -> PaymentData` | Pay with a saved card; the overload with `discountCode:` applies a discount code |
| `createPaymentMethodSetupIntent` | `func createPaymentMethodSetupIntent() async throws -> PaymentMethodSetupIntent` | Start adding a card: returns the Stripe setup-intent client secret for your app to confirm |
| `verifyPaymentMethod` | `func verifyPaymentMethod(_ paymentMethodID: String, discountCode: String) async throws -> SavedPaymentMethod` | Check a newly added card against a discount code; throws `apiError` 400 when saved but not eligible, 404 when not the customer's |
| `deletePaymentMethod` | `func deletePaymentMethod(_ paymentMethodID: String) async throws -> DeletePaymentMethodResponse` | Remove a saved card; returns the backend's confirmation message |
| `startSmartPayPayment` | `func startSmartPayPayment(transactionType: TransactionType, packageTypeId: Int, iccid: String?, loyaltyPointsAmount: Double?, redirectUrl: String) async throws -> PaymentData` | Start a SmartPay hosted checkout; open `uri` in a secure browser |

### PromoCodeRepository

Promotional code management.

| Method | Signature | Description |
|---|---|---|
| `fetchPromocode` | `func fetchPromocode() async throws -> PromoCodeResponse` | Retrieve the currently applied promo code |
| `applyPromocode` | `func applyPromocode(code: String) async throws -> PromoCodeResponse` | Apply a promo code to the customer's account |
| `deletePromocode` | `func deletePromocode() async throws -> PromoCodeResponse` | Release the promo code applied to the customer |

### LoyaltyRepository

Loyalty program balance and Mokafaa OTP flow (for Mokafaa-enabled customers).

| Method | Signature | Description |
|---|---|---|
| `fetchKredsBalance` | `func fetchKredsBalance(forceRefresh: Bool = true) async throws -> KredsLoyaltyBalanceResponse` | Fetch the customer's current Kreds balance; refreshes by default |
| `fetchKredsBalanceResult` | `func fetchKredsBalanceResult(forceRefresh: Bool = true) async -> RepositoryResult<KredsLoyaltyBalanceResponse?>` | Same, with the failure reported |
| `initiateOtp` | `func initiateOtp(purpose: MokafaaOtpPurpose) async throws -> MokafaaOtpInitiateResponse` | Start a Mokafaa OTP flow (enrollment or checkout). Returns session ID for validation. |
| `validateOtp` | `func validateOtp(sessionId: String, otp: String, points: Int? = nil) async throws -> MokafaaOtpValidateResponse` | Validate the OTP code with optional points redemption |
| `invalidateCache` | `func invalidateCache() async` | Clear all cached responses for this repository |

### UserRepository

User profile and location.

| Method | Signature | Description |
|---|---|---|
| `fetchProfile` | `func fetchProfile() async throws -> User` | `GET customer/` — the full customer object on demand; the user of record after launch and after any profile/preference write |
| `updateProfile` | `func updateProfile(_ request: UpdateCustomerRequest) async throws -> UpdateCustomerResponse` | Update profile fields |
| `updatePreferences` | `func updatePreferences(_ request: UpdateCustomerPreferencesRequest) async throws -> User` | Update language/currency preferences |
| `fetchUserLocation` | `func fetchUserLocation() async throws -> UserLocationResponse` | Detect user's current country via IP |

### PhoneVerificationRepository

One-time-code verification of the customer's phone number. Check `User.phoneVerified` first; the Visa rewards endpoints refuse an unverified customer with `403` and code `phone_verification_required`.

| Method | Signature | Description |
|---|---|---|
| `sendCode` | `func sendCode(phoneNumber: String, channel: PhoneOtpChannel) async throws -> PhoneOtpSendResponse` | `POST customer/phone/otp/` — send a code over `sms` or `whatsapp`; it lasts 10 minutes |
| `verifyCode` | `func verifyCode(_ code: String) async throws -> PhoneOtpVerifyResponse` | `POST customer/phone/otp/verify/` — submit the code, then re-fetch the customer |

### NotificationRepository

Push notification settings management.

| Method | Signature | Description |
|---|---|---|
| `fetchNotificationSettings` | `func fetchNotificationSettings() async throws -> [NotificationSettings]` | Fetch notification preferences; throws on failure |
| `updateNotificationSettings` | `func updateNotificationSettings(settings: [NotificationSettings]) async throws` | Update notification preferences |

### VisaRewardsRepository

Visa rewards verification and activation flow.

| Method | Signature | Description |
|---|---|---|
| `fetchVisaReward` | `func fetchVisaReward(isEU: Bool) async throws -> VisaRewardResponse` | Get the Visa verification iframe URL |
| `fetchVisaValidation` | `func fetchVisaValidation(token: String) async throws -> VisaValidateResponse` | Verify a Visa reward token |
| `redeemVisaReward` | `func redeemVisaReward(token: String, rewardCode: String, iccid: String?) async throws -> RedeemVisaResponse` | Activate a verified Visa reward: `rewardCode` is the reward the customer picked, `iccid` the eSIM to top up or `nil` for a new one |

### StoreReviewRepository

App store review data.

| Method | Signature | Description |
|---|---|---|
| `fetchStoreReview` | `func fetchStoreReview(forceRefresh: Bool = false) async throws -> StoreReviewResponse` | Fetch app store rating data; throws only when there is no data at all |
| `fetchStoreReviewResult` | `func fetchStoreReviewResult(forceRefresh: Bool = false) async -> RepositoryResult<StoreReviewResponse?>` | Same, with the failure reported |

### VouchersRepository

Voucher code and InComm gift-card redemption.

| Method | Signature | Description |
|---|---|---|
| `redeemVoucher` | `func redeemVoucher(code: String) async throws -> VoucherRedeemResponse` | Redeem a voucher code |
| `previewGiftCard` | `func previewGiftCard(pin: String) async throws -> GiftCardPreviewResponse` | Show the package a gift-card PIN unlocks, without spending the card |
| `redeemGiftCard` | `func redeemGiftCard(request: GiftCardRedeemRequest) async throws -> GiftCardRedeemResponse` | Redeem a gift-card PIN; 200 for a verified customer, 201 when the email still needs verifying |

### FaqAndSupportRepository

Destination FAQs plus the localised terms, privacy and help-centre documents.

| Method | Signature | Description |
|---|---|---|
| `fetchDestinationFaqs` | `func fetchDestinationFaqs(countryNameSlug: String, forceRefresh: Bool = false) async throws -> [Faq]` | Fetch the FAQs for a destination; throws only when there is no data at all |
| `fetchDestinationFaqsResult` | `func fetchDestinationFaqsResult(countryNameSlug: String, forceRefresh: Bool = false) async -> RepositoryResult<[Faq]>` | Same, with the failure reported |
| `fetchTerms` | `func fetchTerms(language: String, forceRefresh: Bool = false) async throws -> ContentDocument` | Terms and conditions from `GET /terms/`; throws only when there is no data at all |
| `fetchTermsResult` | `func fetchTermsResult(language: String, forceRefresh: Bool = false) async -> RepositoryResult<ContentDocument?>` | Same, with the failure reported |
| `fetchPrivacy` | `func fetchPrivacy(language: String, forceRefresh: Bool = false) async throws -> ContentDocument` | Privacy policy from `GET /privacy/`; throws only when there is no data at all |
| `fetchPrivacyResult` | `func fetchPrivacyResult(language: String, forceRefresh: Bool = false) async -> RepositoryResult<ContentDocument?>` | Same, with the failure reported |
| `fetchFaqs` | `func fetchFaqs(language: String, forceRefresh: Bool = false) async throws -> ContentDocument` | Help-centre categories and articles from `GET /faqs/`; throws only when there is no data at all |
| `fetchFaqsResult` | `func fetchFaqsResult(language: String, forceRefresh: Bool = false) async -> RepositoryResult<ContentDocument?>` | Same, with the failure reported |

#### Content endpoints

`/api/v2/terms/`, `/api/v2/privacy/` and `/api/v2/faqs/` each return one ready-to-render `ContentDocument`: a tree of `ContentNode`s (terms and privacy sections; FAQ categories with article children) whose `blocks` are headings, paragraphs and nested lists. The document structure lives in the i18nexus key names and is assembled server-side; see the backend docs. The SDK does no parsing -- it decodes the tree, caches it and hands it back.

The language is selected by the `accept-language` header, so pass it through `customHeadersProvider`; the `language` argument only scopes the cache key (`terms_<lang>`, `privacy_<lang>`, `faqs_<lang>`). A block whose `type` the SDK does not know decodes as `ContentBlock.unknown` and should be skipped when rendering, so the backend can add block types without breaking older clients.

### ThemeRepository

Brand theme assets (images and colours) served by the platform.

| Method | Signature | Description |
|---|---|---|
| `fetchPageTheme` | `func fetchPageTheme(page: String, forceRefresh: Bool = false) async throws -> ThemePage?` | Theme for a page key, e.g. `homepage`; `nil` when the server has none |
| `fetchPageThemeResult` | `func fetchPageThemeResult(page: String, forceRefresh: Bool = false) async -> RepositoryResult<ThemePage?>` | Same, with the failure reported |
| `fetchDestinationTheme` | `func fetchDestinationTheme(countryCode: String, forceRefresh: Bool = false) async throws -> ThemeDestination?` | Theme for a destination by ISO country code; `nil` when the server has none |
| `fetchDestinationThemeResult` | `func fetchDestinationThemeResult(countryCode: String, forceRefresh: Bool = false) async -> RepositoryResult<ThemeDestination?>` | Same, with the failure reported |

### LocalizationRepository

The currencies and languages a brand supports, from `GET /localization/`.

| Method | Signature | Description |
|---|---|---|
| `fetchLocalization` | `func fetchLocalization(include: LocalizationInclude? = nil, forceRefresh: Bool = false) async throws -> Localization` | Both lists, or one with `include: .currencies` / `.languages`. On failure: the last cached value, or throws when nothing is cached |
| `fetchLocalizationResult` | `func fetchLocalizationResult(include: LocalizationInclude? = nil, forceRefresh: Bool = false) async -> RepositoryResult<Localization>` | Same, with the failure reported; an empty `Localization` when nothing is cached |

### MarketingRepository

The promos shown on the home carousel and their detail pages, from `GET /marketing/`.

| Method | Signature | Description |
|---|---|---|
| `fetchPromos` | `func fetchPromos(language: String, forceRefresh: Bool = false) async throws -> [Promo]` | The promos for the customer's language. The language comes from the `accept-language` header; `language` only names the cache entry. Throws only when there is no data at all |
| `fetchPromosResult` | `func fetchPromosResult(language: String, forceRefresh: Bool = false) async -> RepositoryResult<[Promo]>` | Same, with the failure reported |
| `invalidateCache` | `func invalidateCache() async` | Drop the cached promos |

### Plain and Result methods

Every method is one of three kinds:

| Kind | Methods | What you get |
|---|---|---|
| Cached read | `fetchX(...)` | The newest data available: fresh, or the cached copy if the refresh failed. Throws `SdkError` only when there is no data at all |
| Cached read | `fetchXResult(...)` | Never throws. Returns `RepositoryResult<T>`: `value`, `isStale` (the value is an old cached copy) and `failure` (why the refresh failed) |
| Uncached read, or any write | one method | The result, or it throws `SdkError` |

No method returns an empty list, `nil` or `false` to mean it failed. An empty list is what the server sent; a `nil` theme means the server has none. A cached empty list is data like any other: when the refresh fails, the plain read returns it and the `Result` read returns it with `isStale` set.

```swift
let result = await sdk.esimsRepository.fetchEsimsResult(archivedEsims: false)
show(result.value)
if result.isStale { showBanner("Showing saved eSIMs") }
```

Cancelling the calling task cancels the request: plain methods and writes throw `CancellationError`. A `Result` method reports the cancellation as its `failure`, together with the expired cached copy and `isStale` when it has one.

## Authentication Flow

The SDK handles the complete authentication lifecycle internally.

### Login

```
App calls authRepository.login(email, password)
  → SDK sends POST /auth/token/ (grant_type=password, Basic auth)
  → API returns access_token, refresh_token, expires_in, user
  → SDK saves tokens via SessionProvider.saveAuthState(.authenticated(...))
  → Returns SignInCustomerResponse to the app
```

### Token Storage

The SDK delegates token persistence to the `SessionProvider` protocol. The consuming app implements this protocol to store tokens however it prefers (custom Keychain configuration, encrypted file, etc.). If no custom provider is supplied, the SDK uses `DefaultSessionProvider`, which delegates to `DefaultStorageProvider`, an iOS Keychain-backed implementation using `kSecClassGenericPassword`.

The default session is stored as one Keychain item (`sdk_session`), written with `kSecAttrAccessibleAfterFirstUnlockThisDeviceOnly` and updated in place, so the tokens and their expiry are never half saved. A session saved by an earlier SDK version as three items is still read, then moved to the single item, so nobody is signed out by the update. If the Keychain cannot be read yet (for example before the first unlock after a restart), the customer is not treated as signed out: the SDK reads it again on the next call. `clearSession()` throws when an item could not be deleted, and `onAuthenticationFailed()` clears the stored session.

### Automatic Token Refresh

The `HTTPClient` handles token refresh transparently:

1. Every authenticated API request includes a `Bearer` token
2. If the API returns `401`, or `403` with no `code` in the body, the SDK automatically:
   - Sends a refresh token request to `POST /auth/token/` (grant_type=refresh_token)
   - Updates the stored tokens via `SessionProvider.saveAuthState()`
   - Retries the original request with the new access token
3. If the refresh token is rejected, `SessionProvider.onAuthenticationFailed()` is called and `SdkError.authenticationRequired` is thrown. It is called only when there was a session, and once for each rejection: a late `401` from a request that was already on its way fails with `authenticationRequired` without another refresh or another call. Calling `refreshSession()` again while your `SessionProvider` still holds the rejected tokens asks the server again, and calls it again if they are rejected again. A signed-out request that gets a `401` just throws `authenticationRequired`
4. A `403` whose body carries a `code` is a server decision (for example `phone_verification_required` or `redemption_blocked`), not a session problem. It is thrown to the caller after exactly one request, with no refresh and no retry, so a rejection that the server counts is never counted twice

Requests that need a token at the same moment share one refresh and its outcome: if it fails, each of them fails with that same error. A token is renewed five minutes before it expires, or in the last fifth of its life when it lives less than 25 minutes, so a short-lived token is not renewed before every request. `refreshSession()` goes through the same single refresh.

The SDK also adds:
- `Authorization: Basic {base64(clientId:clientSecret)}` for unauthenticated requests
- `x-auth-validation` header (AWS WAF token)
- Custom headers from `customHeadersProvider` (e.g. currency, language)

### Token hook

If your server, not the app, gets the customer's tokens from eSimplified, pass a `TokenRefresher`. When a token needs renewing, the SDK calls it instead of `POST /auth/token/`:

```swift
struct PartnerTokenRefresher: TokenRefresher {
    func refreshTokens() async throws -> RefreshedTokens {
        let tokens = try await partnerBackend.renewEsimplifiedTokens()
        return RefreshedTokens(accessToken: tokens.accessToken, refreshToken: tokens.refreshToken, expiresInSeconds: tokens.expiresIn)
    }
}

let sdk = EsimplifiedSdk.initialize(config: config, tokenRefresher: PartnerTokenRefresher())
```

- The SDK saves the returned tokens through the session (`saveAuthState`, then `onTokenRefreshed`) and retries the request once.
- A hook that cannot reach its server keeps the customer signed in, the same as the SDK's own refresh. If the hook throws a `URLError` (no connection, a timeout, a dropped connection), or an `SdkError` other than `authenticationRequired` and `apiError` with status 400, 401 or 403, the session is kept, `onAuthenticationFailed()` is not called, the request fails with that error (`SdkError.noInternetConnection` when the phone is offline), and the next request calls the hook again.
- A hook whose server refuses the session ends it. If the hook throws `SdkError.authenticationRequired`, an `SdkError.apiError` with status 400, 401 or 403, or any other error, or returns an empty access token, the SDK calls `onAuthenticationFailed()` and the request fails with `SdkError.authenticationRequired`.
- If several requests need a token at once, the hook runs once and they all wait for it.
- The hook has 60 seconds, the same as a normal request. After that the request fails with `SdkError.unknown` wrapping `URLError(.timedOut)`, the session is kept, and the next request calls the hook again.
- A request whose task is cancelled stops waiting and throws `CancellationError`. The hook carries on for the other requests.
- Do not call the SDK from inside the hook. The call would wait for the very token the hook is fetching, so it fails at once with an `SdkError` instead. A task the hook started can call the SDK once the hook has returned.
- Return the tokens and let the SDK save them. A hook that also saves them through `sdk.sessionProvider` looks like a new sign-in, so the SDK does not learn the token's lifetime and renews a token of five minutes or less before every request.
- Tokens that come back after the customer signed out, or after another session was saved, are discarded.
- With no hook, the SDK refreshes through `POST /auth/token/` as described above.

The hook renews a session; it does not start one. When your server hands the app the customer's first tokens, save them through the session provider and the SDK is signed in:

```swift
try sdk.sessionProvider.saveAuthState(.authenticated(
    accessToken: tokens.accessToken,
    refreshToken: tokens.refreshToken,
    expiresAt: Date().addingTimeInterval(TimeInterval(tokens.expiresIn))
))
```

If you pass your own `SessionProvider`, return those tokens from it instead. To sign the customer out, call `try sdk.authRepository.logout()`.

### Auth State

```swift
public enum AuthState: Equatable {
    case authenticated(accessToken: String, refreshToken: String, expiresAt: Date)
    case unauthenticated
}
```

Check auth state via:
- `sessionProvider.getAuthState() -> AuthState`
- `sessionProvider.getAccessToken() -> String?`
- `sessionProvider.getRefreshToken() -> String?`

### Logout

```swift
try sdk.authRepository.logout()
```

Clears the stored session via `SessionProvider.clearSession()` and every cached read. `logout()` is synchronous.

## Custom Session Provider

By default the SDK persists tokens to the iOS Keychain via `DefaultSessionProvider`. Override this only if you need different storage semantics — for example, sharing tokens across an App Group via a Keychain access group, or routing through a custom encrypted file. Implement `SessionProvider` and pass it during initialization:

```swift
class MySessionProvider: SessionProvider {
    func saveAuthState(_ state: AuthState) throws { /* save to Keychain */ }
    func getAuthState() -> AuthState { /* read from Keychain */ }
    func getAccessToken() -> String? { /* ... */ }
    func getRefreshToken() -> String? { /* ... */ }
    func clearSession() throws { /* clear Keychain */ }

    // Optional — protocol provides default implementations:
    //   getUserEmail() -> nil
    //   onTokenRefreshed(...) -> no-op
    //   onAuthenticationFailed() -> no-op
    func getUserEmail() -> String? { /* return cached email if you track it */ }
    func onTokenRefreshed(response: SignInCustomerResponse) { /* sync user data after refresh */ }
    func onAuthenticationFailed() { /* handle sign-out / UI update */ }
}

let sdk = EsimplifiedSdk.initialize(
    config: config,
    sessionProvider: MySessionProvider()
)
```

Errors your provider throws from `saveAuthState` or `clearSession` reach the caller as `SdkError.unknown` with your error inside. If your app replaces the session without going through the SDK (it writes another customer's tokens straight into its own store), call `sdk.clearAllCaches()` at that point; the SDK only sees the sign-ins and sign-outs that go through it.

## Custom Storage Provider

For custom data persistence, implement `StorageProvider`:

```swift
class MyStorage: StorageProvider {
    func save(_ value: String, forKey key: String) throws { /* ... */ }
    func retrieve(forKey key: String) -> String? { /* ... */ }
    func delete(forKey key: String) throws { /* ... */ }
    func clear() throws { /* ... */ }
}

let sdk = EsimplifiedSdk.initialize(
    config: config,
    storageProvider: MyStorage()
)
```

## Caching

The SDK caches GET responses in-memory by default to reduce network traffic. Cacheable repositories (`countriesRepository`, `packagesRepository`, `esimsRepository`, `ordersRepository`, `loyaltyRepository`, `storeReviewRepository`, `faqAndSupportRepository`, `themeRepository`, `localizationRepository`, `marketingRepository`) accept `forceRefresh: Bool` and `cacheTTL: TimeInterval` parameters on their fetch methods. The default `cacheTTL` depends on the data: 24 hours for countries, the eSIM list, FAQs, terms, privacy and the store review prompt; 1 hour for packages, top-up packages, stock checks, promos, localization, themes and the Kreds balance; 10 minutes for the order list; 5 minutes for eSIM and order details. `fetchKredsBalance` refreshes by default (`forceRefresh: true`).

**Per-repository invalidation:**

```swift
await sdk.esimsRepository.invalidateCache()
```

**Clear everything (e.g. after a language or currency change):**

```swift
await sdk.clearAllCaches()
```

The cache belongs to the signed-in customer. The SDK empties it on `logout()`, on `deleteAccount()`, when a refresh is rejected, when `login`, `loginWithProvider` or `refreshSession` returns a different customer, and when the default session is replaced or cleared through `sdk.sessionProvider`. A read that was still on its way when that happened is returned to its caller but not stored.

Disable caching globally via `SdkConfig(enableCaching: false)`. Nothing is stored, so every read goes to the network and a failed read has no cached value to fall back on.

## Error Handling

All SDK errors are thrown as `SdkError`:

```swift
public enum SdkError: Error, LocalizedError {
    case apiError(statusCode: Int, message: String, apiCode: String? = nil)
    case decodingError(Error)
    case authenticationRequired
    case noInternetConnection
    case invalidURL
    case unknown(Error)
}
```

| Case | Meaning |
|---|---|
| `apiError` | The server answered with an error: HTTP status, the backend's message and, when it sends one, its code. An eSIM update the server refuses is `apiError` with the server's status (`400`) and message |
| `decodingError` | The response could not be read |
| `authenticationRequired` | Signed out: the refresh or the token hook failed, or the call needs a signed-in customer |
| `noInternetConnection` | No connection |
| `invalidURL` | The request address could not be built |
| `unknown` | Anything else, with the original error inside |

### Error message extraction

The SDK parses backend error responses differently based on the endpoint:

- **Auth endpoint** (`/auth/token/`): Parses `ServerErrorResponse` with `error` + `error_description` (OAuth2 standard). The `error_description` field contains the user-friendly message (e.g., "Invalid credentials: incorrect email or password").
- **All other endpoints**: Parses `ApiErrorResponse` with `error` + `detail`. The `detail` field contains the user-friendly message.

`SdkError.apiError.message` always contains the best available message — `error_description` for auth errors, `detail` for API errors, falling back to the raw `error` code if neither is present.

When the body carries a `code` (for example `invalid_code`, `code_expired`, `phone_verification_required`) it is exposed as `error.apiCode`, and `error.hasApiCode(.invalidCode)` compares against the `ApiErrorCode` enum. Any `403` that carries a `code` (such as `phone_verification_required` or `redemption_blocked`) is thrown as-is after a single request, without a token refresh, because a new token cannot change the server's decision and a replay could be counted against the customer.

### Handling errors in the app

```swift
do {
    let response = try await sdk.authRepository.login(email: email, password: password)
} catch let error as SdkError {
    switch error {
    case .authenticationRequired:
        // Token refresh failed — redirect to login
    case .apiError(_, let message, _):
        // Show message to user (already user-friendly from backend)
        showAlert(title: "Error", message: message)
    default:
        showAlert(title: "Error", message: error.localizedDescription)
    }
} catch {
    showAlert(title: "Error", message: "An unexpected error occurred.")
}
```

## Support

For credentials, integration help, or to report a bug, contact:

- **Email:** support@esimplified.io

---

# Building from Source

If you want to verify the SDK builds cleanly or inspect the source:

```bash
git clone https://github.com/eSimplified/esimplified-ios-sdk.git
cd esimplified-ios-sdk

# Build (verifies compilation)
swift build

# Run tests
swift test

# Clean build
swift package clean && swift build
```

## Tech Stack

| Library | Purpose |
|---|---|
| Swift 5.9 | Language |
| Foundation | JSON encoding/decoding, URLSession networking |
| Swift Concurrency | async/await for all API calls |
| URLSession | HTTP transport |

## License

Proprietary — © 2026 eSimplified Ltd. See [LICENSE](LICENSE) for the full terms.

Use of the SDK requires API credentials issued by eSimplified and is governed by your commercial agreement.
