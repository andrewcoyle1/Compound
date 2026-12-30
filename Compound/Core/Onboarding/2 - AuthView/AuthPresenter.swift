//
//  AuthPresenter.swift
//  Compound
//
//  Created by Andrew Coyle on 20/10/2025.
//

import SwiftUI

@Observable
@MainActor
class AuthPresenter {
    private let interactor: AuthInteractor
    private let router: AuthRouter
    private let delegate: AuthDelegate

    /// What this phone holds that the account signed in to doesn't.
    private var phoneLogs: PhoneLogs?
    private(set) var didTriggerLogin: Bool = false
    private(set) var currentAuthTask: Task<Void, Never>?
    
    var currentUser: UserModel? {
        interactor.currentUser
    }

    init(
        interactor: AuthInteractor,
        router: AuthRouter,
        delegate: AuthDelegate = AuthDelegate()
    ) {
        self.interactor = interactor
        self.router = router
        self.delegate = delegate
    }

    /// Opened from the first screen, by someone who says they have an account.
    var isWelcome: Bool { delegate.isWelcome }

    /// The latest first.
    var workouts: [WorkoutSessionModel] {
        interactor.workoutSessions.filter(\.isFinishedWorkout).sorted { $0.dateCreated > $1.dateCreated }
    }

    func onViewAppear() {
        interactor.trackScreenEvent(event: Event.onAppear)
    }

    func onViewDisappear() {
        interactor.trackEvent(event: Event.onDisappear)
    }
    
    func endTask() {
        router.dismissModal()
        currentAuthTask = nil
    }
    
    // MARK: Sign In Apple
    func onSignInApplePressed() {
        // Cancel any existing auth task to prevent race conditions
        currentAuthTask?.cancel()
        
        currentAuthTask = Task {
            // Task Management
            router.showLoadingModal()

            defer {
                endTask()
            }

            // Begin auth
            interactor.trackEvent(event: Event.appleAuthStart)
            do {
                // Get UserAuthInfo
                let (userAuthInfo, isNewUser) = try await interactor.signInApple()
                interactor.trackEvent(event: Event.appleAuthSuccess)

                // Proceed immediately to signing in the user on success
                handleOnAuthSuccess(user: userAuthInfo, isNewUser: isNewUser)
            } catch {
                interactor.trackEvent(event: Event.appleAuthFail(error: error))
                router.showAlert(
                    title: String(localized: "Error Signing in with Apple"),
                    subtitle: String(localized: "Please check your internet connection and try again"),
                    buttons: {
                        AnyView(
                            HStack {
                                Button("Cancel", role: .cancel) { }
                                Button("Try Again") {
                                    self.onSignInApplePressed()
                                }
                            }
                        )
                    }
                )
            }
        }
    }

    // MARK: Sign In Google
    func onSignInGooglePressed() {
        // Cancel any existing auth task to prevent race conditions
        currentAuthTask?.cancel()
        
        currentAuthTask = Task {
            // Task Management
            router.showLoadingModal()

            defer {
                endTask()
            }
            
            // Begin auth
            interactor.trackEvent(event: Event.googleAuthStart)
            do {
                let (userAuthInfo, isNewUser) = try await interactor.signInGoogle()
                interactor.trackEvent(event: Event.googleAuthSuccess)

                // Proceed immediately to signing in the user on success
                handleOnAuthSuccess(user: userAuthInfo, isNewUser: isNewUser)
            } catch {
                interactor.trackEvent(event: Event.googleAuthFail(error: error))
                router.showAlert(
                    title: String(localized: "Error Signing in with Google"),
                    subtitle: String(localized: "Please check your internet connection and try again"),
                    buttons: {
                        AnyView(
                            HStack {
                                Button("Cancel", role: .cancel) { }
                                Button("Try Again") {
                                    self.onSignInGooglePressed()
                                }
                            }
                        )
                    }
                )
            }
        }
    }
    
    // MARK: User Log In
    func handleOnAuthSuccess(user: UserAuthInfo, isNewUser: Bool) {
        // Cancel any existing auth task to prevent conflicts
        currentAuthTask?.cancel()
        
        currentAuthTask = Task {
            
            didTriggerLogin = true
            // Task Management
            router.showLoadingModal()

            defer {
                endTask()
            }
            
            // Begin user login
            interactor.trackEvent(event: Event.userLoginStart)
            keepPhoneLogs()
            // Linked to the account this phone already had, which keeps its id and everything in it.
            // Firebase may still call it new, and a new profile would be written over the old one.
            let isLinked = currentUser?.userId == user.uid
            do {
                try await interactor.logIn(user: user, isNewUser: isNewUser && !isLinked)
                interactor.trackEvent(event: Event.userLoginSuccess)
                if isLinked { await saveIdentity(user) }

                // The profile lands when the sync engine's listener next emits, not when `logIn`
                // returns, so this can lose the race. Returning silently left the user on the auth
                // screen after a *successful* login, with a Success event and no destination — the
                // one shape analytics could not tell from a user who simply stopped here.
                guard currentUser != nil else {
                    interactor.trackEvent(event: Event.userLoginNoCurrentUser)
                    return
                }
                if let phoneLogs, !phoneLogs.isEmpty, phoneLogs.userId != user.uid {
                    askAboutPhoneLogs(phoneLogs, userId: user.uid)
                } else {
                    leave()
                }
            } catch {
                interactor.trackEvent(event: Event.userLoginFail(error: error))
                router.showAlert(
                    title: String(localized: "Error Logging In"),
                    subtitle: String(localized: "Please check your internet connection and try again."),
                    buttons: {
                        AnyView(
                            HStack {
                                Button(role: .cancel) {
                                    self.didTriggerLogin = false
                                } label: {
                                    Text("Cancel")
                                }
                                Button("Try Again") {
                                    self.handleOnAuthSuccess(user: user, isNewUser: isNewUser)
                                }
                            }
                        )
                    }
                )
            }
        }
    }
    
    // MARK: Afterwards

    /// Everything can be logged before there is an account, so nothing is left to ask: straight in.
    private func leave() {
        if !interactor.isPremium {
            interactor.trackEvent(event: Event.paywallShownAfterLogin)
            router.showSubscriptionView()
        } else if isWelcome {
            router.switchToCoreModule()
        } else {
            router.dismissScreen()
        }
    }

    /// The profile was written before there was a name behind it.
    private func saveIdentity(_ user: UserAuthInfo) async {
        var data: [String: any DMCodableSendable] = [
            UserModel.CodingKeys.isAnonymous.rawValue: user.isAnonymous,
            UserModel.CodingKeys.authProviders.rawValue: user.authProviders.map(\.rawValue)
        ]
        data[UserModel.CodingKeys.email.rawValue] = user.email
        data[UserModel.CodingKeys.displayName.rawValue] = user.displayName
        data[UserModel.CodingKeys.firstName.rawValue] = user.firstName
        data[UserModel.CodingKeys.lastName.rawValue] = user.lastName
        do {
            try await interactor.updateUser(data: data)
        } catch {
            interactor.trackEvent(event: Event.saveIdentityFail(error: error))
        }
    }

    /// Before the switch, while they can still be read. A second try keeps what the first one read.
    private func keepPhoneLogs() {
        guard phoneLogs == nil, let user = currentUser, user.isAnonymous != false else { return }
        phoneLogs = PhoneLogs(
            userId: user.userId,
            workouts: interactor.workoutSessions,
            meals: interactor.userMeals,
            weighIns: interactor.bodyMeasurements
        )
    }

    private func askAboutPhoneLogs(_ logs: PhoneLogs, userId: String) {
        router.showAlert(
            title: String(localized: "Two of you?"),
            subtitle: String(localized: "This account has its own data. Before you signed in, you logged \(logs.words) on this phone. Add them to it?"),
            buttons: {
                AnyView(
                    HStack {
                        Button("Leave Them", role: .cancel) { self.leave() }
                        Button("Add Them") { Task { await self.bringAlong(logs, userId: userId) } }
                    }
                )
            }
        )
    }

    func bringAlong(_ logs: PhoneLogs, userId: String) async {
        do {
            let copies = try logs.copies(for: userId)
            for workout in copies.workouts { try await interactor.saveWorkoutSession(workout) }
            for meal in copies.meals { try await interactor.saveMeal(meal) }
            for weighIn in copies.weighIns { try await interactor.saveBodyMeasurement(bodyMeasurement: weighIn) }
            interactor.trackEvent(event: Event.phoneLogsSuccess)
            phoneLogs = nil
            leave()
        } catch {
            interactor.trackEvent(event: Event.phoneLogsFail(error: error))
            router.showAlert(title: String(localized: "Couldn't add everything"), error: error)
        }
    }

    // MARK: Cleanup Tasks
    func cleanUp() {
        currentAuthTask?.cancel()
        currentAuthTask = nil
        
        router.dismissModal()
    }

#if DEV || MOCK
func onDevSettingsPressed() {
    router.showDevSettingsView()
}
#endif

    // MARK: Events
    enum Event: LoggableEvent {
        case onAppear
        case onDisappear
        case appleAuthStart
        case appleAuthSuccess
        case appleAuthFail(error: Error)

        case googleAuthStart
        case googleAuthSuccess
        case googleAuthFail(error: Error)
        
        case userLoginStart
        case userLoginSuccess
        case userLoginFail(error: Error)
        case userLoginNoCurrentUser

        case paywallShownAfterLogin
        case saveIdentityFail(error: Error)
        case phoneLogsSuccess
        case phoneLogsFail(error: Error)

        var eventName: String {
            switch self {
            case .onAppear: return "AuthView_Appear"
            case .onDisappear: return "AuthView_Disappear"
            case .appleAuthStart:    return "Auth_AppleAuth_Start"
            case .appleAuthSuccess:  return "Auth_AppleAuth_Success"
            case .appleAuthFail:     return "Auth_AppleAuth_Fail"
            case .googleAuthStart:   return "Auth_GoogleAuth_Start"
            case .googleAuthSuccess: return "Auth_GoogleAuth_Success"
            case .googleAuthFail:    return "Auth_GoogleAuth_Fail"
            case .userLoginStart:    return "Auth_UserLogin_Start"
            case .userLoginSuccess:  return "Auth_UserLogin_Success"
            case .userLoginFail:     return "Auth_UserLogin_Fail"
            case .userLoginNoCurrentUser: return "Auth_UserLogin_NoCurrentUser"
            case .saveIdentityFail:  return "Auth_SaveIdentity_Fail"
            case .phoneLogsSuccess:  return "Auth_PhoneLogs_Success"
            case .phoneLogsFail:     return "Auth_PhoneLogs_Fail"
            case .paywallShownAfterLogin: return "Auth_PaywallShownAfterLogin"
            }
        }

        var parameters: [String: Any]? {
            switch self {
            case .appleAuthFail(error: let error), .googleAuthFail(error: let error), .userLoginFail(error: let error),
                 .saveIdentityFail(error: let error), .phoneLogsFail(error: let error):
                return error.eventParameters
            default:
                return nil
            }
        }

        var type: LogType {
            switch self {
            case .appleAuthFail, .googleAuthFail, .userLoginFail, .userLoginNoCurrentUser, .saveIdentityFail, .phoneLogsFail:
                return LogType.severe
            case .paywallShownAfterLogin:
                return LogType.info
            default:
                return LogType.analytic

            }
        }
    }
}
