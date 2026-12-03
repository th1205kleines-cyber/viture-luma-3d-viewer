import UIKit

@main
final class AppDelegate: UIResponder, UIApplicationDelegate {
    func application(
        _ application: UIApplication,
        didFinishLaunchingWithOptions launchOptions: [UIApplication.LaunchOptionsKey: Any]? = nil
    ) -> Bool {
        AppModel.shared.start()
        return true
    }

    func application(
        _ application: UIApplication,
        configurationForConnecting connectingSceneSession: UISceneSession,
        options: UIScene.ConnectionOptions
    ) -> UISceneConfiguration {
        let role = connectingSceneSession.role
        if role == .externalDisplayNonInteractive || role == .externalDisplay {
            let configuration = UISceneConfiguration(name: "External Configuration", sessionRole: role)
            configuration.delegateClass = ExternalDisplaySceneDelegate.self
            return configuration
        }
        let configuration = UISceneConfiguration(name: "Phone Configuration", sessionRole: role)
        configuration.delegateClass = PhoneSceneDelegate.self
        return configuration
    }
}
