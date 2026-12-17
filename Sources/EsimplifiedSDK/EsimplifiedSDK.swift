//
//  EsimplifiedSDK.swift
//  EsimplifiedSDK
//  Created by Kieran on 2026/06/04.
//

import Foundation

public enum EsimplifiedSDKVersion {
    public static let version = "4.0.0"
}

public final class EsimplifiedSdk {

    public let authRepository: AuthRepositoryType
    public let countriesRepository: CountriesRepositoryType
    public let packagesRepository: PackagesRepositoryType
    public let esimsRepository: EsimsRepositoryType
    public let ordersRepository: OrdersRepositoryType
    public let paymentsRepository: PaymentsRepositoryType
    public let promoCodeRepository: PromoCodeRepositoryType
    public let loyaltyRepository: LoyaltyRepositoryType
    public let userRepository: UserRepositoryType
    public let phoneVerificationRepository: PhoneVerificationRepositoryType
    public let notificationRepository: NotificationRepositoryType
    public let visaRewardsRepository: VisaRewardsRepositoryType
    public let vouchersRepository: VouchersRepositoryType
    public let storeReviewRepository: StoreReviewRepositoryType
    public let faqAndSupportRepository: FaqAndSupportRepositoryType
    public let themeRepository: ThemeRepositoryType
    public let marketingRepository: MarketingRepositoryType
    public let localizationRepository: LocalizationRepositoryType

    public let sessionProvider: SessionProvider
    public let config: SdkConfig

    private let cache: SdkCache

    @discardableResult
    public static func initialize(
        config: SdkConfig,
        storageProvider: StorageProvider? = nil,
        sessionProvider: SessionProvider? = nil,
        tokenRefresher: TokenRefresher? = nil
    ) -> EsimplifiedSdk {
        initialize(
            config: config,
            storageProvider: storageProvider,
            sessionProvider: sessionProvider,
            tokenRefresher: tokenRefresher,
            urlSession: nil,
            hookTimeout: HTTPClient.defaultHookTimeout
        )
    }

    static func initialize(
        config: SdkConfig,
        storageProvider: StorageProvider?,
        sessionProvider: SessionProvider?,
        tokenRefresher: TokenRefresher?,
        urlSession: URLSession?,
        hookTimeout: TimeInterval
    ) -> EsimplifiedSdk {
        let storage = storageProvider ?? DefaultStorageProvider()
        let session = sessionProvider ?? DefaultSessionProvider(storage: storage)
        let scope = SessionScope()
        (session as? DefaultSessionProvider)?.onSessionReplaced { scope.sessionEnded() }
        let client = HTTPClient(
            config: config,
            sessionProvider: session,
            tokenRefresher: tokenRefresher,
            session: urlSession,
            scope: scope,
            hookTimeout: hookTimeout
        )

        return EsimplifiedSdk(config: config, client: client, sessionProvider: session, scope: scope)
    }

    private init(config: SdkConfig, client: HTTPClient, sessionProvider: SessionProvider, scope: SessionScope) {
        self.config = config
        self.sessionProvider = sessionProvider

        let cache = SdkCache(isEnabled: config.enableCaching, scope: scope)
        self.cache = cache

        self.authRepository = AuthRepositoryImpl(client: client, sessionProvider: sessionProvider, config: config)
        self.countriesRepository = CountriesRepositoryImpl(client: client, cache: cache)
        self.packagesRepository = PackagesRepositoryImpl(client: client, cache: cache)
        self.esimsRepository = EsimsRepositoryImpl(client: client, cache: cache)
        self.ordersRepository = OrdersRepositoryImpl(client: client, cache: cache)
        self.paymentsRepository = PaymentsRepositoryImpl(client: client, sessionProvider: sessionProvider)
        self.promoCodeRepository = PromoCodeRepositoryImpl(client: client)
        self.loyaltyRepository = LoyaltyRepositoryImpl(client: client, cache: cache)
        self.userRepository = UserRepositoryImpl(client: client)
        self.phoneVerificationRepository = PhoneVerificationRepositoryImpl(client: client)
        self.notificationRepository = NotificationRepositoryImpl(client: client)
        self.visaRewardsRepository = VisaRewardsRepositoryImpl(client: client)
        self.vouchersRepository = VouchersRepositoryImpl(client: client)
        self.storeReviewRepository = StoreReviewRepositoryImpl(client: client, cache: cache)
        self.faqAndSupportRepository = FaqAndSupportRepositoryImpl(client: client, cache: cache)
        self.themeRepository = ThemeRepositoryImpl(client: client, cache: cache)
        self.marketingRepository = MarketingRepositoryImpl(client: client, cache: cache)
        self.localizationRepository = LocalizationRepositoryImpl(client: client, cache: cache)
    }

    public func clearAllCaches() async {
        await cache.clear()
    }
}
