# eSimplified iOS SDK — API Reference

For client teams integrating the SDK into an iOS app. Covers installation, configuration, every repository method available to you, and the full shape of every model the API returns.

The reference sections below are generated from the SDK source, so they match the code exactly. The current version, and what changed in it, are on the [Releases page](https://github.com/eSimplified/esimplified-ios-sdk/releases).

For a shorter tour with worked examples, see [README.md](README.md). This document is the complete reference.

Upgrading from 3.x? [MIGRATION.md](MIGRATION.md) lists every change you have to make for 4.0.0.

For the same journey as slides, see the [Integration guide (PDF)](docs/eSimplified-iOS-SDK-integration-guide.pdf).

---

## Contents

1. [Requirements](#1-requirements)
2. [What you need from eSimplified](#2-what-you-need-from-esimplified)
3. [Installing the SDK](#3-installing-the-sdk)
3b. [Which versions you will receive](#3b-which-versions-you-will-receive)
4. [Configuring and creating the SDK](#4-configuring-and-creating-the-sdk)
5. [Keeping the customer signed in](#5-keeping-the-customer-signed-in)
6. [Making your first call](#6-making-your-first-call)
6b. [The full purchase journey](#6b-the-full-purchase-journey)
6c. [Installing the eSIM](#6c-installing-the-esim)
6d. [Signing out](#6d-signing-out)
7. [Error handling](#7-error-handling)
8. [Caching](#8-caching)
9. [Repository reference](#9-repository-reference)
9b. [Supporting types](#9b-supporting-types)
9c. [iOS and Android side by side](#9c-ios-and-android-side-by-side)
9d. [HTTP endpoints behind each method](#9d-http-endpoints-behind-each-method)
10. [Model reference](#10-model-reference)

---

## 1. Requirements

| | |
|---|---|
| Platforms | iOS 16.0+, macOS 13.0+ |
| Swift | 5.9+ |
| Xcode | 16.0+ |
| Dependencies | None. The SDK is pure Swift with no third-party packages |

## 2. What you need from eSimplified

Before you write any code, ask your eSimplified contact for:

| Value | Used for |
|---|---|
| **Client name** | Identifies your tenant. Becomes part of the API host, e.g. `acme` → `https://acme.live.esimplified.io` |
| **Client ID** and **Client secret** | Basic auth for unauthenticated calls, and the OAuth exchange when a customer signs in |
| **AWS WAF token** | Sent as `x-auth-validation`. Optional in some environments, required in others — ask |
| **Environment** | `.staging`, `.testing` or `.production` |

Treat the client secret as a secret. Do not commit it; inject it at build time or fetch it from your own remote config at launch.

## 3. Installing the SDK

### Xcode

1. **File → Add Package Dependencies…**
2. Enter `https://github.com/eSimplified/esimplified-ios-sdk.git`
3. Dependency Rule: **Up to Next Major Version** from `4.0.0`
4. Add the `EsimplifiedSDK` library to your app target

### Package.swift

```swift
dependencies: [
    .package(url: "https://github.com/eSimplified/esimplified-ios-sdk.git", from: "4.0.0")
],
targets: [
    .target(
        name: "YourApp",
        dependencies: [.product(name: "EsimplifiedSDK", package: "esimplified-ios-sdk")]
    )
]
```

Then `import EsimplifiedSDK` wherever you use it.

## 3b. Which versions you will receive

Releases follow semantic versioning, and the dependency rule above takes everything below the next major automatically.

| Change | Example | What you do |
|---|---|---|
| A fix | `1.6.0` → `1.6.1` | nothing |
| Something added | `1.6.0` → `1.7.0` | nothing |
| Something you call changed or went away | `1.6.0` → `2.0.0` | update your code, then raise the dependency rule |

Nothing below the next major will break code that calls the SDK, so a minor or patch release is always safe to take.

There is one exception worth knowing about. If you implement one of the repository protocols yourself — usually to mock it in tests — a minor release can add a requirement you then have to satisfy. Your app code is unaffected; only the type that conforms needs the new method. These are always listed under **Breaking changes** at the top of the [release notes](https://github.com/eSimplified/esimplified-ios-sdk/releases), so check those before taking a release if you mock our protocols.

Every release lists what was added, changed, removed and fixed, generated from the commits it contains.

## 4. Configuring and creating the SDK

Create one `EsimplifiedSdk` at launch and share it. Every repository hangs off that instance.

```swift
import EsimplifiedSDK

let sdk = EsimplifiedSdk.initialize(
    config: SdkConfig(
        environment: .production,
        clientName: "acme",
        clientId: clientId,
        clientSecret: clientSecret,
        awsWafToken: wafToken,
        enableLogging: false
    )
)
```

### SdkConfig parameters

| Parameter | Type | Default | Meaning |
|---|---|---|---|
| `environment` | `SdkEnvironment` | — | `.staging`, `.testing` or `.production`. Selects the API host |
| `clientName` | `String` | — | Your tenant name, the first label of the API host |
| `apiVersion` | `String` | `"v2"` | API version segment. Leave as the default unless told otherwise |
| `clientId` | `String` | — | Basic-auth user and OAuth client id |
| `clientSecret` | `String` | — | Basic-auth password and OAuth client secret |
| `awsWafToken` | `String` | `""` | Sent as the `x-auth-validation` header when non-empty |
| `enableLogging` | `Bool` | `false` | Logs every request and response, with tokens, passwords, keys, personal details and sensitive values in the URL redacted. Debug builds only |
| `enableCaching` | `Bool` | `true` | Turns the in-memory response cache on or off |
| `customHeadersProvider` | `(() async -> [String: String])?` | `nil` | Extra headers added to every request. This is where `accept-language` and `accept-currency` belong |

### Language and currency

The API localises and prices responses from request headers, not from a parameter. Supply them through `customHeadersProvider` so every call picks up the customer's current choice:

```swift
customHeadersProvider: {
    [
        "accept-language": Settings.languageCode,
        "accept-currency": Settings.currencyCode
    ]
}
```

## 5. Keeping the customer signed in

The SDK keeps the customer signed in for you. With no extra set-up it saves the session to the iOS Keychain, so it survives app launches and restarts. Supply your own store only when you need something different:

- **`SessionProvider`** — your app already owns the session and hands tokens to the SDK.
- **`StorageProvider`** — the SDK owns the session but persists it wherever you say, for example a Keychain access group shared across an App Group. This is the simpler of the two.

`StorageProvider` is four methods over a string store:

```swift
public protocol StorageProvider {
    func save(_ value: String, forKey key: String) throws
    func retrieve(forKey key: String) -> String?
    func delete(forKey key: String) throws
    func clear() throws
}
```

`SessionProvider` is the fuller contract, for when the session already lives in your app:

```swift
public protocol SessionProvider {
    func saveAuthState(_ state: AuthState) throws
    func getAuthState() -> AuthState
    func getAccessToken() -> String?
    func getRefreshToken() -> String?
    func clearSession() throws
    func getUserEmail() -> String?
    func onTokenRefreshed(response: SignInCustomerResponse)
    func onAuthenticationFailed()
}
```

Pass either to `EsimplifiedSdk.initialize` as `storageProvider:` or `sessionProvider:`. Supply neither and the SDK uses its own defaults, `DefaultSessionProvider` over the Keychain-backed `DefaultStorageProvider`, so the customer stays signed in across launches.

The default session is one Keychain item (`sdk_session`), written with `kSecAttrAccessibleAfterFirstUnlockThisDeviceOnly` and updated in place. A session saved by an earlier SDK version as three items is still read and then moved to the single item. If the Keychain cannot be read yet, the customer is not treated as signed out; the SDK reads it again on the next call. `clearSession()` throws when an item could not be deleted. The default `onAuthenticationFailed()` clears the stored session; in your own `SessionProvider` that is your decision.

Errors your provider throws from `saveAuthState` or `clearSession` reach the caller as `SdkError.unknown` with your error inside.

```swift
public static func initialize(
    config: SdkConfig,
    storageProvider: StorageProvider? = nil,
    sessionProvider: SessionProvider? = nil,
    tokenRefresher: TokenRefresher? = nil
) -> EsimplifiedSdk
```

Token refresh is automatic: an expiring access token is refreshed before the request goes out, and a 401, or a 403 with no `code` in the body, triggers one refresh-and-retry. A 403 whose body carries a `code` is a server decision and is thrown back after a single request, with no refresh. Concurrent calls share a single refresh and its outcome rather than racing. A rejected refresh token ends the session; a network failure during refresh does not. `refreshSession()` goes through that same single refresh.

`onAuthenticationFailed()` is called only when there was a session, and once for each rejection. A late 401 from a request that was already on its way fails with `authenticationRequired` without another refresh or another call, and so does a signed-out request that gets a 401. Calling `refreshSession()` again while your `SessionProvider` still holds the rejected tokens asks the server again, and calls `onAuthenticationFailed()` again if they are rejected again. A token is renewed five minutes before it expires, or in the last fifth of its life when it lives less than 25 minutes. The SDK learns a token's lifetime when it signs in or renews; for tokens it has only been handed, it uses five minutes until the first renewal.

### Renewing tokens through your own server

If your server, not the app, gets the customer's tokens from eSimplified, pass a `tokenRefresher`. When a token needs renewing, the SDK calls it instead of posting the refresh token to `auth/token/`.

```swift
public protocol TokenRefresher {
    func refreshTokens() async throws -> RefreshedTokens
}

public struct RefreshedTokens: Equatable {
    public let accessToken: String
    public let refreshToken: String
    public let expiresInSeconds: Int
}
```

```swift
struct PartnerTokenRefresher: TokenRefresher {
    func refreshTokens() async throws -> RefreshedTokens {
        let tokens = try await partnerBackend.renewEsimplifiedTokens()
        return RefreshedTokens(
            accessToken: tokens.accessToken,
            refreshToken: tokens.refreshToken,
            expiresInSeconds: tokens.expiresIn
        )
    }
}

let sdk = EsimplifiedSdk.initialize(config: config, tokenRefresher: PartnerTokenRefresher())
```

- The hook runs at the same moments the built-in refresh would: before a request whose token is about to expire, and after a 401 (or a 403 with no `code`). It runs only while the customer is signed in.
- The SDK saves what you return through the session (`saveAuthState`, then `onTokenRefreshed`) and retries the request once with the new access token.
- A hook that cannot reach its server keeps the customer signed in, the same as the SDK's own refresh. If the hook throws a `URLError` (no connection, a timeout, a dropped connection), or an `SdkError` other than `authenticationRequired` and `apiError` with status 400, 401 or 403, the session is kept, `onAuthenticationFailed` is not called, the request fails with that error (`SdkError.noInternetConnection` when the phone is offline), and the next request calls the hook again.
- A hook whose server refuses the session ends it. If the hook throws `SdkError.authenticationRequired`, an `SdkError.apiError` with status 400, 401 or 403, or any other error, or returns an empty access token, the SDK calls `onAuthenticationFailed` and the request fails with `SdkError.authenticationRequired`. A hook that throws `CancellationError` is the exception: the request fails with `SdkError.unknown` and the session is kept.
- If several requests need a token at once, the hook runs once and all of them wait for it. If that one call fails, every waiting request fails with the same error.
- Timeout: The hook has 60 seconds, the same as a normal request. After that the request fails with `SdkError.unknown` wrapping `URLError(.timedOut)`, the session is kept, and the next request calls the hook again. The SDK treats this like a network failure during its own refresh.
- Cancelling: a request whose task is cancelled while the hook runs stops waiting and throws `CancellationError`. The hook is not cancelled; it carries on for the other requests, and the session is kept.
- No SDK calls inside the hook: a call made from the hook would wait for the token the hook is fetching. The SDK refuses it at once with `SdkError.unknown` instead of deadlocking. A task the hook started can call the SDK once the hook has returned. Reading `sdk.sessionProvider` from the hook is fine.
- Return the tokens and let the SDK save them. A hook that also saves them through `sdk.sessionProvider` looks like a new sign-in, so the SDK does not learn the token's lifetime and renews a token of five minutes or less before every request.
- Tokens that come back after the customer signed out, or after another session was saved, are discarded. A late failure does not sign the new session out either.
- A hook that returns the same access token it was asked to replace runs once for all waiting requests; each request is still retried only once.
- `refreshSession()` calls the hook too. With a hook, the `SignInCustomerResponse` it returns carries the tokens and no `user`.
- With no hook, the SDK refreshes through `auth/token/` exactly as described above.

#### Starting the first session

The hook renews a session; it does not start one. When your server hands the app the customer's first tokens, save them through the session provider. From then on the SDK sends them and calls the hook when they need renewing.

```swift
try sdk.sessionProvider.saveAuthState(.authenticated(
    accessToken: tokens.accessToken,
    refreshToken: tokens.refreshToken,
    expiresAt: Date().addingTimeInterval(TimeInterval(tokens.expiresIn))
))
```

If you pass your own `SessionProvider`, return those tokens from `getAuthState()`, `getAccessToken()` and `getRefreshToken()` instead; nothing needs to be saved in the SDK. Sign the customer out with `try sdk.authRepository.logout()`. Saving or clearing the default session through `sdk.sessionProvider` also empties the SDK's cache, so one customer's data is never shown to the next.

## 6. Making your first call

```swift
// Browse, no sign-in needed
let countries = try await sdk.countriesRepository.fetchAllCountries()
let packages = try await sdk.packagesRepository.fetchPackagesForCountry(
    countryCode: "ZA",
    countryNameSlug: "south-africa"
)

// Sign in, then read the customer's eSIMs
_ = try await sdk.authRepository.login(email: email, password: password)
let esims = try await sdk.esimsRepository.fetchEsims(archivedEsims: false, showLegacy: false)
```

## 6b. The full purchase journey

The SDK gets you an order. It does **not** take the payment and it does **not** install the eSIM — both of those happen in your app. This is the whole journey, with the handoffs marked.

```swift
// 1. Browse, no sign-in needed
let countries = try await sdk.countriesRepository.fetchAllCountries()
let response  = try await sdk.packagesRepository.fetchPackagesForCountry(
    countryCode: "ZA",
    countryNameSlug: "south-africa"
)
let packages = response.packages

// 2. The customer must be signed in to buy
_ = try await sdk.authRepository.login(email: email, password: password)

// 3. Ask the API to create a payment
let payment = try await sdk.paymentsRepository.fetchPayment(
    transactionType: .buy,
    packageTypeId: packages[0].packageTypeID,
    iccid: nil,                 // nil to buy a new eSIM; an ICCID to top an existing one up
    autoTopUp: false,
    savePaymentDetail: true,
    loyaltyPointsAmount: nil
)

// 4. YOUR APP takes the payment — the SDK stops here
//    payment.zeroCharge != nil  → nothing to pay, skip straight to step 5
//    otherwise hand these to the Stripe iOS SDK:
//      payment.publishableKey, payment.uri (the client secret),
//      payment.ephemeralKey, payment.customerRef

// 5. Once Stripe reports success, read the order
let order = try await sdk.ordersRepository.fetchOrder(orderUUID: payment.orderID!)

// 6. YOUR APP installs the eSIM — see "Installing the eSIM" below
//    order.smDpAddress, order.activationCode

// 7. Tell the API the conversion is recorded, so it is not counted twice
try await sdk.ordersRepository.trackedOrder(orderUUID: payment.orderID!)
```

### An order is not ready the instant it is paid

Provisioning is asynchronous. Immediately after payment the order comes back with `orderStatus` `"pending"` and **no** `qrCode`, `smDpAddress`, `activationCode` or `profile` — every one of those is optional for exactly this reason. Poll `fetchOrder(orderUUID:forceRefresh: true)` until `smDpAddress` and `activationCode` are both present, and give the wait a deadline. If it expires, tell the customer the order has not completed rather than sending them into an install that cannot succeed. Their payment is safe and the order completes server-side.

### Paying with SmartPay instead of Stripe

SmartPay is a hosted checkout: the API returns a page for the customer to pay on, and your app never sees card details. Start the payment with a `redirectUrl` (`https` on the tenant website host, 50 characters or fewer), open `payment.uri` in `ASWebAuthenticationSession` or another secure system browser, keep `payment.orderID`, then wait for the order to settle.

```swift
let payment = try await sdk.paymentsRepository.startSmartPayPayment(
    transactionType: .buy,
    packageTypeId: packages[0].packageTypeID,
    iccid: nil,
    loyaltyPointsAmount: nil,
    redirectUrl: "https://your-tenant-host.example/checkout/return"
)

switch await sdk.ordersRepository.awaitSettlement(orderUUID: payment.orderID!) {
case .fulfilled(let order): print(order.activationCode ?? "")
case .failed(let order): print(order?.paymentStatus ?? order?.orderStatus ?? "")
case .pending: break
}
```

`awaitSettlement` checks the order's status roughly every 3 seconds for about 2 minutes and returns an [`OrderSettlement`](#ordersettlement), or `.pending` when polling stopped without a settled answer: the order may still be pending, every status check may have failed, or the task was cancelled. Treat `.pending` as unknown, not as unpaid, and check the order again later. Each check reads only the order's status; the full `OrderDetail` is fetched once the order has settled. The `awaitSettlement(orderUUID:interval:timeout:sleep:)` overload takes your own interval, deadline and sleep function; if the sleep throws (for example because the task was cancelled) polling stops and it returns `.pending`. The eSIM list is cached for 24 hours and a purchase or top-up does not refresh it, so once the order has settled read it with `fetchEsims(archivedEsims: false, forceRefresh: true)`.

## 6c. Installing the eSIM

The SDK hands you the credentials; iOS does the install. You need three things.

**1. The entitlement.** eSIM installation requires `com.apple.CommCenter.fine-grained` with the `public-cellular-plan` value, which Apple grants on request for your app's bundle ID. Without it the API below does nothing. Request it early — it is not instant. Until it is granted, use [Apple's install link](#without-the-entitlement-apples-install-link) instead.

```xml
<key>com.apple.CommCenter.fine-grained</key>
<array>
    <string>public-cellular-plan</string>
</array>
```

**2. A compatibility check**, so you do not offer installation on a device that cannot do it:

```swift
import CoreTelephony

let canInstall = CTCellularPlanProvisioning().supportsEmbeddedSIM
```

**3. The install itself**, using the order's credentials:

```swift
let request = CTCellularPlanProvisioningRequest()
request.address = order.smDpAddress ?? ""
request.matchingID = order.activationCode
CTCellularPlanProvisioning().addPlan(with: request) { result in
    // .success, .fail, .unknown — iOS shows its own system UI during this
}
```

Always offer a manual fallback as well. Render `order.qrCode` as a QR image for scanning on another device, and show `smDpAddress` and `activationCode` as text so the customer can type them into Settings. Some customers install on a second phone, and some devices refuse the direct install.

### Without the entitlement: Apple's install link

On iOS 17.4 and newer your app can open Apple's eSIM install link. It needs no entitlement. The phone leaves your app and shows its own install screen.

```swift
guard let address = order.smDpAddress,
      let code = order.activationCode else { return }

let link = "https://esimsetup.apple.com/esim_qrcode_provisioning?carddata=LPA:1$\(address)$\(code)"
if let url = URL(string: link) {
    await UIApplication.shared.open(url)
}
```

The `carddata` value is what a printed eSIM QR code holds: the literal `LPA:1`, the SM-DP+ address and the activation code, separated by `$`.

Your app is not told whether the install finished, so keep the QR code and the text credentials on screen as well. On iOS versions older than 17.4, show the manual fallback only.

## 6d. Signing out

```swift
try sdk.authRepository.logout()
```

`logout()` is synchronous. It clears the session and every cached read, so one customer's eSIMs and orders are never readable by the next person to sign in on that device. The SDK also empties the cache on `deleteAccount()`, when a refresh is rejected, when `login`, `loginWithProvider` or `refreshSession` returns a different customer, and when the default session is replaced or cleared through `sdk.sessionProvider`. A read that was still on its way at that moment is returned to its caller but not stored.

If your app keeps the session in its own `SessionProvider` and swaps customers without calling `logout()`, call `await sdk.clearAllCaches()` yourself at that point.

## 7. Error handling

Every method is one of three kinds, and each kind fails the same way.

| Kind | Methods | What you get |
|---|---|---|
| Cached read | `fetchX(...)` | The newest data available: fresh, or the cached copy if the refresh failed. Throws `SdkError` only when there is no data at all |
| Cached read | `fetchXResult(...)` | Never throws. Returns `RepositoryResult<T>`: the value, `isStale` (the value is an old cached copy) and `failure` (why the refresh failed) |
| Uncached read, or any write | one method | The result, or it throws `SdkError` |

Pick by need: the plain method when an old copy is fine and you only care about "nothing at all"; the `Result` method when the screen should say "can't refresh, showing saved data". No method returns an empty list, `nil` or `false` to mean it failed. An empty list from a plain read is what the server sent. A cached empty list is data like any other: when the refresh fails, the plain read returns it and the `Result` read returns it with `isStale` set. The theme reads return `nil` when the server has no theme for that page or destination, which is not a failure.

```swift
do {
    let esims = try await sdk.esimsRepository.fetchEsims(archivedEsims: false)
    show(esims)
} catch let error as SdkError {
    showError(error.errorDescription)
}

let result = await sdk.esimsRepository.fetchEsimsResult(archivedEsims: false)
show(result.value)
if result.isStale { showBanner("Showing saved eSIMs") }
if let failure = result.failure { log(failure.debugDescription) }
```

Cancelling the task that makes a call cancels the request. A plain method or a write then throws `CancellationError`, not an `SdkError`, and a cached copy is not returned in its place. A `Result` method cannot throw, so it reports the cancellation as its `failure` (`SdkError.unknown` wrapping `CancellationError`). If an expired cached copy exists it is returned as the value with `isStale` set; otherwise there is no value.

`SdkError` cases:

| Case | Meaning |
|---|---|
| `apiError(statusCode:message:apiCode:)` | The server answered with an error. `message` is the backend's text, `apiCode` its machine-readable code when it sends one |
| `decodingError(Error)` | The response could not be read |
| `authenticationRequired` | Signed out: the refresh or the token hook failed, or the call needs a signed-in customer |
| `noInternetConnection` | No connection. `error.isOffline` is `true` |
| `invalidURL` | The request address could not be built |
| `unknown(Error)` | Anything else, with the original error inside |

Every failure a repository method reports is an `SdkError`; the one other thing a call can throw is `CancellationError`. That includes a request body that cannot be encoded and an error thrown by your own `SessionProvider` or `StorageProvider`, both of which arrive as `unknown`.

An eSIM update succeeds on any 2xx answer, whatever the wording or language of the confirmation. An update the server refuses comes back as `apiError` with the server's status (`400`) and message.

When the API names the reason for a failure it sends a machine-readable `code` in the error body, for example `invalid_code`, `phone_verification_required`, the `gift_card_*` verdicts or, from the token endpoint, `email_not_verified`. It rides along on `apiError` and is exposed through `error.apiCode` (the raw string) and `error.hasApiCode(.invalidCode)` (the `ApiErrorCode` enum, which lists the codes the SDK knows). Branch on the code, show `errorDescription` to the customer — the API translates it.

The token endpoint reports an unverified email as `invalid_grant` with the description "Email not verified, new verification email sent."; `error.isEmailNotVerified` recognises that (and a future `email_not_verified` code) so you can show the code entry instead of a login error.

A `403` whose body carries a `code` (for example `phone_verification_required` or `redemption_blocked`) is a business rule, not a session problem, so the SDK does not refresh the token for it and does not resend the request; it is thrown straight back after one request so you can act on the code. Some of these rejections are counted by the server, which is why the SDK never replays them.

Two descriptions, and the difference matters: **`errorDescription`** is safe to show a customer, **`debugDescription`** carries the technical detail — for a decoding failure it names the field and its coding path. Log the second, display the first.

## 8. Caching

Cached reads keep their responses in memory. Each one takes `forceRefresh` (default `false`, so a fresh cached copy is returned without a request) and `cacheTTL` in seconds, whose default depends on the data:

| Data | Default `cacheTTL` |
|---|---|
| Countries, popular countries | 24 hours |
| eSIM list | 24 hours |
| eSIM details | 5 minutes |
| FAQs, terms, privacy | 24 hours |
| Store review prompt | 24 hours |
| Packages, top-up packages, stock check | 1 hour |
| Promos, localization, themes, Kreds balance | 1 hour |
| Order list and order pages | 10 minutes |
| Order details | 5 minutes |

`fetchKredsBalance` and `fetchKredsBalanceResult` default to `forceRefresh: true`, so a balance is fetched every time unless you ask for the cached one. A plain read and its `Result` twin share one cache entry. An expired entry is kept so a failed refresh can still return it. Writes invalidate what they affect: changing an eSIM drops that eSIM's cached details and every cached eSIM list. Each cached repository has `invalidateCache()`, and `sdk.clearAllCaches()` empties everything. The SDK empties the cache itself when the customer signs out or changes (see [Signing out](#6d-signing-out)). `SdkConfig(enableCaching: false)` turns the cache off.

## 9. Repository reference

Every method below is reachable as `sdk.<repository>.<method>`. 95 methods across 18 repositories. Each row shows the form you call, with its default arguments. Cached reads also accept a `cacheTTL: TimeInterval` you can pass to override the lifetime shown in section 8.

### AuthRepository

Sign in, sign up, tokens, password reset, email verification and account deletion.  
Access: `sdk.authRepository`

| Method | Signature |
|---|---|
| `changePassword` | `func changePassword(email: String, currentPassword: String, newPassword: String) async throws -> ChangePasswordResponse` |
| `deleteAccount` | `func deleteAccount() async throws -> DeleteAccountResponse` |
| `forgotPassword` | `func forgotPassword(email: String) async throws -> ForgotPasswordResponse` |
| `login` | `func login(email: String, password: String) async throws -> SignInCustomerResponse` |
| `loginWithProvider` | `func loginWithProvider(firstName: String, lastName: String, fullName: String, email: String, provider: AuthProvider, providerAccountId: String, idToken: String) async throws -> SignInCustomerResponse` |
| `logout` | `func logout() throws` |
| `refreshSession` | `func refreshSession() async throws -> SignInCustomerResponse` |
| `register` | `func register(request: RegisterCustomerRequest) async throws -> RegisterCustomerResponse` |
| `resetPassword` | `func resetPassword(email: String, token: String, newPassword: String) async throws -> ChangePasswordResponse` |
| `verifyEmail` | `func verifyEmail(email: String?, token: String?, code: String?, orderUUID: String?) async throws -> VerifyEmailResponse` |

`logout()` is synchronous and also empties the cache. `refreshSession()` uses the same single refresh as automatic renewal (the token hook when one is set); a rejected refresh (400, 401 or 403) calls `onAuthenticationFailed()` and throws the backend's `apiError`, so its message can be shown; a failing token hook throws `authenticationRequired`; a network or server failure keeps the session and throws that error. `fetchOrder` asks again, up to five times, when the order is still pending or its reply cannot be read yet.

The confirmation email carries a link and a 6-digit code; pass `token` for the link or `code` for what the customer typed, and leave the other nil. A `400` with code `invalid_code` is a wrong code, `code_expired` means a fresh code has already been emailed.

### UserRepository

The customer's profile and preferences.  
Access: `sdk.userRepository`

| Method | Signature |
|---|---|
| `fetchProfile` | `func fetchProfile() async throws -> User` |
| `fetchUserLocation` | `func fetchUserLocation() async throws -> UserLocationResponse` |
| `updatePreferences` | `func updatePreferences(_ request: UpdateCustomerPreferencesRequest) async throws -> User` |
| `updateProfile` | `func updateProfile(_ request: UpdateCustomerRequest) async throws -> UpdateCustomerResponse` |

### PhoneVerificationRepository

Verifying the customer's phone number by a one-time code sent over SMS or WhatsApp. `User.phoneVerified` tells you whether it is needed; the Visa rewards endpoints refuse a customer without a verified phone with `403` and code `phone_verification_required`. Changing the phone number in the profile resets `phoneVerified` to `false`.  
Access: `sdk.phoneVerificationRepository`

| Method | Signature |
|---|---|
| `sendCode` | `func sendCode(phoneNumber: String, channel: PhoneOtpChannel) async throws -> PhoneOtpSendResponse` |
| `verifyCode` | `func verifyCode(_ code: String) async throws -> PhoneOtpVerifyResponse` |

The code lasts 10 minutes. After `verifyCode` succeeds, re-fetch the customer. Codes to branch on: `phone_already_verified` (`409`, the number belongs to another account), `invalid_code`, `no_pending_verification` (the code expired, send again), `too_many_requests` (`429`), `provider_error`. A `404` means the tenant has phone verification switched off.

### CountriesRepository

Destination browsing and search.  
Access: `sdk.countriesRepository`

| Method | Signature |
|---|---|
| `fetchAllCountries` | `func fetchAllCountries(forceRefresh: Bool = false) async throws -> [Country]` |
| `fetchAllCountriesResult` | `func fetchAllCountriesResult(forceRefresh: Bool = false) async -> RepositoryResult<[Country]>` |
| `fetchPopularCountries` | `func fetchPopularCountries(forceRefresh: Bool = false) async throws -> [Country]` |
| `fetchPopularCountriesResult` | `func fetchPopularCountriesResult(forceRefresh: Bool = false) async -> RepositoryResult<[Country]>` |
| `invalidateCache` | `func invalidateCache() async` |
| `searchCountries` | `func searchCountries(searchTerm: String) async throws -> [Country]` |

### PackagesRepository

Data packages for a destination, top-up packages for an existing eSIM, and stock checks.  
Access: `sdk.packagesRepository`

| Method | Signature |
|---|---|
| `fetchCheckStockForPackage` | `func fetchCheckStockForPackage(packageTypeId: Int, forceRefresh: Bool = false) async throws -> CheckStockResponse` |
| `fetchCheckStockForPackageResult` | `func fetchCheckStockForPackageResult(packageTypeId: Int, forceRefresh: Bool = false) async -> RepositoryResult<CheckStockResponse?>` |
| `fetchPackagesForCountry` | `func fetchPackagesForCountry(countryCode: String?, countryNameSlug: String, promoCode: String? = nil, forceRefresh: Bool = false) async throws -> PackageResponse` |
| `fetchPackagesForCountryResult` | `func fetchPackagesForCountryResult(countryCode: String?, countryNameSlug: String, promoCode: String? = nil, forceRefresh: Bool = false) async -> RepositoryResult<PackageResponse?>` |
| `fetchPackagesForTopUpEsim` | `func fetchPackagesForTopUpEsim(iccid: String, forceRefresh: Bool = false) async throws -> [Package]` |
| `fetchPackagesForTopUpEsimResult` | `func fetchPackagesForTopUpEsimResult(iccid: String, forceRefresh: Bool = false) async -> RepositoryResult<[Package]>` |
| `invalidateCache` | `func invalidateCache() async` |

`promoCode` prices the packages with that promo code (`promo_code` is sent only when it is non-empty). Promo-coded lists are cached separately from the plain list for the same destination.

### EsimsRepository

The customer's eSIMs and everything you can change about one.  
Access: `sdk.esimsRepository`

| Method | Signature |
|---|---|
| `fetchEsimDetails` | `func fetchEsimDetails(iccid: String, includeBase64QrCode: Bool = false, forceRefresh: Bool = false) async throws -> Esim` |
| `fetchEsimDetailsResult` | `func fetchEsimDetailsResult(iccid: String, includeBase64QrCode: Bool = false, forceRefresh: Bool = false) async -> RepositoryResult<Esim?>` |
| `fetchEsims` | `func fetchEsims(archivedEsims: Bool, showLegacy: Bool? = nil, isPrimary: Bool? = nil, includeBase64QrCode: Bool = false, forceRefresh: Bool = false) async throws -> [Esim]` |
| `fetchEsimsResult` | `func fetchEsimsResult(archivedEsims: Bool, showLegacy: Bool? = nil, isPrimary: Bool? = nil, includeBase64QrCode: Bool = false, forceRefresh: Bool = false) async -> RepositoryResult<[Esim]>` |
| `invalidateCache` | `func invalidateCache() async` |
| `updateEsimArchivedStatus` | `func updateEsimArchivedStatus(status: Bool, iccid: String) async throws` |
| `updateEsimAutoTopUpStatus` | `func updateEsimAutoTopUpStatus(status: Bool, iccid: String) async throws` |
| `updateEsimName` | `func updateEsimName(customName: String, iccid: String) async throws` |
| `updateEsimPrimaryStatus` | `func updateEsimPrimaryStatus(status: Bool, iccid: String) async throws` |

The four updates return nothing when the server accepts the change (any 2xx answer) and throw `SdkError` when it does not: a refused change is `apiError` with the server's status (`400`) and message.

### OrdersRepository

Order history, a single order's full detail, waiting for a hosted-checkout order to settle, and conversion tracking.  
Access: `sdk.ordersRepository`

| Method | Signature |
|---|---|
| `awaitSettlement` | `func awaitSettlement(orderUUID: String) async -> OrderSettlement` |
| `fetchInvoice` | `func fetchInvoice(orderUUID: String) async throws -> Data` |
| `fetchOrder` | `func fetchOrder(orderUUID: String, forceRefresh: Bool = false) async throws -> OrderDetail` |
| `fetchOrderResult` | `func fetchOrderResult(orderUUID: String, forceRefresh: Bool = false) async -> RepositoryResult<OrderDetail?>` |
| `fetchOrders` | `func fetchOrders(forceRefresh: Bool = false, withLoyaltyPoints: Bool) async throws -> [Order]` |
| `fetchOrdersPage` | `func fetchOrdersPage(limit: Int = 100, offset: Int = 0, withLoyaltyPoints: Bool, forceRefresh: Bool = false) async throws -> OrdersPage` |
| `fetchOrdersPageResult` | `func fetchOrdersPageResult(limit: Int = 100, offset: Int = 0, withLoyaltyPoints: Bool, forceRefresh: Bool = false) async -> RepositoryResult<OrdersPage>` |
| `fetchOrdersResult` | `func fetchOrdersResult(forceRefresh: Bool = false, withLoyaltyPoints: Bool) async -> RepositoryResult<[Order]>` |
| `invalidateCache` | `func invalidateCache() async` |
| `trackedOrder` | `func trackedOrder(orderUUID: String) async throws` |

`fetchOrdersPage` and `fetchOrdersPageResult` read one page of the order list; `hasMore` on the page says whether to ask for the next `offset`. `trackedOrder` throws when the backend does not record the conversion; it is safe to call again.

### PaymentsRepository

Creating a payment, starting a SmartPay hosted checkout, quoting a loyalty-point spend, listing saved cards and paying with one, and adding, verifying and removing a card.  
Access: `sdk.paymentsRepository`

| Method | Signature |
|---|---|
| `createPaymentMethodSetupIntent` | `func createPaymentMethodSetupIntent() async throws -> PaymentMethodSetupIntent` |
| `deletePaymentMethod` | `func deletePaymentMethod(_ paymentMethodID: String) async throws -> DeletePaymentMethodResponse` |
| `fetchPayment` | `func fetchPayment(transactionType: TransactionType, packageTypeId: Int, iccid: String?, autoTopUp: Bool, savePaymentDetail: Bool, loyaltyPointsAmount: Double?) async throws -> PaymentData` |
| `fetchPaymentMethods` | `func fetchPaymentMethods(discountCode: String?) async throws -> [SavedPaymentMethod]` |
| `payWithStoredPaymentMethod` | `func payWithStoredPaymentMethod(_ paymentMethodID: String, transactionType: TransactionType, packageTypeId: Int, iccid: String?) async throws -> PaymentData` |
| `sendKredsQuote` | `func sendKredsQuote(packageTypeId: Int, loyaltyPointsAmount: Double) async throws -> KredsQuoteResponse` |
| `startSmartPayPayment` | `func startSmartPayPayment(transactionType: TransactionType, packageTypeId: Int, iccid: String?, loyaltyPointsAmount: Double?, redirectUrl: String) async throws -> PaymentData` |
| `verifyPaymentMethod` | `func verifyPaymentMethod(_ paymentMethodID: String, discountCode: String) async throws -> SavedPaymentMethod` |

Partner-card offers add a discount code to three of these. `fetchPaymentMethods(discountCode: nil)` lists every saved card and `fetchPaymentMethods(discountCode: "EXAMPLE10")` only the cards eligible for that code, `payWithStoredPaymentMethod(_:transactionType:packageTypeId:iccid:discountCode:)` pays with a saved card and applies the code, and `verifyPaymentMethod` checks a card the customer has just added. Adding a card is a three-step handoff: `createPaymentMethodSetupIntent` returns the Stripe client secret, your app confirms the setup intent with Stripe's SDK, and `verifyPaymentMethod(_:discountCode:)` reports back the card's details once the backend has attached it. Verification throws `SdkError.apiError` with status 400 when the card is saved but not eligible for the code, and 404 when the payment method is not attached to this customer; the `message` carries the backend's `detail`, written for the customer. `deletePaymentMethod` returns the backend's confirmation, `DeletePaymentMethodResponse(detail: "Payment method removed.")`, and throws `apiError` with status 404 for a card that is not the customer's.

### PromoCodeRepository

Applying and releasing a promotional code.  
Access: `sdk.promoCodeRepository`

| Method | Signature |
|---|---|
| `applyPromocode` | `func applyPromocode(code: String) async throws -> PromoCodeResponse` |
| `deletePromocode` | `func deletePromocode() async throws -> PromoCodeResponse` |
| `fetchPromocode` | `func fetchPromocode() async throws -> PromoCodeResponse` |

`deletePromocode()` releases the promo code applied to the customer; the backend knows which one, so it takes no argument.

### VouchersRepository

Redeeming a voucher code or an InComm gift-card PIN.  
Access: `sdk.vouchersRepository`

| Method | Signature |
|---|---|
| `previewGiftCard` | `func previewGiftCard(pin: String) async throws -> GiftCardPreviewResponse` |
| `redeemGiftCard` | `func redeemGiftCard(request: GiftCardRedeemRequest) async throws -> GiftCardRedeemResponse` |
| `redeemVoucher` | `func redeemVoucher(code: String) async throws -> VoucherRedeemResponse` |

`previewGiftCard` is read-only and repeatable: it returns the package the PIN unlocks. `redeemGiftCard` spends the card. A signed-in customer sends only the `pin`; a guest also sends `firstName`, `lastName`, `email` and `marketingOptIn`. The response is either a 200 (`isRedeemed`, with `orderUUID` and `package`) or a 201 for a new or unverified customer (`awaitsEmailVerification`): the card is redeemed and the order exists, but the eSIM is delivered after the emailed code is verified through `AuthRepository.verifyEmail`. Send `Accept-Language` and `Accept-Currency` through `customHeadersProvider`; the first drives the confirmation email, the second sets a new customer's currency. A 400 is InComm's verdict on the card and carries one of the `gift_card_*` codes in `ApiErrorCode`, so show its `errorDescription` on the PIN field; 404 `gift_card_not_available` means the tenant has no gift cards, and 409 or 503 mean try again shortly.

### LoyaltyRepository

Kreds and Mokafaa balances and transactions.  
Access: `sdk.loyaltyRepository`

| Method | Signature |
|---|---|
| `fetchKredsBalance` | `func fetchKredsBalance(forceRefresh: Bool = true) async throws -> KredsLoyaltyBalanceResponse` |
| `fetchKredsBalanceResult` | `func fetchKredsBalanceResult(forceRefresh: Bool = true) async -> RepositoryResult<KredsLoyaltyBalanceResponse?>` |
| `initiateOtp` | `func initiateOtp(purpose: MokafaaOtpPurpose) async throws -> MokafaaOtpInitiateResponse` |
| `invalidateCache` | `func invalidateCache() async` |
| `validateOtp` | `func validateOtp(sessionId: String, otp: String, points: Int? = nil) async throws -> MokafaaOtpValidateResponse` |

### NotificationRepository

Push and email notification settings.  
Access: `sdk.notificationRepository`

| Method | Signature |
|---|---|
| `fetchNotificationSettings` | `func fetchNotificationSettings() async throws -> [NotificationSettings]` |
| `updateNotificationSettings` | `func updateNotificationSettings(settings: [NotificationSettings]) async throws` |

### ThemeRepository

Server-driven imagery and colour for a page or destination.  
Access: `sdk.themeRepository`

| Method | Signature |
|---|---|
| `fetchDestinationTheme` | `func fetchDestinationTheme(countryCode: String, forceRefresh: Bool = false) async throws -> ThemeDestination?` |
| `fetchDestinationThemeResult` | `func fetchDestinationThemeResult(countryCode: String, forceRefresh: Bool = false) async -> RepositoryResult<ThemeDestination?>` |
| `fetchPageTheme` | `func fetchPageTheme(page: String, forceRefresh: Bool = false) async throws -> ThemePage?` |
| `fetchPageThemeResult` | `func fetchPageThemeResult(page: String, forceRefresh: Bool = false) async -> RepositoryResult<ThemePage?>` |
| `invalidateCache` | `func invalidateCache() async` |

A `nil` theme means the server has none for that page or destination; it is not a failure.

### FaqAndSupportRepository

Destination FAQs, plus the localised terms, privacy and help-centre documents.  
Access: `sdk.faqAndSupportRepository`

| Method | Signature |
|---|---|
| `fetchDestinationFaqs` | `func fetchDestinationFaqs(countryNameSlug: String, forceRefresh: Bool = false) async throws -> [Faq]` |
| `fetchDestinationFaqsResult` | `func fetchDestinationFaqsResult(countryNameSlug: String, forceRefresh: Bool = false) async -> RepositoryResult<[Faq]>` |
| `fetchFaqs` | `func fetchFaqs(language: String, forceRefresh: Bool = false) async throws -> ContentDocument` |
| `fetchFaqsResult` | `func fetchFaqsResult(language: String, forceRefresh: Bool = false) async -> RepositoryResult<ContentDocument?>` |
| `fetchPrivacy` | `func fetchPrivacy(language: String, forceRefresh: Bool = false) async throws -> ContentDocument` |
| `fetchPrivacyResult` | `func fetchPrivacyResult(language: String, forceRefresh: Bool = false) async -> RepositoryResult<ContentDocument?>` |
| `fetchTerms` | `func fetchTerms(language: String, forceRefresh: Bool = false) async throws -> ContentDocument` |
| `fetchTermsResult` | `func fetchTermsResult(language: String, forceRefresh: Bool = false) async -> RepositoryResult<ContentDocument?>` |
| `invalidateCache` | `func invalidateCache() async` |

### MarketingRepository

The marketing promos shown on the home carousel and their detail pages, localised by `accept-language`.  
Access: `sdk.marketingRepository`

| Method | Signature |
|---|---|
| `fetchPromos` | `func fetchPromos(language: String, forceRefresh: Bool = false) async throws -> [Promo]` |
| `fetchPromosResult` | `func fetchPromosResult(language: String, forceRefresh: Bool = false) async -> RepositoryResult<[Promo]>` |
| `invalidateCache` | `func invalidateCache() async` |

### LocalizationRepository

The currencies and languages this brand supports, so an app can add one without a release.  
Access: `sdk.localizationRepository`

| Method | Signature |
|---|---|
| `fetchLocalization` | `func fetchLocalization(include: LocalizationInclude? = nil, forceRefresh: Bool = false) async throws -> Localization` |
| `fetchLocalizationResult` | `func fetchLocalizationResult(include: LocalizationInclude? = nil, forceRefresh: Bool = false) async -> RepositoryResult<Localization>` |
| `invalidateCache` | `func invalidateCache() async` |

Pass `include: .currencies` or `include: .languages` to fetch one list; the other comes back empty. With no `include` you get both. The call needs no sign-in, and sends the customer's token when there is one. When a refresh fails, `fetchLocalization` returns the last cached value if there is one and throws if there is none; `fetchLocalizationResult` never throws and returns an empty `Localization` with the failure when nothing is cached. The cache is in memory only, so keep your own last good list if the app must work offline.

### VisaRewardsRepository

Visa cardholder reward validation and redemption.  
Access: `sdk.visaRewardsRepository`

| Method | Signature |
|---|---|
| `fetchVisaReward` | `func fetchVisaReward(isEU: Bool) async throws -> VisaRewardResponse` |
| `fetchVisaValidation` | `func fetchVisaValidation(token: String) async throws -> VisaValidateResponse` |
| `redeemVisaReward` | `func redeemVisaReward(token: String, rewardCode: String, iccid: String?) async throws -> RedeemVisaResponse` |

`rewardCode` is the reward the customer picked, sent as `reward_type`. Pass the `iccid` of the eSIM to top up, or `nil` for a new eSIM.

### StoreReviewRepository

Whether to ask this customer for an App Store review.  
Access: `sdk.storeReviewRepository`

| Method | Signature |
|---|---|
| `fetchStoreReview` | `func fetchStoreReview(forceRefresh: Bool = false) async throws -> StoreReviewResponse` |
| `fetchStoreReviewResult` | `func fetchStoreReviewResult(forceRefresh: Bool = false) async -> RepositoryResult<StoreReviewResponse?>` |
| `invalidateCache` | `func invalidateCache() async` |

## 9b. Supporting types

These are declared outside the model layer but you will meet them in signatures.

### `RepositoryResult<Value>`

What every `…Result` method returns. These methods never throw.

| Property | Type | Meaning |
|---|---|---|
| `value` | `Value` | The data. Present even when the call failed, if a stale cache could serve it |
| `isStale` | `Bool` | `true` when `value` came from the cache because the refresh failed, rather than from the network |
| `failure` | `SdkError?` | Why the network call failed, or `nil` if it did not |

### `TokenRefresher` and `RefreshedTokens`

The optional token hook passed to `EsimplifiedSdk.initialize`. See [Renewing tokens through your own server](#renewing-tokens-through-your-own-server).

| Property of `RefreshedTokens` | Type | Meaning |
|---|---|---|
| `accessToken` | `String` | The new access token. An empty string signs the customer out |
| `refreshToken` | `String` | The new refresh token, saved with the access token |
| `expiresInSeconds` | `Int` | Seconds until the access token expires |

### `SdkEnvironment`

Enum: `staging`, `testing`, `production`. Selects the API host together with `clientName`.

### `AuthState`

Enum describing the session: `authenticated(accessToken:refreshToken:expiresAt:)` or `unauthenticated`. Exposes `isAuthenticated`, `accessToken`, `refreshToken` and `isExpired`.

### `AuthProvider`

Enum: `apple`, `google`. Used by `loginWithProvider`.

### `OrdersPage`

Returned by `fetchOrdersPage` and `fetchOrdersPageResult`.

| Property | Type | Meaning |
|---|---|---|
| `orders` | `[Order]` | This page of orders |
| `totalCount` | `Int` | Total across all pages, for a count or a progress indicator |
| `hasMore` | `Bool` | Whether another page exists — use it to decide whether to fetch the next offset |

### `EsimplifiedSDKVersion`

`EsimplifiedSDKVersion.version` is the SDK version string. Useful in bug reports and diagnostics.

## 9c. iOS and Android side by side

The same features on both SDKs, iOS 4.0.0 and Android 5.0.0. Names follow each platform's habits; parameters mean the same. "/ Result" means the method has a `Result` twin.

| Area | iOS 4.0.0 | Android 5.0.0 | Kind |
|---|---|---|---|
| Sign-in | `login(email:password:)` | `login(email, password)` | write |
| Sign-in | `loginWithProvider(...)`, Apple or Google | `signInWithGoogle(...)` | write |
| Sign-in | `refreshSession()` | `loginWithRefreshToken(refreshToken)` | write |
| Sign-in | `register(request:)` | `register(email, password, ...)` | write |
| Sign-in | `forgotPassword(email:)` | `forgotPassword(email)` | write |
| Sign-in | `resetPassword(email:token:newPassword:)` | `resetPassword(email, token, newPassword)` | write |
| Sign-in | `changePassword(email:currentPassword:newPassword:)` | `changePassword(currentPassword, newPassword)` | write |
| Sign-in | `verifyEmail(...)` | `verifyEmail(...)` | write |
| Sign-in | `deleteAccount()` | `deleteProfile()` | write |
| Sign-in | `logout()` | `logout()` | write |
| Profile | `fetchProfile()` | `fetchProfile()` | read |
| Profile | `updateProfile(_:)` | `updateProfile(firstName, lastName, phoneNumber, email, password)` | write |
| Profile | `updatePreferences(_:)` | `updatePreferences(language, currency)` | write |
| Profile | `fetchUserLocation()` | `getUserLocation()` | read |
| Countries | `fetchAllCountries` / Result | `getCountries` / Result | cached read |
| Countries | `fetchPopularCountries` / Result | `getPopularCountries` / Result | cached read |
| Countries | `searchCountries(searchTerm:)` | `search(query)` | read |
| eSIMs | `fetchEsims(archivedEsims:...)` / Result | `getEsims`, `getActiveEsims`, `getArchivedEsims` / Result | cached read |
| eSIMs | `fetchEsimDetails(iccid:...)` / Result | `getEsimByIccid(iccid)` / Result | cached read |
| eSIMs | `updateEsimName`, `updateEsimAutoTopUpStatus`, `updateEsimArchivedStatus`, `updateEsimPrimaryStatus` | `updateEsim(iccid, name, isAutoTopUp, isArchived, isPrimary)` | write |
| Packages | `fetchPackagesForCountry(...)` / Result | `getPackagesPage(destination, promoCode)` / Result | cached read |
| Packages | `fetchPackagesForTopUpEsim(iccid:)` / Result | `getTopUpPackages(iccid)` / Result | cached read |
| Packages | `fetchCheckStockForPackage` / Result | `checkStock` / Result | cached read |
| Orders | `fetchOrders(withLoyaltyPoints:)` / Result | `getOrderHistory(withLoyaltyPoints)` / Result | cached read |
| Orders | `fetchOrdersPage` / Result | `getOrdersPage` / Result | cached read |
| Orders | `fetchOrder(orderUUID:)` / Result | `getOrderDetails(orderUuid)` / Result | cached read |
| Orders | `fetchInvoice(orderUUID:)` | `getOrderInvoice(orderUuid)` | read |
| Orders | `awaitSettlement(orderUUID:...)` | `awaitSettlement(orderUuid, ...)` | waits |
| Orders | `trackedOrder(orderUUID:)` | `trackOrder(orderUuid)` | write |
| Payments | `fetchPayment(...)` | `getPaymentIntent(request)` | write |
| Payments | `fetchPaymentMethods(discountCode:)` | `getPaymentMethods(discountCode)` | read |
| Payments | `deletePaymentMethod` | `deletePaymentMethod` | write |
| Payments | `createPaymentMethodSetupIntent` | `createPaymentMethodSetupIntent` | write |
| Payments | `verifyPaymentMethod` | `verifyPaymentMethod` | write |
| Payments | `payWithStoredPaymentMethod` | `payWithStoredPaymentMethod` | write |
| Payments | `startSmartPayPayment` | `startSmartPayPayment` | write |
| Payments | `sendKredsQuote` | `getKredsQuote` | read |
| Loyalty | `fetchKredsBalance` / Result | `getLoyaltyBalance` / Result | cached read, refreshes by default |
| Loyalty | `initiateOtp(purpose:)` | `initiateMokafaaOtp(purpose, platform)` | write |
| Loyalty | `validateOtp(...)` | `validateMokafaaOtp(...)` | write |
| Loyalty | none | `getMokafaaQuote` | read |
| Promo codes | `fetchPromocode()` | `getPromoCode()` | read |
| Promo codes | `applyPromocode(code:)` | `addPromoCode(code)` | write |
| Promo codes | `deletePromocode()` | `removePromoCode()` | write |
| Vouchers | `redeemVoucher(code:)` | `redeemVoucher(code)` | write |
| Vouchers | `previewGiftCard(pin:)` | `previewGiftCard(pin)` | write |
| Vouchers | `redeemGiftCard(request:)` | `redeemGiftCard(request)` | write |
| Visa rewards | `fetchVisaReward(isEU:)` | `getIframe(isEU)` | read |
| Visa rewards | `fetchVisaValidation(token:)` | `verify(token)` | read |
| Visa rewards | `redeemVisaReward(token:rewardCode:iccid:)` | `activate(token, rewardCode, iccid)` | write |
| Phone | `sendCode(phoneNumber:channel:)` | `sendCode(phoneNumber, channel)` | write |
| Phone | `verifyCode(_:)` | `verifyCode(code)` | write |
| Notifications | `fetchNotificationSettings()` | `getSettings()` | read |
| Notifications | `updateNotificationSettings(settings:)` | `updateSettings(settings)` | write |
| Content | `fetchTerms`, `fetchPrivacy`, `fetchFaqs` / Result | same names / Result | cached read |
| Content | `fetchDestinationFaqs` / Result | same / Result | cached read |
| Content | `fetchLocalization` / Result | same / Result | cached read |
| Content | `fetchPromos` / Result | same / Result | cached read |
| Content | `fetchPageTheme`, `fetchDestinationTheme` / Result | same / Result | cached read |
| Content | `fetchStoreReview(forceRefresh:cacheTTL:)` / Result | `fetchStoreReview(forceRefresh, cacheTTL)` / Result | cached read |

Every cached repository also has `invalidateCache()` on both. Model names differ by platform (`User` / `Customer`, `Esim` / `AssignedEsim`, `Package` / `PackagePlan`).

## 9d. HTTP endpoints behind each method

Which request each repository method sends. Use it to match SDK calls to your API logs, firewall rules and the backend's own documentation.

<!-- endpoints:start -->

Generated from the SDK source by `scripts/endpoints.py`. Every path is relative to the base URL for your environment.
A method with no row here makes no request of its own.

### AuthRepository endpoints

| Method | Request |
|---|---|
| `login` | `POST /auth/token/` |
| `loginWithProvider` | `POST /auth/token/` |
| `register` | `POST /api/v2/register/` |
| `forgotPassword` | `POST /api/v2/forgot-password/` |
| `resetPassword` | `POST /api/v2/customer/reset-password/` |
| `changePassword` | `POST /api/v2/customer/reset-password/` |
| `verifyEmail` | `POST /api/v2/verify-email/` |
| `refreshSession` | `POST /auth/token/` |
| `deleteAccount` | `DELETE /api/v2/customer/delete/` |

### CountriesRepository endpoints

| Method | Request |
|---|---|
| `fetchAllCountriesResult` | `GET /api/v2/countries/` |
| `fetchAllCountries` | `GET /api/v2/countries/` |
| `fetchPopularCountriesResult` | `GET /api/v2/countries/` |
| `fetchPopularCountries` | `GET /api/v2/countries/` |
| `searchCountries` | `GET /api/v2/search/` |

### EsimsRepository endpoints

| Method | Request |
|---|---|
| `fetchEsimsResult` | `GET /api/v2/customer/esims/` |
| `fetchEsims` | `GET /api/v2/customer/esims/` |
| `fetchEsimDetailsResult` | `GET /api/v2/customer/esims/{id}/details/` |
| `fetchEsimDetails` | `GET /api/v2/customer/esims/{id}/details/` |
| `updateEsimName` | `PUT /api/v2/customer/esims/{id}/` |
| `updateEsimAutoTopUpStatus` | `PUT /api/v2/customer/esims/{id}/` |
| `updateEsimArchivedStatus` | `PUT /api/v2/customer/esims/{id}/` |
| `updateEsimPrimaryStatus` | `PUT /api/v2/customer/esims/{id}/` |

### FaqAndSupportRepository endpoints

| Method | Request |
|---|---|
| `fetchDestinationFaqsResult` | `GET /api/v2/faqs/destinations/{id}/` |
| `fetchDestinationFaqs` | `GET /api/v2/faqs/destinations/{id}/` |
| `fetchTermsResult` | `GET /api/v2/terms/` |
| `fetchTerms` | `GET /api/v2/terms/` |
| `fetchPrivacyResult` | `GET /api/v2/privacy/` |
| `fetchPrivacy` | `GET /api/v2/privacy/` |
| `fetchFaqsResult` | `GET /api/v2/faqs/` |
| `fetchFaqs` | `GET /api/v2/faqs/` |

### LocalizationRepository endpoints

| Method | Request |
|---|---|
| `fetchLocalizationResult` | `GET /api/v2/localization/` |
| `fetchLocalization` | `GET /api/v2/localization/` |

### LoyaltyRepository endpoints

| Method | Request |
|---|---|
| `fetchKredsBalanceResult` | `GET /api/v2/customer/loyalty/` |
| `fetchKredsBalance` | `GET /api/v2/customer/loyalty/` |
| `initiateOtp` | `POST /api/v2/loyalty/mokafaa/otp/initiate/` |
| `validateOtp` | `POST /api/v2/loyalty/mokafaa/otp/validate/` |

### MarketingRepository endpoints

| Method | Request |
|---|---|
| `fetchPromosResult` | `GET /api/v2/marketing/` |
| `fetchPromos` | `GET /api/v2/marketing/` |

### NotificationRepository endpoints

| Method | Request |
|---|---|
| `fetchNotificationSettings` | `GET /api/v2/customer/notifications/` |
| `updateNotificationSettings` | `PATCH /api/v2/customer/notifications/` |

### OrdersRepository endpoints

| Method | Request |
|---|---|
| `fetchOrdersResult` | `GET /api/v2/customer/orders/` |
| `fetchOrders` | `GET /api/v2/customer/orders/` |
| `fetchOrdersPageResult` | `GET /api/v2/customer/orders/` |
| `fetchOrdersPage` | `GET /api/v2/customer/orders/` |
| `fetchInvoice` | `GET /api/v2/orders/{id}/invoice/` |
| `fetchOrderResult` | `GET /api/v2/customer/orders/{id}/` |
| `fetchOrder` | `GET /api/v2/customer/orders/{id}/` |
| `awaitSettlement` | `GET /api/v2/customer/orders/{id}/` |
| `trackedOrder` | `POST /api/v2/customer/orders/{id}/` |

### PackagesRepository endpoints

| Method | Request |
|---|---|
| `fetchPackagesForCountryResult` | `GET /api/v2/packages/` |
| `fetchPackagesForCountry` | `GET /api/v2/packages/` |
| `fetchPackagesForTopUpEsimResult` | `GET /api/v2/customer/esims/{id}/top-up/packages/` |
| `fetchPackagesForTopUpEsim` | `GET /api/v2/customer/esims/{id}/top-up/packages/` |
| `fetchCheckStockForPackageResult` | `GET /api/v2/check-stock/` |
| `fetchCheckStockForPackage` | `GET /api/v2/check-stock/` |

### PaymentsRepository endpoints

| Method | Request |
|---|---|
| `fetchPayment` | `POST /api/v2/payments/` |
| `startSmartPayPayment` | `POST /api/v2/payments/` |
| `sendKredsQuote` | `POST /api/v2/payments/quote/` |
| `fetchPaymentMethods` | `GET /api/v2/customer/payment-methods/` |
| `deletePaymentMethod` | `DELETE /api/v2/customer/payment-methods/{id}/` |
| `createPaymentMethodSetupIntent` | `POST /api/v2/customer/payment-methods/setup-intent/` |
| `verifyPaymentMethod` | `POST /api/v2/customer/payment-methods/verify/` |
| `payWithStoredPaymentMethod` | `POST /api/v2/payments/` |

### PhoneVerificationRepository endpoints

| Method | Request |
|---|---|
| `sendCode` | `POST /api/v2/customer/phone/otp/` |
| `verifyCode` | `POST /api/v2/customer/phone/otp/verify/` |

### PromoCodeRepository endpoints

| Method | Request |
|---|---|
| `fetchPromocode` | `GET /api/v2/customer/promotions/promo_code/` |
| `applyPromocode` | `POST /api/v2/customer/promotions/promo_code/` |
| `deletePromocode` | `DELETE /api/v2/customer/promotions/promo_code/` |

### StoreReviewRepository endpoints

| Method | Request |
|---|---|
| `fetchStoreReviewResult` | `GET /api/v2/reviews/` |
| `fetchStoreReview` | `GET /api/v2/reviews/` |

### ThemeRepository endpoints

| Method | Request |
|---|---|
| `fetchPageThemeResult` | `GET /api/v2/theme/` |
| `fetchPageTheme` | `GET /api/v2/theme/` |
| `fetchDestinationThemeResult` | `GET /api/v2/theme/` |
| `fetchDestinationTheme` | `GET /api/v2/theme/` |

### UserRepository endpoints

| Method | Request |
|---|---|
| `fetchProfile` | `GET /api/v2/customer/` |
| `updateProfile` | `PATCH /api/v2/customer/edit/` |
| `updatePreferences` | `PATCH /api/v2/customer/preferences/` |
| `fetchUserLocation` | `GET /api/v2/get_country/` |

### VisaRewardsRepository endpoints

| Method | Request |
|---|---|
| `fetchVisaReward` | `POST /api/v2/customer/promotions/iframe/` |
| `fetchVisaValidation` | `GET /api/v2/customer/promotions/validate/{id}/` |
| `redeemVisaReward` | `PATCH /api/v2/customer/promotions/validate/{id}/` |

### VouchersRepository endpoints

| Method | Request |
|---|---|
| `redeemVoucher` | `POST /api/v2/customer/promotions/voucher/` |
| `previewGiftCard` | `POST /api/v2/customer/promotions/gift-card/preview/` |
| `redeemGiftCard` | `POST /api/v2/customer/promotions/gift-card/redeem/` |

<!-- endpoints:end -->

## 10. Model reference

Every type the SDK returns or accepts, with its Swift properties and the JSON keys they map to. A `?` means the field can be absent or null.

### `ApiErrorResponse`

| Property | Type | JSON key |
|---|---|---|
| `error` | `String?` | `error` |
| `detail` | `String?` | `detail` |
| `message` | `String?` | `message` |
| `code` | `String?` | `code` |

### `ApiInvalid`

| Property | Type | JSON key |
|---|---|---|
| `message` | `String?` | `message` |

### `Author`

| Property | Type | JSON key |
|---|---|---|
| `name` | `String?` | `name` |
| `location` | `String?` | `location` |

### `ChangePasswordResponse`

| Property | Type | JSON key |
|---|---|---|
| `password_reset` | `Bool` | `password_reset` |

### `CheckStockResponse`

| Property | Type | JSON key |
|---|---|---|
| `stock` | `Bool` | `stock` |
| `package` | `Package?` | `package` |
| `promoCode` | `PromoCodeResponse?` | `promo_code` |

### `CompanyStats`

| Property | Type | JSON key |
|---|---|---|
| `reviewCount` | `Int` | `review_count` |
| `averageRating` | `String?` | `average_rating` |

### `ContentBlock`

Enum.

| Case | JSON value |
|---|---|
| `heading` | `heading` |
| `paragraph` | `paragraph` |
| `list` | `list` |
| `unknown` | `unknown` |

### `ContentDocument`

| Property | Type | JSON key |
|---|---|---|
| `language` | `String` | `language` |
| `id` | `String?` | `id` |
| `title` | `String?` | `title` |
| `description` | `String?` | `description` |
| `updatedAt` | `String?` | `updatedAt` |
| `blocks` | `[ContentBlock]` | `blocks` |
| `children` | `[ContentNode]` | `children` |

### `ContentList`

| Property | Type | JSON key |
|---|---|---|
| `ordered` | `Bool` | `ordered` |
| `marker` | `ContentListMarker?` | `marker` |
| `items` | `[ContentListItem]` | `items` |

### `ContentListItem`

| Property | Type | JSON key |
|---|---|---|
| `text` | `String` | `text` |
| `items` | `[ContentListItem]` | `items` |
| `ordered` | `Bool?` | `ordered` |
| `marker` | `ContentListMarker?` | `marker` |

### `ContentListMarker`

Enum.

| Case | JSON value |
|---|---|
| `decimal` | `decimal` |
| `alpha` | `alpha` |
| `bullet` | `bullet` |

### `ContentNode`

| Property | Type | JSON key |
|---|---|---|
| `id` | `String?` | `id` |
| `title` | `String?` | `title` |
| `description` | `String?` | `description` |
| `updatedAt` | `String?` | `updatedAt` |
| `blocks` | `[ContentBlock]` | `blocks` |
| `children` | `[ContentNode]` | `children` |

### `Country`

| Property | Type | JSON key |
|---|---|---|
| `countryName` | `String` | `country_name` |
| `countryNameSlug` | `String` | `country_name_slug` |
| `countryCode` | `String` | `country_code` |
| `countryFlag` | `String` | `country_flag` |
| `countryFlagCss` | `String` | `country_flag_css` |
| `isRegion` | `Bool` | `is_region` |
| `fromPrice` | `String?` | `from_price` |
| `currency` | `String?` | `currency` |
| `currencyObject` | `Currency?` | `currency_obj` |

### `CountryResponse`

| Property | Type | JSON key |
|---|---|---|
| `count` | `Int` | `count` |
| `next` | `String?` | `next` |
| `previous` | `String?` | `previous` |
| `countries` | `[Country]` | `results` |

### `Currency`

| Property | Type | JSON key |
|---|---|---|
| `symbol` | `String` | `symbol` |
| `iso` | `String` | `iso` |

### `CustomerEmail`

| Property | Type | JSON key |
|---|---|---|
| `email` | `String` | `email` |

### `DefaultFalse`

| Property | Type | JSON key |
|---|---|---|
| `wrappedValue` | `Bool` | `wrappedValue` |

### `DeleteAccountResponse`

| Property | Type | JSON key |
|---|---|---|
| `deleted` | `Bool` | `deleted` |

### `DeletePaymentMethodResponse`

| Property | Type | JSON key |
|---|---|---|
| `detail` | `String?` | `detail` |

### `DestinationFaqResponse`

| Property | Type | JSON key |
|---|---|---|
| `slug` | `String` | `slug` |
| `name` | `String` | `name` |
| `language` | `String` | `language` |
| `faqs` | `[Faq]` | `faqs` |

### `Esim`

| Property | Type | JSON key |
|---|---|---|
| `iccid` | `String` | `iccid` |
| `country` | `Country?` | `country` |
| `orderUUID` | `String?` | `order_uuid` |
| `androidSha` | `Bool` | `android_sha` |
| `archived` | `Bool` | `archived` |
| `orderNumber` | `String?` | `order_number` |
| `assignedDate` | `String` | `assigned_date` |
| `packageDetails` | `[PackageDetail]?` | `package_details` |
| `dataUsageRemainingBytes` | `Int` | `data_usage_remaining_bytes` |
| `dataUsageRemainingGigabytes` | `Double` | `data_usage_remaining_gigabytes` |
| `dateActivatedEpoch` | `Int?` | `date_activated_epoch` |
| `dateExpiryEpoch` | `Int?` | `date_expiry_epoch` |
| `daysLeftToExpiry` | `Int?` | `days_left_to_expiry` |
| `profile` | `EsimProfile?` | `profile` |
| `esimName` | `String?` | `esim_name` |
| `autoTopUp` | `Bool` | `auto_top_up` |
| `isPrimary` | `Bool` | `is_primary` |
| `isUniversal` | `Bool` | `is_universal` |
| `smDpAddress` | `String?` | `sm_dp_address` |
| `activationCode` | `String?` | `activation_code` |
| `qrCodeImageBase64` | `String?` | `qr_code_image_base64` |
| `esimProvider` | `String?` | `esim_provider` |

### `EsimInfo`

| Property | Type | JSON key |
|---|---|---|
| `iccid` | `String` | `iccid` |
| `country` | `String` | `country` |
| `matchingID` | `String` | `matching_id` |
| `androidSha` | `Bool` | `android_sha` |
| `smDpAddress` | `String` | `sm_dp_address` |
| `assignedDate` | `String` | `assigned_date` |
| `premium` | `Bool` | `premium` |
| `esimName` | `String?` | `esim_name` |
| `isUniversal` | `Bool` | `is_universal` |

### `EsimOrderState`

Enum.

| Case | JSON value |
|---|---|
| `buy` | `BUY` |
| `topUP` | `TOP UP` |
| `autoTopUp` | `AUTO TOP UP` |
| `complimentary` | `Complimentary` |

### `EsimProfile`

| Property | Type | JSON key |
|---|---|---|
| `state` | `String?` | `state` |
| `lastOperationDate` | `Int?` | `last_operation_date` |
| `activationCode` | `String?` | `activation_code` |
| `reuseRemainingCount` | `Int?` | `reuse_remaining_count` |
| `reuseEnabled` | `Bool?` | `reuse_enabled` |
| `ccRequired` | `Bool?` | `cc_required` |
| `releaseDate` | `Int?` | `release_date` |
| `stateMessage` | `String?` | `state_message` |
| `lastOperationDateUTC` | `String?` | `last_operation_date_utc` |
| `releaseDateUTC` | `String?` | `release_date_utc` |

### `EsimStatus`

Enum.

| Case | JSON value |
|---|---|
| `enabled` | `ENABLED` |
| `installed` | `INSTALLED` |
| `downloaded` | `DOWNLOADED` |
| `released` | `RELEASED` |
| `disabled` | `DISABLED` |
| `error` | `ERROR` |
| `deleted` | `DELETED` |

### `EsimsResponse`

| Property | Type | JSON key |
|---|---|---|
| `count` | `Int` | `count` |
| `next` | `String?` | `next` |
| `previous` | `String?` | `previous` |
| `esims` | `[Esim]` | `results` |

### `Faq`

| Property | Type | JSON key |
|---|---|---|
| `question` | `String` | `question` |
| `answer` | `String` | `answer` |

### `ForgotPasswordResponse`

| Property | Type | JSON key |
|---|---|---|
| `email` | `String?` | `email` |
| `detail` | `String?` | `detail` |
| `customerID` | `String?` | `customer_id` |

### `KredsLoyaltyBalanceResponse`

| Property | Type | JSON key |
|---|---|---|
| `totalLoyaltyPoints` | `Int` | `total_loyalty_points` |
| `totalLoyaltyPointsDetail` | `LoyaltyPointsDetail?` | `total_loyalty_points_detail` |

### `KredsQuoteNotice`

| Property | Type | JSON key |
|---|---|---|
| `code` | `String?` | `code` |
| `message` | `String?` | `message` |

### `KredsQuoteOrderCurrency`

| Property | Type | JSON key |
|---|---|---|
| `exchangeRateToUsd` | `String?` | `exchange_rate_to_usd` |
| `subtotal` | `String?` | `subtotal` |
| `packageDiscount` | `String?` | `package_discount` |
| `promoDiscount` | `String?` | `promo_discount` |
| `pointsApplied` | `String?` | `points_applied` |
| `total` | `String?` | `total` |
| `currency` | `Currency?` | `currency` |

### `KredsQuotePoints`

| Property | Type | JSON key |
|---|---|---|
| `requestedCents` | `Int?` | `requested_cents` |
| `appliedCents` | `Int?` | `applied_cents` |
| `appliedValue` | `KredsQuoteValue?` | `applied_value` |
| `appliedValueUsd` | `KredsQuoteValue?` | `applied_value_usd` |
| `appliedValuePreferred` | `KredsQuoteValue?` | `applied_value_preferred` |

### `KredsQuotePreferredPricing`

| Property | Type | JSON key |
|---|---|---|
| `total` | `String?` | `total` |
| `currency` | `Currency?` | `currency` |

### `KredsQuotePricing`

| Property | Type | JSON key |
|---|---|---|
| `orderCurrency` | `KredsQuoteOrderCurrency?` | `order_currency` |
| `usd` | `KredsQuoteUsdPricing?` | `usd` |
| `preferredCurrency` | `KredsQuotePreferredPricing?` | `preferred_currency` |

### `KredsQuoteRequest`

| Property | Type | JSON key |
|---|---|---|
| `package_type_id` | `Int` | `package_type_id` |
| `loyalty_points_amount` | `Double` | `loyalty_points_amount` |

### `KredsQuoteResponse`

| Property | Type | JSON key |
|---|---|---|
| `packageTypeID` | `Int?` | `package_type_id` |
| `currency` | `Currency?` | `currency` |
| `preferredCurrency` | `Currency?` | `preferred_currency` |
| `pricing` | `KredsQuotePricing?` | `pricing` |
| `points` | `KredsQuotePoints?` | `points` |
| `notices` | `[KredsQuoteNotice]?` | `notices` |

### `KredsQuoteUsdPricing`

| Property | Type | JSON key |
|---|---|---|
| `subtotal` | `String?` | `subtotal` |
| `packageDiscount` | `String?` | `package_discount` |
| `promoDiscount` | `String?` | `promo_discount` |
| `pointsApplied` | `String?` | `points_applied` |
| `total` | `String?` | `total` |
| `currency` | `Currency?` | `currency` |

### `KredsQuoteValue`

| Property | Type | JSON key |
|---|---|---|
| `amount` | `String?` | `amount` |
| `currency` | `Currency?` | `currency` |

### `Localization`

| Property | Type | JSON key |
|---|---|---|
| `defaultCurrency` | `String?` | `default_currency` |
| `currencies` | `[SupportedCurrency]` | `currencies` |
| `defaultLanguage` | `String?` | `default_language` |
| `languages` | `[SupportedLanguage]` | `languages` |

### `LocalizationInclude`

Enum.

| Case | Query value |
|---|---|
| `currencies` | `currencies` |
| `languages` | `languages` |

### `LocationDetails`

| Property | Type | JSON key |
|---|---|---|
| `country` | `String?` | `country` |
| `countryCode` | `String?` | `countryCode` |
| `city` | `String?` | `city` |
| `lat` | `Double?` | `lat` |
| `lon` | `Double?` | `lon` |
| `timezone` | `String?` | `timezone` |

### `LoyaltyPointsDetail`

| Property | Type | JSON key |
|---|---|---|
| `amount` | `String` | `amount` |
| `amountLocalCurrency` | `String?` | `amount_local_currency` |
| `amountLocalCurrencyCents` | `Int?` | `amount_local_currency_cents` |
| `currency` | `Currency?` | `currency` |
| `original` | `LoyaltyPointsOriginal?` | `original` |

### `LoyaltyPointsOriginal`

| Property | Type | JSON key |
|---|---|---|
| `amountUSD` | `String` | `amount_usd` |
| `currency` | `Currency?` | `currency` |

### `LoyaltyProvider`

Enum.

| Case | JSON value |
|---|---|
| `kreds` | `kreds` |
| `mokafaa` | `mokafaa` |

### `MokafaaElection`

| Property | Type | JSON key |
|---|---|---|
| `elected` | `Bool?` | `elected` |

### `MokafaaEnrollment`

| Property | Type | JSON key |
|---|---|---|
| `state` | `MokafaaEnrollmentState?` | `state` |
| `sessionExpiresAt` | `String?` | `session_expires_at` |

### `MokafaaEnrollmentState`

Enum.

| Case | JSON value |
|---|---|
| `completed` | `completed` |
| `pending` | `pending` |
| `expired` | `expired` |
| `elected` | `elected` |
| `notElected` | `not_elected` |

### `MokafaaOtpInitiateRequest`

| Property | Type | JSON key |
|---|---|---|
| `purpose` | `MokafaaOtpPurpose` | `purpose` |
| `platform` | `String` | `platform` |

### `MokafaaOtpInitiateResponse`

| Property | Type | JSON key |
|---|---|---|
| `sessionId` | `String?` | `session_id` |
| `expiresAt` | `String?` | `expires_at` |
| `maskedPhoneNumber` | `String?` | `masked_phone_number` |

### `MokafaaOtpPurpose`

Enum.

| Case | JSON value |
|---|---|
| `enrollment` | `enrollment` |
| `checkout` | `checkout` |

### `MokafaaOtpStatus`

Enum.

| Case | JSON value |
|---|---|
| `confirmed` | `confirmed` |
| `reversed` | `reversed` |
| `failed` | `failed` |

### `MokafaaOtpValidateRequest`

| Property | Type | JSON key |
|---|---|---|
| `sessionId` | `String` | `session_id` |
| `otp` | `String` | `otp` |
| `points` | `Int?` | `points` |
| `packageTypeId` | `Int?` | `package_type_id` |

### `MokafaaOtpValidateResponse`

| Property | Type | JSON key |
|---|---|---|
| `status` | `MokafaaOtpStatus?` | `status` |
| `pointsRedeemed` | `Int?` | `points_redeemed` |
| `pointsBalance` | `Int?` | `points_balance` |

### `NotificationSettings`

| Property | Type | JSON key |
|---|---|---|
| `type` | `String` | `type` |
| `enabled` | `Bool` | `enabled` |

### `Order`

| Property | Type | JSON key |
|---|---|---|
| `user` | `String` | `user` |
| `esim` | `EsimInfo?` | `esim` |
| `orderNumber` | `Int?` | `order_number` |
| `orderUUID` | `String` | `order_uuid` |
| `orderType` | `String` | `order_type` |
| `packageID` | `String` | `package_id` |
| `finalPrice` | `String?` | `final_price` |
| `conversionTracked` | `Bool` | `conversion_tracked` |
| `packageName` | `String` | `package_name` |
| `purchaseDate` | `String` | `purchase_date` |
| `purchasePrice` | `String?` | `purchase_price` |
| `discountCode` | `String` | `discount_code` |
| `discountAmount` | `String?` | `discount_amount` |
| `purchaseCurrency` | `String` | `purchase_currency` |
| `purchaseCurrencyObject` | `Currency?` | `purchase_currency_obj` |
| `paymentMethod` | `PaymentMethod` | `payment_method` |
| `purchaseCountry` | `PurchaseCountry?` | `purchase_country` |
| `packageTypeID` | `Int?` | `package_type_id` |
| `paymentStatus` | `String` | `payment_status` |
| `country` | `Country?` | `country` |
| `loyaltyPointsEarned` | `LoyaltyPointsDetail?` | `points_earned` |
| `loyaltyPointsSpent` | `LoyaltyPointsDetail?` | `points_spent` |

### `OrderDetail`

| Property | Type | JSON key |
|---|---|---|
| `iccid` | `String?` | `iccid` |
| `qrCode` | `String?` | `qr_code` |
| `smDpAddress` | `String?` | `sm_dp_address` |
| `activationCode` | `String?` | `activation_code` |
| `countryName` | `String?` | `country_name` |
| `countryCode` | `String?` | `country_code` |
| `country` | `Country?` | `country` |
| `orderNumber` | `Int` | `order_number` |
| `orderType` | `String` | `order_type` |
| `orderDate` | `String` | `order_date` |
| `orderStatus` | `String` | `order_status` |
| `paymentStatus` | `String?` | `payment_status` |
| `purchasePrice` | `String?` | `purchase_price` |
| `transactionId` | `String?` | `transaction_id` |
| `purchaseCurrency` | `String` | `purchase_currency` |
| `purchaseCurrencyObject` | `Currency?` | `purchase_currency_obj` |
| `packageName` | `String` | `package_name` |
| `packageTypeId` | `Int?` | `package_type_id` |
| `packageDataSize` | `Double?` | `package_data_size` |
| `packageValidity` | `Int?` | `package_validity` |
| `discountAmount` | `String?` | `discount_amount` |
| `finalPrice` | `String?` | `final_price` |
| `discountCode` | `String` | `discount_code` |
| `customerId` | `String?` | `customer_id` |
| `conversionTracked` | `Bool` | `conversion_tracked` |
| `passwordResetEncoded` | `String?` | `password_reset_encoded` |
| `paymentMethod` | `PaymentMethod` | `payment_method` |
| `package` | `Package?` | `package` |
| `qrCodeImageBase64` | `String?` | `qr_code_image_base64` |
| `profile` | `EsimProfile?` | `profile` |
| `loyaltyPointsEarned` | `LoyaltyPointsDetail?` | `points_earned` |
| `loyaltyPointsSpent` | `LoyaltyPointsDetail?` | `points_spent` |

`isSettlementFailure` is `true` when `paymentStatus` or `orderStatus` is `failed`, `cancelled`, `canceled`, `declined` or `expired`. `isFulfilled` is `true` when `iccid` is present and not empty and `paymentStatus` (or `orderStatus` when `paymentStatus` is missing or blank) is `success`. A blank `paymentStatus` also counts as missing for `isSettlementFailure`.

### `OrderSettlement`

Enum returned by `awaitSettlement`.

| Case | Meaning |
|---|---|
| `fulfilled(OrderDetail)` | Paid and provisioned: the order has an ICCID |
| `failed(OrderDetail?)` | The payment or order reached a terminal failure (see `isSettlementFailure`); the order is `nil` when it cannot be read as a full `OrderDetail` |
| `pending(OrderDetail?)` | Still unsettled when polling stopped; the SDK's repository returns `nil` here |

### `OrdersResponse`

| Property | Type | JSON key |
|---|---|---|
| `count` | `Int` | `count` |
| `next` | `String?` | `next` |
| `previous` | `String?` | `previous` |
| `orders` | `[Order]` | `results` |

### `Package`

| Property | Type | JSON key |
|---|---|---|
| `name` | `String` | `name` |
| `price` | `String?` | `price` |
| `convertedPrice` | `Double?` | `converted_price` |
| `dataGB` | `String?` | `data_GB` |
| `country` | `Country?` | `country` |
| `network` | `[String]?` | `network` |
| `currency` | `String` | `currency` |
| `currencyObject` | `Currency?` | `currency_obj` |
| `planType` | `String` | `plan_type` |
| `kycDisplay` | `String` | `kyc_display` |
| `packageSlug` | `String` | `package_slug` |
| `validityDays` | `Int?` | `validity_days` |
| `validityDaysDisplay` | `String` | `validity_days_display` |
| `packageTypeID` | `Int` | `package_type_id` |
| `bestConnectivity` | `String` | `best_connectivity` |
| `activationPolicy` | `String` | `activation_policy` |
| `supportedCountries` | `[SupportedCountry]?` | `supported_countries` |
| `nameAdditionalText` | `String` | `name_additional_text` |
| `discountLabel` | `String` | `discount_label` |
| `discountedPrice` | `String?` | `discounted_price` |
| `discountPercentage` | `String?` | `discount_percentage` |
| `earnPercentage` | `Double?` | `earn_percentage` |
| `promoCode` | `PromoCodeResponse?` | `promo_code` |
| `dataCap` | `String?` | `data_cap` |
| `throttleSpeed` | `String?` | `throttle_speed` |

### `PackageDetail`

| Property | Type | JSON key |
|---|---|---|
| `status` | `String` | `status` |
| `dateCreatedEpoch` | `Int?` | `date_created_epoch` |
| `windowActivationStartEpoch` | `Int` | `window_activation_start_epoch` |
| `windowActivationEndEpoch` | `Int` | `window_activation_end_epoch` |
| `voiceUsageRemainingSeconds` | `Int` | `voice_usage_remaining_seconds` |
| `smsUsageRemainingNums` | `Int` | `sms_usage_remaining_nums` |
| `timeAllowanceSeconds` | `Int` | `time_allowance_seconds` |
| `timeAllowanceDays` | `Int` | `time_allowance_days` |
| `packageCountryName` | `String?` | `package_country_name` |
| `packageCountryCode` | `String?` | `package_country_code` |
| `packageTypeID` | `Int?` | `package_type_id` |
| `dateExpiryEpoch` | `Int?` | `date_expiry_epoch` |
| `dateTerminatedEpoch` | `Int?` | `date_terminated_epoch` |
| `dateActivatedEpoch` | `Int?` | `date_activated_epoch` |
| `dataAllowanceBytes` | `Int` | `data_allowance_bytes` |
| `dataUsageRemainingBytes` | `Int` | `data_usage_remaining_bytes` |
| `dataAllowanceGigabytes` | `Int` | `data_allowance_gigabytes` |
| `dataUsedBytes` | `Int?` | `data_usage_bytes` |
| `statusMessage` | `String` | `status_message` |

### `PackageResponse`

| Property | Type | JSON key |
|---|---|---|
| `count` | `Int` | `count` |
| `next` | `String?` | `next` |
| `previous` | `String?` | `previous` |
| `promoCode` | `PromoCodeResponse?` | `promo_code` |
| `packages` | `[Package]` | `results` |

### `PaymentData`

| Property | Type | JSON key |
|---|---|---|
| `uri` | `String?` | `uri` |
| `orderID` | `String?` | `order_id` |
| `isIntent` | `Bool?` | `is_intent` |
| `customerRef` | `String?` | `customer_ref` |
| `ephemeralKey` | `String?` | `ephemeral_key` |
| `publishableKey` | `String?` | `publishable_key` |
| `zeroCharge` | `Bool?` | `zero_charge` |

### `PaymentMethod`

Enum.

| Case | JSON value |
|---|---|
| `stripeIntent` | `stripe_intent` |
| `stripeCheckout` | `stripe_checkout` |
| `agentPayment` | `agent_payment` |
| `complimentary` | `complimentary` |
| `voucher` | `voucher` |
| `splitPayment` | `split_payment` |
| `paidWithPoints` | `pay_with_points` |
| `smartpay` | `smartpay` |
| `unknown` | `unknown` |

### `PaymentMethodSetupIntent`

| Property | Type | JSON key |
|---|---|---|
| `clientSecret` | `String` | `client_secret` |
| `customerID` | `String?` | `customer_id` |
| `publishableKey` | `String?` | `publishable_key` |

Stripe cannot confirm a SetupIntent without a publishable key, and the SDK does not configure Stripe. The backend sends `publishable_key` with the setup intent; hand it to Stripe (`STPAPIClient.shared.publishableKey`) before presenting the sheet. It is decoded as optional so an older backend does not fail decoding, and in that case the app must already have configured Stripe with a key of its own, for example from an earlier `PaymentData`.

### `PaymentMethodVerificationRequest`

| Property | Type | JSON key |
|---|---|---|
| `payment_method_id` | `String` | `payment_method_id` |
| `discount_code` | `String` | `discount_code` |

### `PaymentRequest`

| Property | Type | JSON key |
|---|---|---|
| `type` | `TransactionType` | `type` |
| `payment_method` | `PaymentMethod` | `payment_method` |
| `package_type_id` | `String` | `package_type_id` |
| `iccid` | `String?` | `iccid` |
| `coupon_id` | `String?` | `coupon_id` |
| `customer` | `CustomerEmail` | `customer` |
| `auto_top_up` | `Bool?` | `auto_top_up` |
| `save_payment_method` | `Bool?` | `save_payment_method` |
| `loyalty_points_amount` | `Double?` | `loyalty_points_amount` |
| `stored_payment_method` | `String?` | `stored_payment_method` |
| `discount_code` | `String?` | `discount_code` |
| `redirect_url` | `String?` | `redirect_url` |

### `PaymentResponse`

| Property | Type | JSON key |
|---|---|---|
| `detail` | `String?` | `detail` |
| `paymentData` | `PaymentData` | `data` |

### `PhoneOtpChannel`

`String`-backed enum: `sms`, `whatsapp`.

### `PhoneOtpSendRequest`

| Property | Type | JSON key |
|---|---|---|
| `phoneNumber` | `String` | `phone_number` |
| `channel` | `PhoneOtpChannel` | `channel` |

### `PhoneOtpSendResponse`

| Property | Type | JSON key |
|---|---|---|
| `phoneNumber` | `String` | `phone_number` |
| `channel` | `PhoneOtpChannel?` | `channel` |

### `PhoneOtpVerifyResponse`

| Property | Type | JSON key |
|---|---|---|
| `phoneNumber` | `String?` | `phone_number` |
| `phoneVerified` | `Bool?` | `phone_verified` |

### `Promo`

| Property | Type | JSON key |
|---|---|---|
| `slug` | `String` | `slug` |
| `title` | `String` | `title` |
| `color` | `String?` | `color` |
| `image` | `String?` | `image` |
| `content` | `String?` | `content` |
| `ctaHeading` | `String?` | `cta_heading` |
| `ctaText` | `String?` | `cta_text` |
| `faqHeading` | `String?` | `faq_heading` |
| `faqs` | `[PromoFaq]` | `faqs` |
| `sliderImage` | `String?` | `slider_image` |
| `sliderHeading` | `String?` | `slider_heading` |
| `sliderSubheading` | `String?` | `slider_subheading` |

| Computed | Type | What it gives you |
|---|---|---|
| `id` | `String` | The slug, so a promo is `Identifiable` |
| `isAboutKreds` | `Bool` | True when the campaign is about the Kreds loyalty programme. Hide these for a customer whose `loyaltyProvider` is not `.kreds` |
| `destinationURL` | `URL?` | The slug as a URL, given an `https://` scheme when the slug has none |

### `PromoFaq`

| Property | Type | JSON key |
|---|---|---|
| `question` | `String` | `question` |
| `answer` | `String` | `answer` |

### `PromoCodeResponse`

| Property | Type | JSON key |
|---|---|---|
| `isValid` | `Bool` | `valid` |
| `discountCode` | `String?` | `discount_code` |
| `discountPercentage` | `Double?` | `discount_percentage` |
| `detail` | `String?` | `detail` |
| `productType` | `String?` | `product_type` |

### `PurchaseCountry`

| Property | Type | JSON key |
|---|---|---|
| `iso` | `String` | `iso` |
| `name` | `String` | `name` |
| `iso3` | `String` | `iso3` |
| `flag` | `String` | `flag` |
| `isRegion` | `Bool` | `is_region` |

### `Ratings`

| Property | Type | JSON key |
|---|---|---|
| `four` | `Int?` | `4` |
| `five` | `Int?` | `5` |

### `RedeemVisaResponse`

| Property | Type | JSON key |
|---|---|---|
| `redeemed` | `Bool?` | `redeemed` |
| `detail` | `String?` | `detail` |
| `redirectURL` | `String?` | `redirect_url` |
| `orderUUID` | `String?` | computed: the `id` query item of `redirect_url`, else the text after its last `=` |

### `RegisterCustomerRequest`

| Property | Type | JSON key |
|---|---|---|
| `firstName` | `String` | `first_name` |
| `lastName` | `String` | `last_name` |
| `email` | `String` | `email` |
| `mobileNumber` | `String` | `phone_number` |
| `referredBy` | `String?` | `referred_by` |
| `password` | `String` | `password` |
| `marketingOptIn` | `Bool?` | `marketing_opt_in` |
| `loyaltyElection` | `LoyaltyProvider?` | `loyalty_election` |

### `RegisterCustomerResponse`

| Property | Type | JSON key |
|---|---|---|
| `message` | `String?` | `message` |
| `success` | `Bool?` | `success` |
| `email` | `String?` | `email` |
| `referralCode` | `String?` | `referral_code` |
| `customerId` | `String?` | `customer_id` |
| `mokafaa` | `MokafaaElection?` | `mokafaa` |

### `RestrictedCountry`

| Property | Type | JSON key |
|---|---|---|
| `countryCode` | `String` | `country_code` |
| `restrictionType` | `RestrictionType` | `restriction_type` |
| `restrictedFor` | `[RestrictedFor]?` | `restricted_for` |

### `RestrictedFor`

| Property | Type | JSON key |
|---|---|---|
| `countryCode` | `String` | `country_code` |
| `countryName` | `String` | `country_name` |

### `RestrictionType`

Enum.

| Case | JSON value |
|---|---|
| `global` | `global` |
| `local` | `local` |

### `Review`

| Property | Type | JSON key |
|---|---|---|
| `type` | `String?` | `type` |
| `typeLabel` | `String?` | `type_label` |
| `rating` | `Int?` | `rating` |
| `title` | `String?` | `title` |
| `comments` | `String?` | `comments` |
| `author` | `Author?` | `author` |
| `dateCreated` | `String?` | `date_created` |
| `timeAgo` | `String?` | `time_ago` |
| `sku` | `String?` | `sku` |

### `RewardType`

Enum. Matched ignoring case, so `global_esim` and `GLOBAL_ESIM` are both `global`.

| Case | JSON value |
|---|---|
| `unknown` | `unknown` |
| `discount` | `DISCOUNT` |
| `global` | `GLOBAL_ESIM` |

### `SavedPaymentMethod`

| Property | Type | JSON key |
|---|---|---|
| `paymentMethodID` | `String` | `payment_method_id` |
| `cardBrand` | `String` | `card_brand` |
| `cardLast4` | `String` | `card_last4` |
| `cardExpMonth` | `Int?` | `card_exp_month` |
| `cardExpYear` | `Int?` | `card_exp_year` |

### `ServerErrorResponse`

| Property | Type | JSON key |
|---|---|---|
| `error` | `String?` | `error` |
| `errorDescription` | `String?` | `error_description` |

### `SignInCustomerResponse`

| Property | Type | JSON key |
|---|---|---|
| `accessToken` | `String` | `access_token` |
| `tokenExpiresIn` | `Int` | `expires_in` |
| `tokenType` | `String` | `token_type` |
| `scope` | `String` | `scope` |
| `refreshToken` | `String?` | `refresh_token` |
| `user` | `User?` | `user` |
| `newUser` | `Bool?` | `new_user` |

`newUser` is `true` when `loginWithProvider` created the account on this call. The API leaves the key out for a returning customer and on every other grant, so it decodes to `nil` there.

### `Stats`

| Property | Type | JSON key |
|---|---|---|
| `company` | `CompanyStats?` | `company` |
| `ratings` | `Ratings?` | `ratings` |

### `StoreReviewResponse`

| Property | Type | JSON key |
|---|---|---|
| `reviews` | `[Review]?` | `reviews` |
| `stats` | `Stats?` | `stats` |
| `storeName` | `String?` | `store_name` |
| `verdict` | `String?` | `verdict` |
| `reviewCount` | `Int?` | `review_count` |
| `resultsCount` | `Int?` | `results_count` |
| `averageRating` | `String?` | `average_rating` |

### `SupportedCountry`

| Property | Type | JSON key |
|---|---|---|
| `countryName` | `String` | `country_name` |
| `countryCode` | `String` | `country_code` |

### `SupportedCurrency`

| Property | Type | JSON key |
|---|---|---|
| `code` | `String` | `code` |
| `name` | `String?` | `name` |
| `symbol` | `String?` | `symbol` |

### `SupportedLanguage`

| Property | Type | JSON key |
|---|---|---|
| `code` | `String` | `code` |
| `name` | `String?` | `name` |

### `ThemeDestination`

| Property | Type | JSON key |
|---|---|---|
| `image` | `ThemeImage?` | `image` |
| `gallery` | `[String]?` | `gallery` |
| `countryCode` | `String?` | `countryCode` |

### `ThemeImage`

| Property | Type | JSON key |
|---|---|---|
| `url` | `String` | `url` |
| `accent` | `String?` | `accent` |

### `ThemePage`

| Property | Type | JSON key |
|---|---|---|
| `urlPath` | `String?` | `urlPath` |
| `featuredImage` | `ThemeImage?` | `featuredImage` |
| `color` | `String?` | `color` |

### `TrackedOrderResponse`

| Property | Type | JSON key |
|---|---|---|
| `detail` | `String?` | `detail` |
| `conversionTracked` | `Bool` | `conversion_tracked` |

### `TransactionType`

Enum.

| Case | JSON value |
|---|---|
| `buy` | `buy` |
| `topUp` | `top-up` |

### `UpdateCustomerPreferencesRequest`

| Property | Type | JSON key |
|---|---|---|
| `preferredLanguage` | `String?` | `preferred_language` |
| `preferredCurrency` | `String?` | `preferred_currency` |

### `UpdateCustomerRequest`

| Property | Type | JSON key |
|---|---|---|
| `firstName` | `String?` | `first_name` |
| `lastName` | `String?` | `last_name` |
| `email` | `String?` | `new_email` |
| `phoneNumber` | `String?` | `phone_number` |
| `password` | `String?` | `password` |

### `UpdateCustomerResponse`

| Property | Type | JSON key |
|---|---|---|
| `updated` | `Bool?` | `updated` |
| `customer` | `User?` | `customer` |

### `UpdateEsimResponse`

| Property | Type | JSON key |
|---|---|---|
| `message` | `String?` | `message` |

### `User`

| Property | Type | JSON key |
|---|---|---|
| `email` | `String?` | `email` |
| `phoneNumber` | `String?` | `phone_number` |
| `phoneVerified` | `Bool?` | `phone_verified` |
| `firstName` | `String?` | `first_name` |
| `lastName` | `String?` | `last_name` |
| `fullName` | `String?` | `full_name` |
| `referralCode` | `String?` | `referral_code` |
| `externalReference` | `String?` | `external_reference` |
| `acquisitionSource` | `String?` | `acquisition_source` |
| `customerId` | `String?` | `customer_id` |
| `receiveMarketingEmail` | `Bool?` | `receive_marketing_email` |
| `receiveMarketingPush` | `Bool?` | `receive_marketing_push` |
| `receiveAccountEmail` | `Bool?` | `receive_account_email` |
| `receiveAccountSms` | `Bool?` | `receive_account_sms` |
| `receiveAccountPush` | `Bool?` | `receive_account_push` |
| `receivePurchaseEmail` | `Bool?` | `receive_purchase_email` |
| `receivePurchasePush` | `Bool?` | `receive_purchase_push` |
| `receiveViberMessages` | `Bool?` | `receive_viber_messages` |
| `preferredLanguage` | `String?` | `preferred_language` |
| `preferredCurrency` | `String?` | `preferred_currency` |
| `signedInWithProvider` | `Bool?` | `signed_in_with_provider` |
| `loyaltyProvider` | `LoyaltyProvider?` | `loyalty_provider` |
| `mokafaaEnrollment` | `MokafaaEnrollment?` | `mokafaa_enrollment` |

### `UserLocationResponse`

| Property | Type | JSON key |
|---|---|---|
| `location` | `LocationDetails?` | `location` |

### `UserRegistrationRequest`

| Property | Type | JSON key |
|---|---|---|
| `firstName` | `String` | `firstName` |
| `lastName` | `String` | `lastName` |
| `email` | `String` | `email` |
| `mobileNumber` | `String` | `mobileNumber` |
| `password` | `String` | `password` |
| `marketingOptIn` | `Bool` | `marketingOptIn` |

### `VerifyEmailResponse`

| Property | Type | JSON key |
|---|---|---|
| `email` | `String?` | `email` |
| `email_verified` | `Bool` | `email_verified` |
| `newlyVerified` | `Bool?` | `newly_verified` |

`newlyVerified` is `true` when this call is the one that verified the address, and `nil` when the server does not send it.

### `VisaRewardResponse`

| Property | Type | JSON key |
|---|---|---|
| `created` | `Bool?` | `created` |
| `token` | `String?` | `token` |
| `iframeURL` | `String?` | `iframe_url` |
| `correlationId` | `String?` | `correlation_id` |
| `aliasId` | `String?` | `alias_id` |
| `eligible` | `Bool?` | `eligible` |
| `status` | `Int?` | `status` |

### `VisaValidateResponse`

| Property | Type | JSON key |
|---|---|---|
| `eligible` | `Bool` | `eligible` |
| `usedCount` | `Int?` | `used_count` |
| `rewardType` | `RewardType?` | `reward_type` |
| `rewardTypeValue` | `String?` | `reward_type`, exactly as the backend sent it; echo this back when redeeming |
| `allowedCount` | `Int?` | `allowed_count` |
| `remainingCount` | `Int?` | `remaining_count` |
| `redeemed` | `Bool?` | `redeemed` |
| `detail` | `String?` | `detail` |
| `validityDays` | `Int?` | `validity_days` |
| `dataGB` | `Int?` | `data_GB` |

### `VoucherRedeemRequest`

| Property | Type | JSON key |
|---|---|---|
| `voucherCode` | `String` | `voucher_code` |

### `VoucherRedeemResponse`

| Property | Type | JSON key |
|---|---|---|
| `redeemed` | `Bool?` | `redeemed` |
| `redirectUrl` | `String?` | `redirect_url` |

### `GiftCardPreviewRequest`

| Property | Type | JSON key |
|---|---|---|
| `pin` | `String` | `pin` |

### `GiftCardPackage`

| Property | Type | JSON key |
|---|---|---|
| `packageTypeId` | `Int` | `package_type_id` |
| `name` | `String` | `name` |
| `country` | `String?` | `country` |
| `data` | `String?` | `data` |
| `validityDays` | `Int?` | `validity_days` |

### `GiftCardPreviewResponse`

| Property | Type | JSON key |
|---|---|---|
| `package` | `GiftCardPackage?` | `package` |

### `GiftCardRedeemRequest`

| Property | Type | JSON key |
|---|---|---|
| `pin` | `String` | `pin` |
| `firstName` | `String?` | `first_name` |
| `lastName` | `String?` | `last_name` |
| `email` | `String?` | `email` |
| `marketingOptIn` | `Bool?` | `marketing_opt_in` |
| `acquisitionSource` | `String?` | `acquisition_source`, defaults to `gift-card` |

### `GiftCardRedeemResponse`

| Property | Type | JSON key |
|---|---|---|
| `redeemed` | `Bool?` | `redeemed` (200) |
| `success` | `Bool?` | `success` (201) |
| `message` | `String?` | `message` (201) |
| `email` | `String?` | `email` (201) |
| `orderUUID` | `String?` | `order_uuid` |
| `package` | `GiftCardPackage?` | `package` (200) |
| `redirectUrl` | `String?` | `redirect_url` (200), a storefront path; navigate by `orderUUID` |
| `isRedeemed` | `Bool` | computed: `redeemed == true` |
| `awaitsEmailVerification` | `Bool` | computed: not redeemed and `success == true` |

---

## Support

Questions, credentials and environment access: your eSimplified contact. Bugs in the SDK itself: open an issue on the repository, and include the `debugDescription` of any `SdkError` you hit — for decoding failures it names the field that broke.

