import DcCore
import Intents
import UIKit

class SceneDelegate: UIResponder, UISceneDelegate, UNUserNotificationCenterDelegate {
    weak var appDelegate: AppDelegate?
    var appCoordinator: AppCoordinator?

    func scene(_ scene: UIScene, willConnectTo session: UISceneSession, options connectionOptions: UIScene.ConnectionOptions) {
        appDelegate = UIApplication.shared.delegate as? AppDelegate
        if let windowScene = scene as? UIWindowScene, let appDelegate = appDelegate {
            let window = UIWindow(windowScene: windowScene)
            window.backgroundColor = UIColor.systemBackground
            appDelegate.window = window
            appCoordinator = window.appCoordinator
            appCoordinator?.moveToWindow(window)
        }
        if let url = connectionOptions.urlContexts.first?.url {
            handle(url: url)
        }
    }


    func sceneWillEnterForeground(_ scene: UIScene) {
        logger.info("➡️ sceneWillEnterForeground")
        UserDefaults.setMainIoRunning()
        DcAccounts.shared.startIo()

        DispatchQueue.global().async { [weak self] in
            guard let self else { return }
            if let reachability = appDelegate?.reachability {
                if reachability.connection != .unavailable {
                    DcAccounts.shared.maybeNetwork()
                }
            }

            AppDelegate.emitMsgsChangedIfShareExtensionWasUsed()
        }
    }

    func sceneDidBecomeActive(_ scene: UIScene) {
        logger.info("➡️ sceneDidBecomeActive")
        UserDefaults.setMainIoRunning()
        NotificationManager.updateBadgeCounters()
        if DcAccounts.shared.getSelected().isConfigured() {
            // This supports the case that app clips stay installed and
            // keep handling i.delta.chat links instead of the main app which
            // shouldn't happen but would be pretty bad so better safe than sorry
            appDelegate?.handleAppClipInviteLink()
        }
    }

    func sceneWillResignActive(_ scene: UIScene) {
        logger.info("⬅️ sceneWillResignActive")
        appDelegate?.registerBackgroundTask()
    }

    func sceneDidEnterBackground(_ scene: UIScene) {
        logger.info("⬅️ sceneDidEnterBackground")
    }

    func scene(_ scene: UIScene, continue userActivity: NSUserActivity) {
        if userActivity.activityType == NSUserActivityTypeBrowsingWeb,
           let incomingURL = userActivity.webpageURL {
            logger.info("➡️ continue NSUserActivityTypeBrowsingWeb")
            handle(url: incomingURL)
        } else if let sendMessageIntent = userActivity.interaction?.intent as? INSendMessageIntent {
            if let conversation = sendMessageIntent.conversation, let url = URL("chat.delta.deeplink://chat") {
                var components = URLComponents(url: url, resolvingAgainstBaseURL: false)
                components?.queryItems?.append(contentsOf: [
                    .init(name: "accountId", value: String(conversation.dcContextId)),
                    .init(name: "chatId", value: String(conversation.dcChatId)),
                ])
                handle(url: components?.url ?? url)
            }
        } else if userActivity.interaction?.intent is INStartAudioCallIntent {
            logger.info("➡️ continue INStartAudioCallIntent")
        } else {
            logger.info("➡️ continue unhandled intent")
        }
    }

    func scene(_ scene: UIScene, openURLContexts URLContexts: Set<UIOpenURLContext>) {
        logger.info("➡️ open url contexts")
        guard let url = URLContexts.first?.url else { return }
        handle(url: url)
    }

    private func handle(url: URL) {
        switch url.scheme?.lowercased() {
        case "dcaccount", "dclogin",
             "https" where url.host == Utils.inviteDomain:
            appCoordinator?.handleQRCode(url.absoluteString)
        case "openpgp4fpr":
            // Hack to format url properly
            let urlString = url.absoluteString
                .replacingOccurrences(of: "openpgp4fpr", with: "OPENPGP4FPR", options: .literal, range: nil)
                .replacingOccurrences(of: "%23", with: "#", options: .literal, range: nil)
            appCoordinator?.handleQRCode(urlString)
        case "chat.delta.deeplink":
            appCoordinator?.handleDeepLinkURL(url)
        default:
            break
        }
    }
}
