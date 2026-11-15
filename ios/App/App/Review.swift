import Foundation
import UIKit
import Capacitor
import StoreKit

/// ПРОСЬБА ОЦЕНИТЬ ПРИЛОЖЕНИЕ — только системным окном Apple.
///
/// Намеренно НЕ делаем так, как делает половина приложений: ни своей плашки «Оцените нас»,
/// ни «Напомнить позже», ни кнопки «Нет, я ненавижу эту программу». Никакого экрана поверх
/// тренировки. Системное окно появляется один раз, его можно смахнуть, и на занятие оно
/// никак не влияет.
///
/// Систему просим ОДИН раз — после десятой пройденной тренировки (см. PlayerClient).
/// Apple сверху ещё и сама ограничивает: не чаще трёх раз в год на человека, и может
/// не показать окно вовсе. Поэтому `shown: true` значит «мы попросили», а не «человек увидел».
@objc(ReviewPlugin)
public class ReviewPlugin: CAPPlugin, CAPBridgedPlugin {
    public let identifier = "ReviewPlugin"
    public let jsName = "Review"
    public let pluginMethods: [CAPPluginMethod] = [
        CAPPluginMethod(name: "request", returnType: CAPPluginReturnPromise),
    ]

    @objc func request(_ call: CAPPluginCall) {
        DispatchQueue.main.async {
            let scenes = UIApplication.shared.connectedScenes.compactMap { $0 as? UIWindowScene }
            guard let scene = scenes.first(where: { $0.activationState == .foregroundActive }) ?? scenes.first else {
                call.resolve(["asked": false, "reason": "нет активного окна"])
                return
            }
            if #available(iOS 16.0, *) {
                AppStore.requestReview(in: scene)
            } else {
                SKStoreReviewController.requestReview(in: scene)
            }
            call.resolve(["asked": true])
        }
    }
}
