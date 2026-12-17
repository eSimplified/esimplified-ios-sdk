# Migrating from 3.x to 4.0.0

This guide lists every breaking change in 4.0.0. The compiler catches most of them. Four are not caught by the compiler, and are marked **Not caught by the compiler**:

- `fetchOrder` and `fetchStoreReview` return the expired cached copy when the refresh fails, instead of throwing (section 3)
- a cancelled call throws `CancellationError`, not `SdkError` (section 3)
- `SdkError.serverError` is gone: a refused eSIM update throws `apiError` with the server's status (section 4)
- `refreshSession()` ends the session when the refresh token is rejected, and sessions and the cache are handled more strictly (section 9)

The full reference is [SDK_API_REFERENCE.md](SDK_API_REFERENCE.md).

## 1. Dependency and platforms

Before:

```swift
.package(url: "https://github.com/eSimplified/esimplified-ios-sdk.git", from: "3.0.0")
```

After:

```swift
.package(url: "https://github.com/eSimplified/esimplified-ios-sdk.git", from: "4.0.0")
```

In Xcode, set the rule to **Up to Next Major Version** from `4.0.0`.

The minimum is now iOS 16 and macOS 13. It was iOS 17.

## 2. Setup

`initialize(config:storageProvider:sessionProvider:customHeadersProvider:)` is removed. Set the headers in `SdkConfig` instead, which already had the same field.

Before:

```swift
let sdk = EsimplifiedSdk.initialize(
    config: SdkConfig(environment: .production, clientName: "acme", clientId: id, clientSecret: secret),
    customHeadersProvider: { ["accept-language": language] }
)
```

After:

```swift
let sdk = EsimplifiedSdk.initialize(
    config: SdkConfig(
        environment: .production,
        clientName: "acme",
        clientId: id,
        clientSecret: secret,
        customHeadersProvider: { ["accept-language": language] }
    )
)
```

`SdkConfig.defaultCacheTTL` is removed. It was accepted but never used: every cached read passes its own lifetime. Remove the argument. `forceRefresh`, `cacheTTL` on each read and `enableCaching` work as before.

`initialize` gains an optional `tokenRefresher:` for partners whose server renews the customer's tokens. With no hook the SDK refreshes as in 3.x. See [Renewing tokens through your own server](SDK_API_REFERENCE.md#renewing-tokens-through-your-own-server).

## 3. Plain reads throw instead of returning an empty or nil value

Every cached read now comes in two forms that fail the same way on every repository:

- `fetchX(...)` returns the newest data available: fresh, or the cached copy if the refresh failed. It throws `SdkError` only when there is no data at all.
- `fetchXResult(...)` never throws. It returns the value, `isStale` and `failure`.

A cached empty list is data like any other. When the refresh fails, the plain read returns it and the `Result` read returns it with `isStale` set.

These 16 reads used to return an empty list, `nil` or an empty value on failure and now throw:

| Repository | Method | Return type change |
|---|---|---|
| `countriesRepository` | `fetchAllCountries` | |
| `countriesRepository` | `fetchPopularCountries` | |
| `countriesRepository` | `searchCountries` | |
| `esimsRepository` | `fetchEsims` | |
| `esimsRepository` | `fetchEsimDetails` | `Esim?` → `Esim` |
| `packagesRepository` | `fetchPackagesForCountry` | `PackageResponse?` → `PackageResponse` |
| `packagesRepository` | `fetchPackagesForTopUpEsim` | |
| `packagesRepository` | `fetchCheckStockForPackage` | `CheckStockResponse?` → `CheckStockResponse` |
| `ordersRepository` | `fetchOrders` | |
| `notificationRepository` | `fetchNotificationSettings` | |
| `faqAndSupportRepository` | `fetchDestinationFaqs` | |
| `faqAndSupportRepository` | `fetchTerms` | `ContentDocument?` → `ContentDocument` |
| `faqAndSupportRepository` | `fetchPrivacy` | `ContentDocument?` → `ContentDocument` |
| `faqAndSupportRepository` | `fetchFaqs` | `ContentDocument?` → `ContentDocument` |
| `localizationRepository` | `fetchLocalization` | |
| `marketingRepository` | `fetchPromos` | |

Before:

```swift
let esims = await sdk.esimsRepository.fetchEsims(archivedEsims: false)
if esims.isEmpty { showEmptyState() }
```

After, handling the failure:

```swift
do {
    let esims = try await sdk.esimsRepository.fetchEsims(archivedEsims: false)
    if esims.isEmpty { showEmptyState() }
} catch {
    showError(error)
}
```

To keep the 3.x behaviour exactly, call the `Result` twin and read `.value`. `searchCountries` and `fetchNotificationSettings` are not cached and have no twin; use `(try? await ...) ?? []`.

```swift
let esims = await sdk.esimsRepository.fetchEsimsResult(archivedEsims: false).value
let details = await sdk.esimsRepository.fetchEsimDetailsResult(iccid: iccid).value
```

New `Result` twins: `fetchCheckStockForPackageResult`, `fetchOrderResult`, `fetchKredsBalanceResult`, `fetchPageThemeResult`, `fetchDestinationThemeResult`, `fetchStoreReviewResult`. New plain read: `fetchOrdersPage`, the twin of `fetchOrdersPageResult`.

**Not caught by the compiler.** `fetchOrder` and `fetchStoreReview` already threw in 3.x. They now follow the same rule as every other plain read: when the refresh fails and an expired cached copy exists, they return that copy instead of throwing. Use `fetchOrderResult` or `fetchStoreReviewResult` when you need to know the copy is old. `fetchOrder(orderUUID:forceRefresh: true)` still never reads a fresh cache entry.

**Not caught by the compiler.** Cancelling the task that makes a call cancels the request. A plain read or a write then throws `CancellationError`, not `SdkError.unknown`, and the cached copy is not returned in its place. A `Result` method reports the cancellation as its `failure`, with the expired cached copy and `isStale` when it has one. A `catch let error as SdkError` no longer sees cancellations; a plain `catch` does.

## 4. Errors

| 3.x | 4.0.0 |
|---|---|
| `SdkError.networkError(statusCode:message:code:)` | `SdkError.apiError(statusCode:message:apiCode:)`. Same fields; the last label is `apiCode` |
| `SdkError.serverError(String)` | Removed. An eSIM update the server refuses throws `apiError` with the server's status (`400`) and message. Any 2xx answer is a saved change, whatever its wording |
| `SdkError.missingCredentials` | Removed. It was never thrown |

`error.statusCode`, `error.apiCode`, `error.hasApiCode(_:)`, `error.isEmailNotVerified` and `error.isOffline` work as before.

Before:

```swift
case .networkError(let status, let message, let code):
```

After:

```swift
case .apiError(let status, let message, let apiCode):
```

**Not caught by the compiler.** Code that matched `serverError` for a failed eSIM update now gets `apiError` with the server's status for that case.

## 5. eSIM updates throw

`updateEsimName`, `updateEsimAutoTopUpStatus`, `updateEsimArchivedStatus` and `updateEsimPrimaryStatus` used to return `Bool`. They now return nothing and throw `SdkError` when the change is not saved. The four `…OrThrow` methods are removed; they did the same thing.

Before:

```swift
let saved = await sdk.esimsRepository.updateEsimName(customName: name, iccid: iccid)
if !saved { showError() }

try await sdk.esimsRepository.updateEsimArchivedStatusOrThrow(status: true, iccid: iccid)
```

After:

```swift
do {
    try await sdk.esimsRepository.updateEsimName(customName: name, iccid: iccid)
} catch {
    showError(error)
}

try await sdk.esimsRepository.updateEsimArchivedStatus(status: true, iccid: iccid)
```

To keep a `Bool`: `let saved = (try? await sdk.esimsRepository.updateEsimName(customName: name, iccid: iccid)) != nil`.

## 6. Orders

`trackedOrder(orderUUID:)` now throws when the backend does not record the conversion. It used to ignore the failure.

Before:

```swift
await sdk.ordersRepository.trackedOrder(orderUUID: orderID)
```

After, keeping the 3.x behaviour:

```swift
try? await sdk.ordersRepository.trackedOrder(orderUUID: orderID)
```

## 7. Renamed and changed parameters

| 3.x | 4.0.0 |
|---|---|
| `paymentsRepository.fetchPaymentMethods()` | `fetchPaymentMethods(discountCode: nil)` |
| `paymentsRepository.fetchPaymentMethods(eligibleFor: code)` | `fetchPaymentMethods(discountCode: code)` |
| `promoCodeRepository.deletePromocode(code: code)` | `deletePromocode()`. The code was never sent; the backend removes the one applied to the customer |
| `visaRewardsRepository.redeemVisaReward(token: token, body: ["reward_type": reward, "iccid": iccid])` | `redeemVisaReward(token: token, rewardCode: reward, iccid: iccid)`. Pass `nil` for `iccid` when the reward is for a new eSIM |
| `storeReviewRepository.fetchStoreReview(cacheTTL: ttl)` | `fetchStoreReview(forceRefresh: false, cacheTTL: ttl)`. `fetchStoreReview()` still works |

## 8. If you implement the repository protocols

Test doubles that conform to a repository protocol must implement the new and changed requirements. The protocols no longer provide defaults that throw "not implemented" or that build a `Result` from the plain read, so `fetchAllCountriesResult`, `fetchOrdersResult`, `fetchOrdersPageResult`, `fetchPackagesForTopUpEsimResult`, `fetchInvoice` and `startSmartPayPayment` must be implemented too.

| Protocol | Requirements to add or change |
|---|---|
| `CountriesRepositoryType` | `fetchAllCountries` and `searchCountries` are `async throws`; add `fetchPopularCountries(forceRefresh:cacheTTL:)`; implement `fetchAllCountriesResult(forceRefresh:cacheTTL:)` |
| `EsimsRepositoryType` | plain reads `async throws`; `fetchEsimDetails` returns `Esim`; the four updates `async throws` with no return; remove the four `…OrThrow` |
| `PackagesRepositoryType` | plain reads `async throws` with non-optional returns; add `fetchPackagesForCountry(countryCode:countryNameSlug:promoCode:forceRefresh:cacheTTL:)` and `fetchCheckStockForPackageResult(packageTypeId:forceRefresh:cacheTTL:)`; implement `fetchPackagesForTopUpEsimResult(iccid:forceRefresh:cacheTTL:)` |
| `OrdersRepositoryType` | `fetchOrders` and `trackedOrder` `async throws`; add `fetchOrdersPage(limit:offset:withLoyaltyPoints:forceRefresh:cacheTTL:)` and `fetchOrderResult(orderUUID:forceRefresh:cacheTTL:)`; implement `fetchOrdersResult`, `fetchOrdersPageResult` and `fetchInvoice(orderUUID:)` |
| `PaymentsRepositoryType` | replace both `fetchPaymentMethods` with `fetchPaymentMethods(discountCode:)`; implement `startSmartPayPayment` |
| `PromoCodeRepositoryType` | `deletePromocode()` |
| `NotificationRepositoryType` | `fetchNotificationSettings()` `async throws` |
| `VisaRewardsRepositoryType` | `redeemVisaReward(token:rewardCode:iccid:)` |
| `LoyaltyRepositoryType` | add `fetchKredsBalanceResult(forceRefresh:cacheTTL:)` |
| `ThemeRepositoryType` | add `fetchPageThemeResult(page:forceRefresh:cacheTTL:)` and `fetchDestinationThemeResult(countryCode:forceRefresh:cacheTTL:)` |
| `StoreReviewRepositoryType` | `fetchStoreReview(forceRefresh:cacheTTL:)`; add `fetchStoreReviewResult(forceRefresh:cacheTTL:)` |
| `FaqAndSupportRepositoryType` | plain reads `async throws`; terms, privacy and FAQs return `ContentDocument` |
| `LocalizationRepositoryType` | `fetchLocalization` `async throws` |
| `MarketingRepositoryType` | `fetchPromos` `async throws` |

## 9. Sessions and the cache

**Not caught by the compiler.** None of this changes a signature.

- `refreshSession()` uses the same single refresh as automatic renewal, and the token hook when one is set. When the refresh token is rejected (400, 401 or 403) it now calls `onAuthenticationFailed()` and still throws the backend's error (`apiError`, the 3.x `networkError`), where 3.x left the session alone. A failing token hook throws `SdkError.authenticationRequired`. A network or server failure still keeps the session and throws that error.
- `onAuthenticationFailed()` is called only when there was a session, and once for each rejection. A signed-out request that gets a 401 throws `authenticationRequired` without calling it. Calling `refreshSession()` again while your `SessionProvider` still holds the rejected tokens asks the server again, and calls it again if they are rejected again.
- Requests waiting for one refresh share its outcome. If it fails they all fail with that error; they no longer each try again.
- The SDK empties its cache on `logout()`, on `deleteAccount()`, when a refresh is rejected and when a sign-in returns a different customer. Calling `clearAllCaches()` after `logout()` still works and is no longer needed. `clearAllCaches()` now also clears the promos, and a read that was already on its way when it was called is no longer stored, so the next read asks the server.
- Errors thrown by your own `SessionProvider` or `StorageProvider` reach the caller as `SdkError.unknown` with your error inside, not as the bare error.
- If you use the SDK's default session storage, the session is now one Keychain item. A session saved by 3.x is read and moved on first launch, so nobody is signed out. The item is saved with `kSecAttrAccessibleAfterFirstUnlockThisDeviceOnly` (3.x used `kSecAttrAccessibleAfterFirstUnlock`), so the session no longer moves to a new device with a backup or a device transfer; the customer signs in again there. The default `onAuthenticationFailed()` now clears the stored session.
- `VerifyEmailResponse` gains an optional `newlyVerified`.
