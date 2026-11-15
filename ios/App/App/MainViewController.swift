import UIKit
import Capacitor

/// ФИКСАТОР ПОВОРОТА ЭКРАНА.
/// Телефон лежит на земле у турника — от любого наклона экран переворачивается набок.
/// Кнопка в приложении запирает экран в том положении, в котором он сейчас,
/// и запоминает это между запусками.
final class OrientationLock {
    private static let key = "turnik.orientationLock"

    /// nil — поворачивается свободно; иначе — запертое положение
    static var locked: UIInterfaceOrientationMask? = {
        guard let raw = UserDefaults.standard.object(forKey: key) as? UInt else { return nil }
        return UIInterfaceOrientationMask(rawValue: raw)
    }() {
        didSet {
            if let m = locked { UserDefaults.standard.set(m.rawValue, forKey: key) }
            else { UserDefaults.standard.removeObject(forKey: key) }
        }
    }
}

/// Свой контроллер: регистрирует плагины, которые живут прямо в приложении,
/// и решает, можно ли сейчас поворачивать экран.
class MainViewController: CAPBridgeViewController {
    override var supportedInterfaceOrientations: UIInterfaceOrientationMask {
        OrientationLock.locked ?? .allButUpsideDown
    }

    override var shouldAutorotate: Bool { OrientationLock.locked == nil }

    override func capacitorDidLoad() {
        bridge?.registerPluginInstance(AudioSessionPlugin())
        bridge?.registerPluginInstance(WatchBridgePlugin())
        bridge?.registerPluginInstance(HealthWritePlugin())
        bridge?.registerPluginInstance(RemindersPlugin())
        bridge?.registerPluginInstance(ScreenLockPlugin())
        WatchLink.shared.start()
    }
}

@objc(ScreenLockPlugin)
public class ScreenLockPlugin: CAPPlugin, CAPBridgedPlugin {
    public let identifier = "ScreenLockPlugin"
    public let jsName = "ScreenLock"
    public let pluginMethods: [CAPPluginMethod] = [
        CAPPluginMethod(name: "lock", returnType: CAPPluginReturnPromise),
        CAPPluginMethod(name: "unlock", returnType: CAPPluginReturnPromise),
        CAPPluginMethod(name: "state", returnType: CAPPluginReturnPromise),
    ]

    private func apply() {
        guard let vc = bridge?.viewController else { return }
        if #available(iOS 16.0, *) {
            vc.setNeedsUpdateOfSupportedInterfaceOrientations()
        } else {
            UIViewController.attemptRotationToDeviceOrientation()
        }
    }

    /// Запереть экран в текущем положении
    @objc func lock(_ call: CAPPluginCall) {
        DispatchQueue.main.async {
            let current = self.bridge?.viewController?.view.window?.windowScene?.interfaceOrientation ?? .portrait
            let mask: UIInterfaceOrientationMask
            switch current {
            case .landscapeLeft: mask = .landscapeLeft
            case .landscapeRight: mask = .landscapeRight
            default: mask = .portrait
            }
            OrientationLock.locked = mask
            self.apply()
            call.resolve(["locked": true, "orientation": mask == .portrait ? "portrait" : "landscape"])
        }
    }

    @objc func unlock(_ call: CAPPluginCall) {
        DispatchQueue.main.async {
            OrientationLock.locked = nil
            self.apply()
            call.resolve(["locked": false])
        }
    }

    @objc func state(_ call: CAPPluginCall) {
        call.resolve(["locked": OrientationLock.locked != nil])
    }
}

/// ОКНО ПРИЛОЖЕНИЯ ПО-НОВОМУ (UIScene).
/// iOS 27 требует, чтобы приложение, собранное новым пакетом, поднимало окно через сцену.
/// Без этого система роняет приложение сразу при запуске (так упала сборка 25).
class SceneDelegate: UIResponder, UIWindowSceneDelegate {
    var window: UIWindow?

    func scene(_ scene: UIScene, willConnectTo session: UISceneSession, options: UIScene.ConnectionOptions) {
        guard let windowScene = scene as? UIWindowScene else { return }
        // Обычно окно создаёт сама раскадровка сцены. Если нет — поднимаем сами, чтобы не было чёрного экрана.
        // Экран создаём кодом, без раскадровки: на iOS 27 окно из раскадровки оставалось пустым
        let w = UIWindow(windowScene: windowScene)
        w.rootViewController = MainViewController()
        window = w
        w.makeKeyAndVisible()

        // Вход через Apple и ссылки, открытые при холодном старте
        if let url = options.urlContexts.first?.url {
            _ = (UIApplication.shared.delegate as? AppDelegate)?.application(UIApplication.shared, open: url, options: [:])
        }
        if let activity = options.userActivities.first {
            _ = (UIApplication.shared.delegate as? AppDelegate)?.application(UIApplication.shared, continue: activity, restorationHandler: { _ in })
        }
    }

    func scene(_ scene: UIScene, openURLContexts URLContexts: Set<UIOpenURLContext>) {
        guard let url = URLContexts.first?.url else { return }
        _ = (UIApplication.shared.delegate as? AppDelegate)?.application(UIApplication.shared, open: url, options: [:])
    }

    func scene(_ scene: UIScene, continue userActivity: NSUserActivity) {
        _ = (UIApplication.shared.delegate as? AppDelegate)?.application(UIApplication.shared, continue: userActivity, restorationHandler: { _ in })
    }

    // Аудио-сессия и напоминания жили на этих событиях у AppDelegate — сцена повторяет их
    func sceneDidBecomeActive(_ scene: UIScene) {
        ReminderScheduler.shared.refill()
    }
}
