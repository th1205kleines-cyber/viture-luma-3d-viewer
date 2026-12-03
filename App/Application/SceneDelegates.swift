import SwiftUI
import UIKit

final class PhoneSceneDelegate: UIResponder, UIWindowSceneDelegate {
    var window: UIWindow?

    func scene(
        _ scene: UIScene,
        willConnectTo session: UISceneSession,
        options connectionOptions: UIScene.ConnectionOptions
    ) {
        guard let windowScene = scene as? UIWindowScene else { return }
        let window = UIWindow(windowScene: windowScene)
        window.backgroundColor = .black
        window.rootViewController = PhoneHost(
            rootView: PhoneRootView().environmentObject(AppModel.shared)
        )
        self.window = window
        window.makeKeyAndVisible()
    }
}

final class ExternalDisplaySceneDelegate: UIResponder, UIWindowSceneDelegate {
    var window: UIWindow?
    private var observers: [NSObjectProtocol] = []

    func scene(
        _ scene: UIScene,
        willConnectTo session: UISceneSession,
        options connectionOptions: UIScene.ConnectionOptions
    ) {
        guard let windowScene = scene as? UIWindowScene else { return }
        let window = UIWindow(windowScene: windowScene)
        window.backgroundColor = .black
        window.rootViewController = ExternalHost(
            rootView: GlassesRootView().environmentObject(AppModel.shared)
        )
        window.frame = windowScene.screen.bounds
        self.window = window
        window.makeKeyAndVisible()
        observe()
        publish(connected: true)
    }

    func sceneDidDisconnect(_ scene: UIScene) {
        observers.forEach { NotificationCenter.default.removeObserver($0) }
        observers.removeAll()
        window = nil
        AppModel.shared.setGlassesConnected(false, screen: nil)
    }

    func sceneDidBecomeActive(_ scene: UIScene) {
        publish(connected: true)
    }

    private func observe() {
        let names: [Notification.Name] = [
            UIScreen.modeDidChangeNotification,
            UIScreen.didConnectNotification,
            UIScreen.didDisconnectNotification,
        ]
        for name in names {
            let token = NotificationCenter.default.addObserver(forName: name, object: nil, queue: .main) { [weak self] _ in
                self?.publish(connected: true)
            }
            observers.append(token)
        }
    }

    private func publish(connected: Bool) {
        guard let window, let screen = window.windowScene?.screen else { return }
        window.frame = screen.bounds
        AppModel.shared.setGlassesConnected(connected, screen: screen)
    }
}

final class PhoneHost<Content: View>: UIHostingController<Content> {
    override var prefersStatusBarHidden: Bool { true }
    override var prefersHomeIndicatorAutoHidden: Bool { true }
    override var preferredScreenEdgesDeferringSystemGestures: UIRectEdge { .all }
    override var supportedInterfaceOrientations: UIInterfaceOrientationMask { .allButUpsideDown }

    override func viewDidLoad() {
        super.viewDidLoad()
        view.backgroundColor = .black
    }
}

final class ExternalHost<Content: View>: UIHostingController<Content> {
    override var prefersStatusBarHidden: Bool { true }
    override var prefersHomeIndicatorAutoHidden: Bool { true }
    override var supportedInterfaceOrientations: UIInterfaceOrientationMask { .all }

    override func viewDidLoad() {
        super.viewDidLoad()
        view.backgroundColor = .black
        view.insetsLayoutMarginsFromSafeArea = false
    }
}
