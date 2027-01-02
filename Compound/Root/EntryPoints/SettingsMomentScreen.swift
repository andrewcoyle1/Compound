//
//  SettingsMomentScreen.swift
//  Compound
//
//  Settings at one moment, for screenshots and previews. Changes stay on the screen and are never saved.
//

import SwiftUI
import UserNotifications

/// Named by the launch argument that opens it, which `scripts/screenshots.sh` finds here.
enum SettingsMoment: String, CaseIterable {
    case yours = "STARTSCREEN_SET_YOURS"
    case untouched = "STARTSCREEN_SET_NONE"
    case train = "STARTSCREEN_SET_TRAIN"
    case account = "STARTSCREEN_SET_YOU"
    case rest = "STARTSCREEN_SET_REST"
    case units = "STARTSCREEN_SET_UNITS"
    case reminders = "STARTSCREEN_SET_BELL_OFF"
    case feedback = "STARTSCREEN_SET_FEEDBACK"
    case point = "STARTSCREEN_SET_POINT"
    case alerts = "STARTSCREEN_SET_ALERTS"
    case justNow = "STARTSCREEN_SET_JUST_NOW"
    case words = "STARTSCREEN_SET_WORDS"
    case closest = "STARTSCREEN_SET_CLOSEST"
    case all = "STARTSCREEN_SET_ALL"
    case whoSees = "STARTSCREEN_SET_WHO_SEES"
    case asFriend = "STARTSCREEN_SET_AS_FRIEND"
    case takeOut = "STARTSCREEN_SET_TAKE_OUT"
    case levels = "STARTSCREEN_SET_LEVELS"
    case workoutScreen = "STARTSCREEN_SET_WORKOUT"
    case restMore = "STARTSCREEN_SET_REST_MORE"
    case restLengths = "STARTSCREEN_SET_REST_LENGTHS"
    case progression = "STARTSCREEN_SET_PROGRESSION"
    case foodLog = "STARTSCREEN_SET_FOOD_LOG"
    case burn = "STARTSCREEN_SET_BURN"
    case methods = "STARTSCREEN_SET_METHODS"
    case connections = "STARTSCREEN_SET_CONNECTIONS"
    case progress = "STARTSCREEN_SET_PROGRESS"
    case elsewhere = "STARTSCREEN_SET_ELSEWHERE"
    case unreadable = "STARTSCREEN_SET_UNREADABLE"
    case unsent = "STARTSCREEN_SET_UNSENT"
    case healthSilent = "STARTSCREEN_SET_HEALTH_SILENT"
    case letGo = "STARTSCREEN_SET_STRAVA_LET_GO"
    case foodOff = "STARTSCREEN_SET_FOOD_OFF"
    case gone = "STARTSCREEN_SET_GONE"
}

struct SettingsMomentScreen: View {
    let builder: CoreBuilder
    let router: AnyRouter
    let moment: SettingsMoment

    var body: some View {
        let sample = SettingsSample(base: builder.interactor, moment: moment)
        let coreRouter = CoreRouter(router: router, builder: builder)
        switch moment {
        case .yours, .untouched, .train, .account, .elsewhere, .unreadable:
            SettingsView(presenter: home(sample, router: coreRouter))
        case .rest:
            page(.rest, sample: sample, router: coreRouter)
        case .units:
            page(.units, sample: sample, router: coreRouter)
        case .reminders:
            page(.reminders, sample: sample, router: coreRouter)
        case .feedback:
            page(.feedback, sample: sample, router: coreRouter)
        case .point, .alerts, .justNow, .words, .closest, .all:
            FindSettingView(presenter: find(sample, router: coreRouter), delegate: FindSettingDelegate())
        case .whoSees:
            WhoSeesView(presenter: WhoSeesPresenter(interactor: sample, router: coreRouter))
        default:
            ownPage
        }
    }

    /// The pages that look after their own settings, on the Mock app's.
    @ViewBuilder private var ownPage: some View {
        switch moment {
        case .workoutScreen: builder.workoutSettingsView(router: router, delegate: WorkoutSettingsDelegate())
        case .restMore: builder.restTimerSettingsView(router: router, delegate: RestTimerSettingsDelegate())
        case .restLengths: builder.timerDurationView(router: router, delegate: TimerDurationDelegate())
        case .progression: builder.smartProgressionSettingsView(router: router, delegate: SmartProgressionSettingsDelegate())
        case .foodLog: builder.foodLogSettingsView(router: router, delegate: FoodLogSettingsDelegate())
        case .burn: builder.expenditureSettingsView(router: router, delegate: ExpenditureSettingsDelegate())
        case .methods: builder.methodsAndSourcesView(router: router, delegate: MethodsAndSourcesDelegate())
        case .connections: builder.integrationsView(router: router, delegate: IntegrationsDelegate())
        case .healthSilent, .letGo:
            IntegrationsView(
                presenter: IntegrationsPresenter(interactor: ConnectionsSample(moment: moment), router: CoreRouter(router: router, builder: builder)),
                delegate: IntegrationsDelegate()
            )
        case .asFriend: builder.socialProfileView(router: router, delegate: SocialProfileDelegate(user: builder.interactor.currentUser ?? .mock, isAsFriend: true))
        case .takeOut: builder.takeDataOutView(router: router)
        case .levels: builder.machineLevelsView(router: router, delegate: MachineLevelsDelegate(machineName: "Leg Press", levels: .constant(nil)))
        case .unsent: builder.unsentWorkView(delegate: UnsentWorkDelegate(work: .mock, onSignOut: { }))
        case .foodOff: TrainingOnlyView(presenter: TrainingOnlyPresenter(interactor: SettingsSample(base: builder.interactor, moment: moment)))
        case .gone: GoneView(delegate: GoneDelegate(owner: .mock, onSeeOthers: { }), onClose: { })
        default: builder.customiseAnalyticsView(router: router, delegate: CustomiseAnalyticsDelegate())
        }
    }

    private func home(_ sample: SettingsSample, router: CoreRouter) -> SettingsPresenter {
        let presenter = SettingsPresenter(interactor: sample, router: router, defaults: sample.defaults)
        if moment == .train { presenter.group = .train }
        if moment == .account { presenter.group = .you }
        return presenter
    }

    private func page(_ page: SettingPage, sample: SettingsSample, router: CoreRouter) -> some View {
        SettingPageView(presenter: SettingPagePresenter(interactor: sample, router: router), delegate: SettingPageDelegate(page: page))
    }

    private func find(_ sample: SettingsSample, router: CoreRouter) -> FindSettingPresenter {
        let words: String? = switch moment {
        case .words: String(localized: "too loud")
        case .closest: "stone"
        default: nil
        }
        let delegate = FindSettingDelegate(words: words, mode: moment == .justNow ? .justNow : .point, moment: moment == .all ? .anything : nil)
        let presenter = FindSettingPresenter(interactor: sample, router: router, delegate: delegate, log: sample.log, onPlace: { _ in })
        if moment == .alerts { presenter.scene = .alerts }
        if moment == .point { presenter.picked = .setting(.restSound) }
        return presenter
    }
}

@Observable
@MainActor
final class SettingsSample: SettingsInteractor, FindSettingInteractor, WhoSeesInteractor, TrainingOnlyInteractor {
    private let base: CoreInteractor
    private let moment: SettingsMoment
    let defaults: UserDefaults

    var currentUser: UserModel?
    var workoutSettings = WorkoutSettings(authorId: "me")
    var foodLogSettings = FoodLogSettings(authorId: "me")
    var nutritionStrategySettings = NutritionStrategySettings(authorId: "me")
    var privateUserSettings = PrivateUserSettings()
    private(set) var feedbackSwitches = FeedbackSwitches()
    let isAuthorised: UNAuthorizationStatus
    let log: JustNowLog

    init(base: CoreInteractor, moment: SettingsMoment) {
        self.base = base
        self.moment = moment
        isAuthorised = moment == .reminders ? .denied : .authorized
        let defaults = UserDefaults(suiteName: "settings-moment") ?? .standard
        // What an earlier picture left would read as a change made elsewhere.
        defaults.removePersistentDomain(forName: "settings-moment")
        self.defaults = defaults
        log = JustNowLog(defaults: defaults)
        let blocked = moment == .whoSees ? UserModel.mocks.prefix(1).map(\.userId) : []
        currentUser = Self.user(units: SettingUnits(weight: moment == .untouched ? .kilograms : .pounds, height: .centimeters, distance: .kilometers), blocked: blocked)
        if moment == .whoSees { privateUserSettings.mutedUserIds = UserModel.mocks.dropFirst().prefix(1).map(\.userId) }
        guard moment != .untouched else { return }
        workoutSettings.restTimes.heavy = 240
        if moment == .elsewhere {
            SeenSettings(userId: "me", defaults: defaults).keep(.rest(workoutSettings.restTimes), for: .rest)
            workoutSettings.restTimes.heavy = 210
        }
        privateUserSettings.socialPushStreakReminder = true
        guard moment == .justNow else { return }
        log.add(.keptScreenOn, at: .now.addingTimeInterval(-1_800))
        log.add(.beeped, at: .now.addingTimeInterval(-120))
    }

    private static func user(units: SettingUnits, blocked: [String] = [], isPrivate: Bool = false) -> UserModel {
        UserModel(
            userId: "me", submittedFirstName: "Alex",
            submittedLengthUnitPreference: units.height, submittedWeightUnitPreference: units.weight, submittedDistanceUnitPreference: units.distance,
            blockedUserIds: blocked, isPrivate: isPrivate
        )
    }

    private var units: SettingUnits { SettingUnits(user: currentUser, locale: .current) }

    // MARK: - The account

    var auth: UserAuthInfo? { UserAuthInfo(uid: "me", isAnonymous: false, authProviders: [.apple]) }
    var currentGoal: WeightGoal? { base.currentGoal }
    var currentDietPlan: DietPlan? { base.currentDietPlan }
    var isPremium: Bool { true }
    var isPaywallOn: Bool { false }
    var activityNotifications: [ActivityNotificationModel] { ActivityNotificationModel.mocks }
    func signOut() async throws { }
    func unsentWork() async -> UnsentWork { UnsentWork() }
    var hasReadSettings: Bool { moment != .unreadable }
    func hasUnreadableSettings() async -> Bool { moment == .unreadable }
    func reloadSettings() async { }
    var isTrainingOnly: Bool { moment == .foodOff }
    func setTrainingOnly(_ isOn: Bool) async { }
    func myInvite() async throws -> InviteModel { try await base.myInvite() }
    func updatePrivacy(isPrivate: Bool) async throws { currentUser = Self.user(units: units, blocked: currentUser?.blockedUserIds ?? [], isPrivate: isPrivate) }
    func fetchUsers(userIds: [String]) async throws -> [UserModel] { UserModel.mocks.filter { userIds.contains($0.userId) } }
    func unblockUser(userId: String) async throws { currentUser = Self.user(units: units, isPrivate: currentUser?.isPrivate ?? false) }

    // MARK: - Kept on the screen

    func saveWorkoutSettings(_ settings: WorkoutSettings) async throws { workoutSettings = settings }
    func saveFoodLogSettings(_ settings: FoodLogSettings) async throws { foodLogSettings = settings }
    func saveNutritionStrategySettings(_ settings: NutritionStrategySettings) async throws { nutritionStrategySettings = settings }
    func updatePrivateUserSettings(_ change: (inout PrivateUserSettings) -> Void) async throws { change(&privateUserSettings) }
    func setFeedbackSwitches(_ switches: FeedbackSwitches) { feedbackSwitches = switches }
    func setMealReminders(isEnabled: Bool) async throws { privateUserSettings.pushMealReminders = isEnabled }
    func requestPushAuthorisation() async throws -> Bool { true }
    func coachSetIsOn(_ isOn: Bool) async throws { privateUserSettings.coachEnabled = isOn }
    func coachWithdrawConsent() async throws { privateUserSettings.coachConsent = false }

    func updateUnitPreferences(length: LengthUnitPreference, weight: WeightUnitPreference, distance: DistanceUnitPreference) async throws {
        currentUser = Self.user(units: SettingUnits(weight: weight, height: length, distance: distance))
    }

    // MARK: - Shared by every screen

    var isOffline: Bool { false }
    func trackEvent(eventName: String, parameters: [String: Any]?, type: LogType) { }
    func trackEvent(event: AnyLoggableEvent) { }
    func trackEvent(event: LoggableEvent) { }
    func trackScreenEvent(event: LoggableEvent) { }
    func playHaptic(option: HapticOption) { }
    func showAppToast(_ toast: AppToast) { }
}

/// Apple Health and Strava after each stopped.
@MainActor
final class ConnectionsSample: IntegrationsInteractor {
    private let moment: SettingsMoment

    init(moment: SettingsMoment) { self.moment = moment }

    var stravaAthlete: StravaAthlete? {
        moment == .letGo ? nil : StravaAthlete(id: 1, firstname: "Alex", lastname: "Runner", profile: nil)
    }
    var stravaPendingUploadCount: Int { moment == .letGo ? 3 : 0 }
    var stravaBackfillCount: Int { 0 }
    var stravaLetGoAt: Date? { moment == .letGo ? Date().addingTimeInterval(-3 * 86_400) : nil }
    var stravaPostedCount: Int { 34 }
    var stepsHistory: [StepsModel] {
        let date = Date().addingTimeInterval(moment == .healthSilent ? -4 * 86_400 : 0)
        return [StepsModel(
            id: "steps", authorId: "me", number: 6_200, date: date, source: .healthkit, dateCreated: date, dateModified: date, deletedAt: nil, healthKitId: nil
        )]
    }
    func stravaAuthenticate() async throws { }
    func stravaDisconnect() async throws { }
    func stravaRefreshConnection() async { }
    func stravaQueueBackfill() -> Int { 0 }
    func stravaSyncPendingUploads() async { }
    func stravaTestUpload() async throws { }
    func syncStepsFromHealthKit(fromScratch: Bool) async { }
    func canRequestHealthDataAuthorisation() -> Bool { false }
    func requestHealthKitAuthorisation(for scope: HealthDataScope) async throws { }

    var isOffline: Bool { false }
    func trackEvent(eventName: String, parameters: [String: Any]?, type: LogType) { }
    func trackEvent(event: AnyLoggableEvent) { }
    func trackEvent(event: LoggableEvent) { }
    func trackScreenEvent(event: LoggableEvent) { }
    func playHaptic(option: HapticOption) { }
    func showAppToast(_ toast: AppToast) { }
}
