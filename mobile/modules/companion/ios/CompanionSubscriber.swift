import ExpoModulesCore

/// Makes the Live Activity's host as the app launches: one of its buttons can be what launched it.
public class CompanionSubscriber: ExpoAppDelegateSubscriber {
  public func application(_ application: UIApplication, didFinishLaunchingWithOptions launchOptions: [UIApplication.LaunchOptionsKey: Any]? = nil) -> Bool {
    _ = Companion.shared.activity
    return true
  }

  /// One of the icon's quick actions, the one that launched the app included. Signed out, it only opens the app.
  public func application(_ application: UIApplication, performActionFor shortcutItem: UIApplicationShortcutItem, completionHandler: @escaping (Bool) -> Void) {
    let type = shortcutItem.type
    Task { @MainActor in _ = try? await Companion.shared.ask("quickAction", ["type": type]) }
    completionHandler(true)
  }
}
