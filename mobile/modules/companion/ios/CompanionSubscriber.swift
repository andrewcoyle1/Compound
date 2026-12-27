import ExpoModulesCore

/// Makes the Live Activity's host as the app launches: one of its buttons can be what launched it.
public class CompanionSubscriber: ExpoAppDelegateSubscriber {
  public func application(_ application: UIApplication, didFinishLaunchingWithOptions launchOptions: [UIApplication.LaunchOptionsKey: Any]? = nil) -> Bool {
    _ = Companion.shared.activity
    return true
  }
}
