//
//  AppDelegate.swift
//  Compound
//
//  Created by Andrew Coyle on 28/10/2025.
//

import SwiftUI
import Firebase
import FirebaseMessaging
import FirebaseFirestore
import FirebaseFunctions
import FirebaseStorage
import GoogleSignIn

class AppDelegate: NSObject, UIApplicationDelegate {
    // Safe: both are set in application(_:didFinishLaunchingWithOptions:) before any use.
    var dependencies: Dependencies!
    var builder: CoreBuilder!

    #if canImport(ActivityKit) && !targetEnvironment(macCatalyst)
    /// The Live Activity's way into the app (spec: docs/specs/live-activity.md §7.1).
    ///
    /// Held here because `LiveActivityIntentHandler.current` is weak on purpose, and the app
    /// delegate is the one object that lives exactly as long as the process. A background launch
    /// for an intent runs this method before any `perform()`, so the handler is always in place.
    private var liveActivityIntentHandler: AppLiveActivityIntentHandler?
    #endif

    func application(_ application: UIApplication, didFinishLaunchingWithOptions launchOptions: [UIApplication.LaunchOptionsKey: Any]? = nil) -> Bool {
        LaunchClock.mark(.handedOver)
        // Before any manager reads the rest or the started HealthKit session.
        if let legacy = UserDefaults(suiteName: SharedWorkoutStorage.legacyAppGroupIdentifier),
           let current = SharedWorkoutStorage.sharedDefaults {
            SharedWorkoutStorage.migrateLegacy(from: legacy, to: current)
        }

        var config: BuildConfiguration
        
        #if MOCK
        config = .mock(scenario: .existingSignedIn)
        #elseif DEBUG
        config = .dev
        #else
        config = .prod
        #endif
        
        if Utilities.isUITesting {
            let isSignedIn = ProcessInfo.processInfo.arguments.contains("SIGNED_IN")
            config = .mock(scenario: isSignedIn ? .existingSignedIn : .newAnonymous)
        }
        
        config.configure()
        LaunchClock.mark(.firebase)
        
        // Must be called AFTER configuring Firebase
        setNotificationDelegates()

        let dependencies = Dependencies(config: config)
        self.dependencies = dependencies
        LaunchClock.mark(.managers)
        self.builder = CoreBuilder(interactor: CoreInteractor(container: dependencies.container))
        followDataPermission(application: application, container: dependencies.container)
        seedPushPayloadFromLaunchArguments()
        registerAppIntents()
        LaunchClock.mark(.ready)
        return true
    }

    /// No push address, no Apple Health session and no logging from the Lock Screen without the yes.
    private func followDataPermission(application: UIApplication, container: DependencyContainer) {
        var isLaunch = true
        container.resolve(DataPermissionManager.self)?.follow { [weak self] mayKeepData in
            self?.setReceivesPush(mayKeepData, application: application)
            self?.followWhatsNew(mayKeepData: mayKeepData, hadTheApp: isLaunch, container: container)
            if mayKeepData {
                self?.registerLiveActivityIntentHandler(container: container)
                self?.restoreActiveWorkout(container: container)
            } else {
                #if canImport(ActivityKit) && !targetEnvironment(macCatalyst)
                self?.liveActivityIntentHandler = nil
                #endif
            }
        }
        isLaunch = false
    }

    /// Somebody who had said yes before this launch had the app already, and is told what changed in it. Whoever says yes
    /// now is new. The Mock scheme has neither news nor tips, unless a `WhatsNewMoment` opens them.
    private func followWhatsNew(mayKeepData: Bool, hadTheApp: Bool, container: DependencyContainer) {
        #if !MOCK
        guard !Utilities.isUITesting else { return }
        if mayKeepData {
            container.resolve(WhatsNewManager.self)?.begin(hadTheApp: hadTheApp)
            AppTips.start()
        } else {
            // Signed out: whoever comes next is not told of it.
            container.resolve(WhatsNewManager.self)?.markTold()
        }
        #endif
    }

    /// Siri and Shortcuts reach the app through this interactor (see `AppIntentsBridge`). The
    /// "Start <workout>" phrases list template names, so they are refreshed once the signed-in
    /// user's data has synced.
    private func registerAppIntents() {
        AppIntentsBridge.interactor = builder.interactor
        WidgetMealHandler.current = builder.interactor
        NotificationCenter.default.addObserver(forName: Constants.remoteDataSyncDidComplete, object: nil, queue: .main) { _ in
            CompoundAppShortcuts.updateAppShortcutParameters()
        }
    }
    
    /// Registered for every configuration, mock included, so the Mock scheme exercises the same
    /// path the device does.
    private func registerLiveActivityIntentHandler(container: DependencyContainer) {
        #if canImport(ActivityKit) && !targetEnvironment(macCatalyst)
        let handler = AppLiveActivityIntentHandler(
            // Safe: Dependencies registers every one of these for every BuildConfiguration.
            workoutSessionManager: container.resolve(WorkoutSessionManager.self)!,
            hkWorkoutManager: container.resolve(HKWorkoutManager.self)!,
            liveActivityUpdater: container.resolve(LiveActivityManager.self)!,
            workoutSettingsManager: container.resolve(WorkoutSettingsManager.self)!,
            exerciseSettingsManager: container.resolve(ExerciseSettingsManager.self)!,
            exerciseModelManager: container.resolve(ExerciseModelManager.self)!,
            gymProfileManager: container.resolve(GymProfileManager.self)!,
            mesocycleManager: container.resolve(MesocycleManager.self)!,
            userManager: container.resolve(UserManager.self)!,
            macrocycleManager: container.resolve(MacrocycleManager.self),
            trainingPlanManager: container.resolve(TrainingPlanManager.self),
            stravaManager: container.resolve(StravaManager.self),
            logManager: container.resolve(LogManager.self)!,
            openLogs: { [weak self] in await self?.builder.interactor.openKeptLogs() },
            willFinish: { [weak self] session in
                await self?.builder.interactor.refreshTrainingReminders(with: session)
                self?.builder.interactor.putOnGroupBars(session)
            }
        )
        liveActivityIntentHandler = handler
        LiveActivityIntentHandler.current = handler
        #endif
    }

    /// A workout that was running when the process was killed: its rest, its pause and its Apple
    /// Health session come back before any screen or Live Activity intent reads them
    /// (docs/specs/workout-tracker/system.md §5, "App killed mid-set").
    private func restoreActiveWorkout(container: DependencyContainer) {
        #if canImport(ActivityKit) && !targetEnvironment(macCatalyst)
        guard let hkWorkoutManager = container.resolve(HKWorkoutManager.self),
              let workoutSessionManager = container.resolve(WorkoutSessionManager.self) else { return }
        let activeSession = workoutSessionManager.activeSession
        hkWorkoutManager.restoreAfterLaunch(activeSession: activeSession)
        if let activeSession {
            Task { await hkWorkoutManager.recoverHealthKitSession(for: activeSession) }
        }
        #endif
    }

    /// `PUSH_PAYLOAD_JSON '{"type":"follow_request"}'` as launch arguments stands in for a push
    /// tapped to launch the app, which the simulator cannot deliver on its own.
    private func seedPushPayloadFromLaunchArguments() {
        #if MOCK || DEBUG
        let arguments = ProcessInfo.processInfo.arguments
        guard
            let index = arguments.firstIndex(of: "PUSH_PAYLOAD_JSON"),
            arguments.indices.contains(index + 1),
            let data = arguments[index + 1].data(using: .utf8),
            let payload = try? JSONSerialization.jsonObject(with: data) as? [AnyHashable: Any]
        else { return }
        storePendingDeepLink(DeepLink(pushUserInfo: payload))
        #endif
    }

    private func setNotificationDelegates() {
        UNUserNotificationCenter.current().delegate = self
        UNUserNotificationCenter.current().setNotificationCategories(TrainingReminderAction.categories.union(PushCategory.categories))
        #if !MOCK
        // Only need to set Firebase Messaging if Firebase is configured
        Messaging.messaging().delegate = self
        #endif
    }

    /// Off in Info.plist too, because Firebase starts before this is read.
    private func setReceivesPush(_ isOn: Bool, application: UIApplication) {
        #if !MOCK
        Messaging.messaging().isAutoInitEnabled = isOn
        #endif
        if isOn {
            application.registerForRemoteNotifications()
        } else {
            application.unregisterForRemoteNotifications()
        }
    }

}

/// Firbase Cloud Messaging Docs: https://firebase.google.com/docs/cloud-messaging/ios/client
extension AppDelegate: UNUserNotificationCenterDelegate {
    
    func application(_ application: UIApplication, didRegisterForRemoteNotificationsWithDeviceToken deviceToken: Data) {
        Messaging.messaging().apnsToken = deviceToken
    }
    
    func application(_ application: UIApplication, didFailToRegisterForRemoteNotificationsWithError error: any Error) {
        #if DEBUG
        print("🚨 didFailToRegisterForRemoteNotificationsWithError: \(error.localizedDescription)")
        #endif
    }
    
    nonisolated func userNotificationCenter(
        _ center: UNUserNotificationCenter,
        willPresent notification: UNNotification,
        withCompletionHandler completionHandler: @escaping (UNNotificationPresentationOptions) -> Void
    ) {
        // With the app in front the tracker plays its own rest-over sound and haptic, and social
        // activity already shows in the app, so neither banners over the screen.
        let type = notification.request.content.userInfo["type"] as? String
        completionHandler(PushManager.foregroundPresentation(identifier: notification.request.identifier, type: type))
    }

    nonisolated func userNotificationCenter(_ center: UNUserNotificationCenter, didReceive response: UNNotificationResponse) async {
        // FCM puts the message's `data` keys at the top level of userInfo, beside `aps` — reading
        // only `aps` meant no tap ever carried a destination. Parsed here because userInfo is not
        // Sendable; `DeepLink` is.
        let action = TrainingReminderAction(rawValue: response.actionIdentifier)
        if action == .notToday {
            await putOffTraining(response.notification.request.content, center: center)
            return
        }
        let deepLink = action?.deepLink ?? DeepLink(pushUserInfo: response.notification.request.content.userInfo)
        await storePendingDeepLink(deepLink)
        // Opening a notification is reading it: the icon's count clears now, not only once the
        // Notifications screen is opened.
        try? await center.setBadgeCount(0)
    }

    /// "Not Today" on a training reminder: the same words tomorrow, at the same time. It can arrive with the
    /// app not running and nothing loaded yet, so it needs no more than the reminder itself.
    private nonisolated func putOffTraining(_ content: UNNotificationContent, center: UNUserNotificationCenter) async {
        center.removePendingNotificationRequests(withIdentifiers: LocalReminder.trainingIds)
        let calendar = Calendar.current
        let now = Date()
        await rememberTrainingMoved(on: now)
        guard let minutes = content.userInfo[LocalReminder.minutesKey] as? Int,
              let tomorrow = calendar.date(byAdding: .day, value: 1, to: calendar.startOfDay(for: now)) else { return }
        let time = calendar.dateComponents([.year, .month, .day, .hour, .minute], from: TrainingHabit.date(minutes, on: tomorrow, calendar: calendar))
        try? await center.add(UNNotificationRequest(
            identifier: LocalReminder.trainingIds[0], content: content,
            trigger: UNCalendarNotificationTrigger(dateMatching: time, repeats: false)
        ))
    }

    private func rememberTrainingMoved(on date: Date) {
        guard let userId = builder?.interactor.userId else { return }
        ReminderStore(userId: userId).trainingMemory.movedOn = date
    }

    /// Parks the destination on `PushManager` and tells a tab bar already on screen to take it. On a
    /// cold start nothing is listening yet; `logIn` and the tab bar's appear pick it up instead.
    private func storePendingDeepLink(_ deepLink: DeepLink?) {
        guard let deepLink else { return }
        dependencies?.container.resolve(PushManager.self)?.storePendingDeepLink(deepLink)
        NotificationCenter.default.post(name: .pushNotification, object: nil)
    }
}

extension AppDelegate: MessagingDelegate {
    
    nonisolated func messaging(_ messaging: Messaging, didReceiveRegistrationToken fcmToken: String?) {
        NotificationCenter.default.postFCMToken(token: fcmToken ?? "")
    }
}

enum MockScenario {
    case newAnonymous
    case existingSignedOut
    case existingSignedIn
}

enum BuildConfiguration {
    case mock(scenario: MockScenario), dev, prod
    
    func configure() {
        switch self {
        case .mock:
            break
        case .dev:
            // Deliberate launch crash: the app cannot run without its Firebase plist (see CLAUDE.md First-Time Setup).
            let plist = Bundle.main.path(forResource: "GoogleService-Info-Dev", ofType: "plist")!
            let options = FirebaseOptions(contentsOfFile: plist)!
            #if targetEnvironment(simulator)
            AppCheck.setAppCheckProviderFactory(DebugAppCheckProviderFactory())
            #else
            let providerFactory = MyAppCheckProviderFactory()
            AppCheck.setAppCheckProviderFactory(providerFactory)
            #endif
            FirebaseApp.configure(options: options)
            Self.configureGoogleSignInAppCheck(apiKey: options.apiKey)
            Analytics.setAnalyticsCollectionEnabled(DataPermissionManager.storedSharesStatistics)
            #if DEBUG
            if NetworkMonitor.isOfflineTesting {
                Self.pointFirebaseAtUnreachableHost()
            }
            #endif
            
        case .prod:
            // Deliberate launch crash: the app cannot run without its Firebase plist (see CLAUDE.md First-Time Setup).
            let plist = Bundle.main.path(forResource: "GoogleService-Info-Prod", ofType: "plist")!
            let options = FirebaseOptions(contentsOfFile: plist)!
            let providerFactory = MyAppCheckProviderFactory()
            AppCheck.setAppCheckProviderFactory(providerFactory)
            FirebaseApp.configure(options: options)
            Self.configureGoogleSignInAppCheck(apiKey: options.apiKey)
            Analytics.setAnalyticsCollectionEnabled(DataPermissionManager.storedSharesStatistics)
        }
        // Started now so it has a path by the time anything asks.
        _ = NetworkMonitor.shared
    }

    /// Google Sign-In 8 attaches its own App Check token to the OAuth request, separate from
    /// Firebase's. The OAuth client enforces it, so without this call Google answers
    /// "We cannot verify the authenticity of this app … Token failed" (Error 400: invalid_request).
    /// The simulator uses the same debug token as Firebase App Check, registered in the console.
    /// The token exchange is addressed to `oauthClients/{GIDClientID}`, read from Info.plist; the
    /// per-configuration `INFOPLIST_KEY_GIDClientID` build setting supplies it.
    private static func configureGoogleSignInAppCheck(apiKey: String?) {
        #if targetEnvironment(simulator)
        guard let apiKey else { return }
        GIDSignIn.sharedInstance.configureDebugProvider(withAPIKey: apiKey) { error in
            if let error { print("GIDSignIn App Check debug configure failed: \(error)") }
        }
        #elseif !targetEnvironment(macCatalyst)
        GIDSignIn.sharedInstance.configure { error in
            if let error { print("GIDSignIn App Check configure failed: \(error)") }
        }
        #endif
    }

    #if DEBUG
    /// `OFFLINE_TESTING` on the Development scheme: Firestore, Functions and Storage talk to an
    /// address that never answers, which is how a device with no signal behaves — writes queue,
    /// reads fall back to the cache, and anything awaiting the server waits. Must run before the
    /// first use of each, which is why it is here and not in `Dependencies`.
    private static func pointFirebaseAtUnreachableHost() {
        let host = "10.255.255.1"
        Firestore.firestore().useEmulator(withHost: host, port: 8080)
        Functions.functions(region: "us-central1").useEmulator(withHost: host, port: 5001)
        Storage.storage().useEmulator(withHost: host, port: 9199)
    }
    #endif
}
