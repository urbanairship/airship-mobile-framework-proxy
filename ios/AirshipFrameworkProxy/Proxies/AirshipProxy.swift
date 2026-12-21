/* Copyright Airship and Contributors */

import Foundation
import Combine
import UserNotifications

#if canImport(AirshipKit)
@_spi(AirshipInternal) public import AirshipKit
#elseif canImport(AirshipCore)
@_spi(AirshipInternal) public import AirshipCore
import AirshipAutomation
import AirshipMessageCenter
import AirshipFeatureFlags
import AirshipPreferenceCenter
#endif

public enum AirshipProxyError: Error {
    case takeOffNotCalled
    case invalidConfig(String)
}

public protocol AirshipProxyDelegate {
    @MainActor
    func migrateData(store: ProxyStore)
    @MainActor
    func loadDefaultConfig() -> AirshipConfig
    @MainActor
    func onAirshipReady()
}

public final class AirshipProxy: Sendable {

    private static let extender: (any AirshipPluginExtenderProtocol.Type)? = {
        NSClassFromString("AirshipPluginExtender") as? any AirshipPluginExtenderProtocol.Type
    }()

    /// How long to wait for didBecomeActive when takeOff finds the app already active.
    private static let launchTapGracePeriod: TimeInterval = 3

    @MainActor
    public var delegate: (any AirshipProxyDelegate)?
    @MainActor
    private var migrateCalled: Bool = false
    @MainActor
    private var subscriptions: Set<AnyCancellable> = Set()

    private let proxyStore: ProxyStore

    @MainActor
    private var airshipDelegate: AirshipDelegate?

    public let locale: AirshipLocaleProxy
    public let push: AirshipPushProxy
    public let channel: AirshipChannelProxy
    public let messageCenter: AirshipMessageCenterProxy
    public let preferenceCenter: AirshipPreferenceCenterProxy
    public let inApp: AirshipInAppProxy
    public let contact: AirshipContactProxy
    public let analytics: AirshipAnalyticsProxy
    public let action: AirshipActionProxy
    public let privacyManager: AirshipPrivacyManagerProxy
    public let featureFlagManager: AirshipFeatureFlagManagerProxy

    public static let shared: AirshipProxy = AirshipProxy()

    init(
        proxyStore: ProxyStore = ProxyStore.shared
    ) {
        self.proxyStore = proxyStore
        self.locale = AirshipLocaleProxy {
            try AirshipProxy.ensureAirshipReady()
            return Airship.localeManager
        }
        
        self.push = AirshipPushProxy(proxyStore: proxyStore) {
            try AirshipProxy.ensureAirshipReady()
            return Airship.push
        }
        
        self.channel = AirshipChannelProxy {
            try AirshipProxy.ensureAirshipReady()
            return Airship.channel
        }

        self.messageCenter = AirshipMessageCenterProxy(
            proxyStore: proxyStore
        ) {
            try AirshipProxy.ensureAirshipReady()
            return Airship.messageCenter
        }

        self.preferenceCenter = AirshipPreferenceCenterProxy(
            proxyStore: proxyStore
        ) {
            try AirshipProxy.ensureAirshipReady()
            return Airship.preferenceCenter
        }
        self.inApp = AirshipInAppProxy {
            try AirshipProxy.ensureAirshipReady()
            return Airship.inAppAutomation
        }

        self.contact = AirshipContactProxy {
            try AirshipProxy.ensureAirshipReady()
            return Airship.contact
        }

        self.analytics = AirshipAnalyticsProxy {
            try AirshipProxy.ensureAirshipReady()
            return Airship.analytics
        }

        self.action = AirshipActionProxy {
            try AirshipProxy.ensureAirshipReady()
            return AirshipActionRunner()
        }

        self.privacyManager = AirshipPrivacyManagerProxy {
            try AirshipProxy.ensureAirshipReady()
            return Airship.privacyManager
        }

        self.featureFlagManager = AirshipFeatureFlagManagerProxy {
            try AirshipProxy.ensureAirshipReady()
            return Airship.featureFlagManager
        }

    }

    @MainActor
    public func takeOff(
        json: Any
    ) throws -> Bool {
        let proxyConfig = try JSONDecoder().decode(
            ProxyConfig.self,
            from: try AirshipJSON.wrap(json).toData()
        )

        return try takeOff(config: proxyConfig)
    }

    @MainActor
    public func takeOff(
        config: ProxyConfig
    ) throws -> Bool {
        self.proxyStore.config = config
        try? attemptTakeOff()
        return Airship.isFlying
    }

    @objc
    public func isFlying(
    ) -> Bool {
        return Airship.isFlying
    }

    /// Returns the deep link that launched the app from a notification tap,
    /// or nil if the app was not launched by a notification with a deep
    /// link. One-shot: the value is consumed on read.
    public func getLaunchDeepLink() async -> String? {
        return await LaunchDeepLinkTracker.shared.takeLaunchDeepLink()
    }

    private static func ensureAirshipReady() throws {
        guard Airship.isFlying else {
            AirshipLogger.warn("Airship not ready. Ensure takeOff has completed before using proxy APIs.")
            throw AirshipProxyError.takeOffNotCalled
        }
    }

    @MainActor
    public func attemptTakeOff() throws {
        guard !Airship.isFlying else {
            return;
        }

        if (!migrateCalled) {
            AirshipLogger.debug("Running migration")
            self.delegate?.migrateData(store: self.proxyStore)
            migrateCalled = true
        }

        let airshipConfig = makeConfig()
        AirshipLogger.debug("Applying proxy config from store: \(self.proxyStore.config != nil)")
        self.airshipDelegate = AirshipDelegate(proxyStore: proxyStore)

        AirshipLogger.debug("Taking off! \(airshipConfig)")
        try Airship.takeOff(airshipConfig)
        AirshipLogger.debug("TakeOff completed")
        Airship.deepLinkDelegate = self.airshipDelegate
        Airship.push.registrationDelegate = self.airshipDelegate
        Airship.push.pushNotificationDelegate = self.airshipDelegate
        Airship.preferenceCenter.openDelegate = self.airshipDelegate
        Airship.messageCenter.displayDelegate = self.airshipDelegate

        Task {
            let updates = await Airship.push.notificationStatusUpdates.map {
                NotificationStatus(airshipStatus: $0)
            }

            for await update in updates {
                AirshipProxyEventEmitter.shared.addEvent(
                    NotificationStatusChangedEvent(status: update),
                    replacePending: true
                )
            }
        }

        Task {
            for await update in await Airship.featureFlagManager.featureFlagStatusUpdates {
                guard let status = update as? FeatureFlagUpdateStatus else { continue }
                AirshipProxyEventEmitter.shared.addEvent(
                    FeatureFlagStatusChangedEvent(status: FeatureFlagStatusProxy(status: status)),
                    replacePending: true
                )
            }
        }

        let displayedEvents = Airship.inAppAutomation.inAppMessaging.messageDisplayedEvents
        Task {
            await AirshipInAppProxy.forwardDisplayedEvents(
                displayedEvents,
                to: AirshipProxyEventEmitter.shared
            )
        }

        Task {
            await EmbeddedEventEmitter.shared.start()
        }

        let delegate = self.airshipDelegate
        NotificationCenter.default.addObserver(
            forName: AirshipNotifications.MessageCenterListUpdated.name,
            object: nil,
            queue: .main
        ) { _ in
            MainActor.assumeIsolated {
                delegate?.messageCenterInboxUpdated()
            }
        }

        NotificationCenter.default.addObserver(
            forName: AirshipNotifications.ChannelCreated.name,
            object: nil,
            queue: .main
        ) { _ in
            MainActor.assumeIsolated {
                delegate?.channelCreated()
            }
        }

        NotificationCenter.default.addObserver(
            forName: AppStateTracker.didBecomeActiveNotification,
            object: nil,
            queue: .main
        ) { _ in
            MainActor.assumeIsolated {
                // A recorded tap never reaches our delegate if push is disabled or the app handles responses itself.
                let tapPending = Airship.analytics.conversionSendID != nil
                    && Airship.privacyManager.isEnabled(.push)
                    && Airship.push.onNotificationResponseReceived == nil
                LaunchDeepLinkTracker.shared.onAppBecameActive(tapPending: tapPending)
            }
        }

        NotificationCenter.default.addObserver(
            forName: AppStateTracker.didEnterBackgroundNotification,
            object: nil,
            queue: .main
        ) { _ in
            MainActor.assumeIsolated {
                LaunchDeepLinkTracker.shared.onAppEnteredBackground()
            }
        }

        if AppStateTracker.shared.state == .active {
            // A takeOff from `+load` also reads `.active`, before UIApplication exists; its didBecomeActive
            // still comes and replaces this wait, while a takeOff after activation gets none.
            LaunchDeepLinkTracker.shared.resolveLaunch(after: AirshipProxy.launchTapGracePeriod)
        }

        Airship.push.defaultPresentationOptions = self.proxyStore.foregroundPresentationOptions

        if let categories = self.loadCategories() {
            Airship.push.customCategories = categories
        }

        self.delegate?.onAirshipReady()
        AirshipProxy.extender?.onAirshipReady()
    }

    private func loadCategories() -> Set<UNNotificationCategory>? {
        let categoriesPath = Bundle.main.path(
            forResource: "UACustomNotificationCategories",
            ofType: "plist"
        )

        guard let categoriesPath = categoriesPath else {
            return nil
        }

        return NotificationCategories.createCategories(
            fromFile: categoriesPath
        )
    }

    @MainActor
    private func makeConfig() -> AirshipConfig {
        var airshipConfig: AirshipConfig = delegate?.loadDefaultConfig() ?? (try? AirshipConfig.default()) ?? AirshipConfig()
        airshipConfig.requireInitialRemoteConfigEnabled = true

        if let config = self.proxyStore.config {
            AirshipLogger.debug("Applying ProxyConfig to AirshipConfig")
            airshipConfig.applyProxyConfig(proxyConfig: config)
        } else {
            AirshipLogger.debug("No proxy config in store, using default/delegate config")
        }

        AirshipProxy.extender?.extendConfig(config: &airshipConfig)

        return airshipConfig
    }
}

