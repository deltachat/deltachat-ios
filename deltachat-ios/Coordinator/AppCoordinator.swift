import UIKit
import Photos
import MobileCoreServices
import DcCore

// MARK: - AppCoordinator
class AppCoordinator: NSObject {

    private var window: UIWindow
    private let dcAccounts: DcAccounts

    // MARK: - login view handling
    private lazy var loginNavController: UINavigationController = {
        let nav = UINavigationController() // we change the root, therefore do not set on implicit creation
        return nav
    }()

    // MARK: - main view handling
    lazy var navigationController = UINavigationController(rootViewController: createChatListViewController())

    // chats, settings and other detail screens open here when two columns fit.
    // the placeholder stays at the bottom, so popping the last detail screen shows it again.
    private lazy var detailNavigationController: UINavigationController = {
        let detailNavigationController = UINavigationController(rootViewController: ChatPlaceholderViewController())
        detailNavigationController.delegate = self
        return detailNavigationController
    }()

    private lazy var splitViewController: UISplitViewController = {
        let splitViewController = UISplitViewController(style: .doubleColumn)
        splitViewController.preferredDisplayMode = .oneBesideSecondary
        splitViewController.preferredSplitBehavior = .tile
        splitViewController.displayModeButtonVisibility = .never
        splitViewController.presentsWithGesture = false
        splitViewController.setViewController(navigationController, for: .primary)
        splitViewController.setViewController(detailNavigationController, for: .secondary)
        splitViewController.delegate = self
        return splitViewController
    }()

    /// The chat shown beside the chat list, while two columns show.
    var chatIdBesideList: Int? {
        guard !splitViewController.isCollapsed else { return nil }
        return detailNavigationController.viewControllers.lazy.compactMap { ($0 as? ChatViewController)?.chatId }.first
    }

    /// The screen shown on top of the chat list, or beside it in two columns.
    private var topDetailViewController: UIViewController? {
        splitViewController.isCollapsed ? navigationController.topViewController : detailNavigationController.topViewController
    }

    private func createChatListViewController() -> ChatListViewController {
        return ChatListViewController(dcContext: dcAccounts.getSelected(), dcAccounts: dcAccounts, isArchive: false)
    }

    /// Shows `viewControllers` beside the chat list, or on top of the current screen in one column.
    func showDetail(_ viewControllers: [UIViewController], animated: Bool = true) {
        if splitViewController.isCollapsed {
            navigationController.setViewControllers(navigationController.viewControllers + viewControllers, animated: animated)
        } else {
            viewControllers.first?.navigationItem.hidesBackButton = true
            detailNavigationController.setViewControllers(Array(detailNavigationController.viewControllers.prefix(1)) + viewControllers, animated: false)
        }
    }

    /// Shows the chat list alone, closing the archive and all detail screens.
    func popToChatList(animated: Bool) {
        navigationController.popToRootViewController(animated: animated)
        detailNavigationController.popToRootViewController(animated: false)
    }

    // MARK: - misc
    init(window: UIWindow, dcAccounts: DcAccounts) {
        self.window = window
        self.dcAccounts = dcAccounts
        super.init()
        initializeRootController()
    }

    func isShowingChat(chatId: Int) -> Bool {
        if let chatViewController = topDetailViewController as? ChatViewController,
           chatViewController.chatId == chatId {
            return true
        }
        return false
    }

    func showChat(chatId: Int, msgId: Int? = nil, openHighlightedMsg: Bool = false, animated: Bool = true, clearViewControllerStack: Bool = false) {
        let rootController = navigationController
        if let chatListViewController = rootController.viewControllers.first as? ChatListViewController {
            chatListViewController.setLongTapEditing(false)
            if let msgId, openHighlightedMsg {
                let dcContext = dcAccounts.getSelected()
                let chatViewController = ChatViewController(dcContext: dcContext, chatId: chatId, highlightedMsg: msgId)
                let (webxdcVC, pushAnimation) = WebxdcViewController.for(dcContext: dcContext, messageId: msgId)
                if splitViewController.isCollapsed {
                    let controllers: [UIViewController] = [chatListViewController, chatViewController, webxdcVC]
                    rootController.setViewControllers(controllers, withAnimation: pushAnimation)
                } else {
                    rootController.popToRootViewController(animated: false)
                    chatViewController.navigationItem.hidesBackButton = true
                    let controllers = Array(detailNavigationController.viewControllers.prefix(1)) + [chatViewController, webxdcVC]
                    detailNavigationController.setViewControllers(controllers, withAnimation: pushAnimation)
                }
            } else {
                if clearViewControllerStack {
                    popToChatList(animated: false)
                }
                chatListViewController.showChat(chatId: chatId, highlightedMsg: msgId, animated: animated)
            }
        }
    }

    @discardableResult
    func handleDeepLinkURL(_ url: URL) -> Bool {
        if url.absoluteString.starts(with: "chat.delta.deeplink://webxdc?") {
            return handleWebxdcDeeplink(url: url)
        } else if url.absoluteString.starts(with: "chat.delta.deeplink://chat?") {
            return handleOpenChatDeeplink(url: url)
        } else if url.absoluteString.starts(with: "chat.delta.deeplink://share?") {
            return handleShareDeeplink(url: url)
        } else {
            return false
        }
    }

    private func handleWebxdcDeeplink(url: URL) -> Bool {

        guard let parameters = url.queryParameters else {
            logger.error("Missing parameters in URL \(url)")
            return false
        }

        let accountId = parameters["accountId"].map(Int32.init)?.map(Int.init) ?? -1
        let chatId = parameters["chatId"].map(Int32.init)?.map(Int.init) ?? -1
        let messageId = parameters["msgId"].map(Int32.init)?.map(Int.init) ?? -1

        if !"\(url)".starts(with: "chat.delta.deeplink://webxdc?") ||
           messageId == -1 ||
           chatId == -1 ||
           accountId == -1 {
            return false
        }

        if dcAccounts.getSelected().id != accountId {
            if !dcAccounts.select(id: accountId) {
                return false
            }
            guard let appDelegate = UIApplication.shared.delegate as? AppDelegate else { return false }
            appDelegate.reloadDcContext()
        } else {
            // check if webxdc is already opened
            if let webxdcController = topDetailViewController as? WebxdcViewController,
               webxdcController.messageId == messageId {
                // do nothing, the app shows the correct view
                return true
            }
        }

        let dcContext = dcAccounts.getSelected()
        let dcMsg = dcContext.getMessage(id: messageId)
        if dcMsg.isValid, dcMsg.type == DC_MSG_WEBXDC {
            showChat(chatId: chatId, msgId: messageId, openHighlightedMsg: true, animated: false, clearViewControllerStack: true)
            return true
        } else {
            return false
        }
    }

    private func handleOpenChatDeeplink(url: URL) -> Bool {
        guard let appDelegate = UIApplication.shared.delegate as? AppDelegate,
              let parameters = url.queryParameters,
              let accountId = parameters["accountId"].map(Int32.init)?.map(Int.init),
              let chatId = parameters["chatId"].map(Int32.init)?.map(Int.init) else {
            logger.error("Missing parameters in URL \(url)")
            return false
        }

        if dcAccounts.getSelected().id != accountId {
            if !dcAccounts.select(id: accountId) {
                return false
            }
            appDelegate.reloadDcContext()
        } else {
            // check if chat is already opened
            if let chatViewController = topDetailViewController as? ChatViewController,
               chatViewController.chatId == chatId {
                // do nothing, the app shows the correct view
                return true
            }
        }

        let chat = dcAccounts.getSelected().getChat(chatId: chatId)
        if chat.isValid {
            showChat(chatId: chatId, animated: false, clearViewControllerStack: true)
        }
        return true
    }
    
    private func handleShareDeeplink(url: URL) -> Bool {
        guard let parameters = url.queryParameters,
              let data = parameters["data"]?.data(using: .utf8),
              let providers = try? JSONDecoder().decode([CodableNSItemProvider].self, from: data)
        else {
            logger.error("Missing data parameter or incorrect format in URL \(url)")
            return false
        }

        RelayHelper.shared.setShareItems(items: providers)

        // Switch account if needed
        if let appDelegate = UIApplication.shared.delegate as? AppDelegate,
           let accountId = parameters["accountId"].map(Int32.init)?.map(Int.init) {
            if dcAccounts.getSelected().id != accountId {
                if !dcAccounts.select(id: accountId) { return false }
                appDelegate.reloadDcContext()
            }
        }

        // Ask for sending messages
        if let chatId = parameters["chatId"].map(Int32.init)?.map(Int.init) {
            showChat(chatId: chatId)
        } else {
            popToChatList(animated: false)
        }

        return true
    }

    func handleMailtoURL(_ url: URL, askToChat: Bool = true) {
        if RelayHelper.shared.parseMailtoUrl(url) {
            popToChatList(animated: false)
            if let controller = navigationController.viewControllers.first as? ChatListViewController {
                controller.handleMailto(askToChat: askToChat)
            }
        } else {
            logger.warning("Could not parse mailto: URL")
        }
        RelayHelper.shared.finishRelaying()
    }

    func handleDeltaChatInvitation(url: URL, from viewController: UIViewController) {
        coordinate(qrCode: url.absoluteString, from: viewController)
    }

    func handleProxySelection(on viewController: UIViewController, dcContext: DcContext, proxyURL: String) {
        let host = dcContext.checkQR(qrCode: proxyURL).text1 ?? ""

        let selectAlert = UIAlertController(
            title: String.localized("proxy_use_proxy"),
            message: String.localized("proxy_use_proxy_confirm", host),
            preferredStyle: .alert
        )

        let cancelAction = UIAlertAction(title: String.localized("cancel"), style: .cancel)
        let selectAction = UIAlertAction(title: String.localized("proxy_use_proxy"), style: .default) { [weak self] _ in

            guard let self else { return }
            if dcContext.setConfigFromQR(qrCode: proxyURL) {
                dcAccounts.restartIO()
            }
        }

        selectAlert.addAction(cancelAction)
        selectAlert.addAction(selectAction)
        if proxyURL.starts(with: "http") {
            selectAlert.addAction(UIAlertAction(title: String.localized("open"), style: .default) { _ in
                if let url = URL(string: proxyURL) {
                    UIApplication.shared.open(url)
                }
            })
        }

        viewController.present(selectAlert, animated: true)
    }

    func handleQRCode(_ code: String) {
        if !dcAccounts.getSelected().isConfigured() {
            presentWelcomeController(accountCode: code)
        } else {
            coordinate(qrCode: code, from: splitViewController)
        }
    }

    /// Works for both i.delta.chat and QR-codes
    func coordinate(qrCode code: String, from viewController: UIViewController) {
        let dcContext = dcAccounts.getSelected()
        let qrParsed: DcLot = dcContext.checkQR(qrCode: code)
        let state = Int32(qrParsed.state)
        switch state {
        case DC_QR_ASK_VERIFYCONTACT:
            let name = dcContext.getContact(id: qrParsed.id).displayName
            joinSecureJoin(
                alertMessage: .localizedStringWithFormat(.localized("ask_start_chat_with"), name),
                positiveButton: .localized("ok"),
                code: code,
                viewController: viewController,
                dcContext: dcContext
            )

        case DC_QR_ASK_VERIFYGROUP:
            let groupName = qrParsed.text1 ?? "ErrGroupName"
            joinSecureJoin(
                alertMessage: .localizedStringWithFormat(.localized("qrscan_ask_join_group"), groupName),
                positiveButton: .localized("join_group"),
                code: code,
                viewController: viewController,
                dcContext: dcContext
            )

        case DC_QR_ASK_VERIFYBROADCAST:
            let broadcastName = qrParsed.text1 ?? "ErrBroadcastName"
            joinSecureJoin(
                alertMessage: .localizedStringWithFormat(.localized("qrscan_ask_join_channel"), broadcastName),
                positiveButton: .localized("join_channel"),
                code: code,
                viewController: viewController,
                dcContext: dcContext
            )

        case DC_QR_ADDR, DC_QR_FPR_OK:
            let name = dcContext.getContact(id: qrParsed.id).displayName
            let msg = String.localizedStringWithFormat(String.localized(state==DC_QR_ADDR ? "ask_start_chat_with" : "qrshow_x_verified"), name)
            let alert = UIAlertController(title: msg, message: nil, preferredStyle: .alert)
            alert.addAction(UIAlertAction(title: String.localized("cancel"), style: .cancel))
            alert.addAction(UIAlertAction(title: String.localized("start_chat"), style: .default, handler: { [weak self] _ in
                let chatId = dcContext.createChatByContactId(contactId: qrParsed.id)
                self?.showChat(chatId: chatId)
            }))
            viewController.present(alert, animated: true, completion: nil)

        case DC_QR_TEXT:
            let msg = String.localizedStringWithFormat(String.localized("qrscan_contains_text"), qrParsed.text1 ?? "")
            let alert = UIAlertController(title: msg, message: nil, preferredStyle: .alert)
            alert.addAction(UIAlertAction(title: String.localized("cancel"), style: .cancel, handler: nil))
            alert.addAction(UIAlertAction(title: String.localized("global_menu_edit_copy_desktop"), style: .default, handler: { _ in
                UIPasteboard.general.string = qrParsed.text1
            }))
            viewController.present(alert, animated: true, completion: nil)

        case DC_QR_URL:
            let url = qrParsed.text1 ?? ""
            let msg = String.localizedStringWithFormat(String.localized("qrscan_contains_url"), url)
            let alert = UIAlertController(title: msg, message: nil, preferredStyle: .alert)
            alert.addAction(UIAlertAction(title: String.localized("cancel"), style: .cancel, handler: nil))
            alert.addAction(UIAlertAction(title: String.localized("open"), style: .default, handler: { _ in
                if let url = URL(string: url) {
                    UIApplication.shared.open(url)
                }
            }))
            viewController.present(alert, animated: true, completion: nil)

        case DC_QR_ACCOUNT, DC_QR_LOGIN:
            let alert = UIAlertController(title: String.localized("confirm_add_transport"), message: qrParsed.text1, preferredStyle: .alert)
            alert.addAction(UIAlertAction(title: String.localized("cancel"), style: .cancel, handler: nil))
            alert.addAction(UIAlertAction(title: String.localized("ok"), style: .default, handler: { [weak self] _ in
                Utils.authenticateDeviceOwner(reason: String.localized("edit_transport")) { [weak self] in
                    guard let self = self else { return }
                    let settingsViewController = SettingsViewController(dcAccounts: dcAccounts)
                    let advancedViewController = AdvancedViewController(dcAccounts: dcAccounts)
                    let transportViewController = TransportListViewController(dcContext: dcContext, dcAccounts: dcAccounts, continueQrScan: code)
                    popToChatList(animated: false)
                    showDetail([settingsViewController, advancedViewController, transportViewController])
                }
            }))
            viewController.present(alert, animated: true, completion: nil)

        case DC_QR_BACKUP2:
            // alert is shown in WelcomeViewController
            guard let appDelegate = UIApplication.shared.delegate as? AppDelegate else { return }
            _ = dcAccounts.add()
            appDelegate.reloadDcContext(accountCode: code)

        case DC_QR_BACKUP_TOO_NEW:
            let alert = UIAlertController(title: String.localized("multidevice_receiver_needs_update"), message: nil, preferredStyle: .alert)
            alert.addAction(UIAlertAction(title: String.localized("ok"), style: .default, handler: nil))
            viewController.present(alert, animated: true)

        case DC_QR_WITHDRAW_VERIFYCONTACT:
            let alert = UIAlertController(title: String.localized("withdraw_verifycontact_explain"),
                                          message: nil, preferredStyle: .alert)
            alert.addAction(UIAlertAction(title: String.localized("cancel"), style: .cancel))
            alert.addAction(UIAlertAction(title: String.localized("withdraw_qr_code"), style: .destructive, handler: { _ in
                _ = dcContext.setConfigFromQR(qrCode: code)
            }))
            viewController.present(alert, animated: true)

        case DC_QR_REVIVE_VERIFYCONTACT, DC_QR_REVIVE_VERIFYGROUP, DC_QR_REVIVE_JOINBROADCAST:
            let alert = UIAlertController(title: String.localized("revive_verifycontact_explain"),
                                          message: nil, preferredStyle: .alert)
            alert.addAction(UIAlertAction(title: String.localized("cancel"), style: .cancel))
            alert.addAction(UIAlertAction(title: String.localized("revive_qr_code"), style: .default, handler: { _ in
                _ = dcContext.setConfigFromQR(qrCode: code)
            }))
            viewController.present(alert, animated: true)

        case DC_QR_WITHDRAW_VERIFYGROUP, DC_QR_WITHDRAW_JOINBROADCAST:
            guard let name = qrParsed.text1 else { return }
            let msg = String.localizedStringWithFormat(String.localized(state == DC_QR_WITHDRAW_JOINBROADCAST ? "withdraw_joinbroadcast_explain" : "withdraw_verifygroup_explain"), name)
            let alert = UIAlertController(title: msg, message: nil, preferredStyle: .alert)
            alert.addAction(UIAlertAction(title: String.localized("cancel"), style: .cancel))
            alert.addAction(UIAlertAction(title: String.localized("withdraw_qr_code"), style: .destructive, handler: { _ in
                _ = dcContext.setConfigFromQR(qrCode: code)
            }))
            viewController.present(alert, animated: true)

        case DC_QR_PROXY:
            handleProxySelection(on: viewController, dcContext: dcContext, proxyURL: code)

        default:
            var msg = String.localizedStringWithFormat(String.localized("qrscan_contains_text"), code)
            if state == DC_QR_ERROR {
                if let errorMsg = qrParsed.text1 {
                    msg = errorMsg + "\n\n" + msg
                }
            }
            let alert = UIAlertController(title: msg, message: nil, preferredStyle: .alert)
            alert.addAction(UIAlertAction(title: String.localized("cancel"), style: .cancel, handler: nil))
            alert.addAction(UIAlertAction(title: String.localized("global_menu_edit_copy_desktop"), style: .default, handler: { _ in
                UIPasteboard.general.string = msg
            }))
            viewController.present(alert, animated: true, completion: nil)
        }
    }

    private func joinSecureJoin(alertMessage: String, positiveButton: String, code: String, viewController: UIViewController, dcContext: DcContext) {
        let alert = UIAlertController(title: alertMessage,
                                      message: nil,
                                      preferredStyle: .alert)
        alert.addAction(UIAlertAction(title: String.localized("cancel"), style: .cancel, handler: nil))
        alert.addAction(UIAlertAction(title: positiveButton, style: .default, handler: { [weak self] _ in
            let chatId = dcContext.joinSecurejoin(qrCode: code)
            if chatId != 0 {
                self?.showChat(chatId: chatId)
            } else {
                viewController.logAndAlert(error: dcContext.lastErrorString)
            }
        }))
        viewController.present(alert, animated: true, completion: nil)
    }

    // MARK: - coordinator
    private func showChat(chatId: Int) {
        showChat(chatId: chatId, animated: false, clearViewControllerStack: true)
    }

    /// windows need to be created from their scene, otherwise eg. the system does not move bars above the keyboard
    func moveToWindow(_ window: UIWindow) {
        self.window.rootViewController = nil
        self.window = window
        initializeRootController()
    }

    func initializeRootController() {
        if dcAccounts.getSelected().isConfigured() {
            presentChatsController()
        } else {
            presentWelcomeController()
        }
    }

    func presentWelcomeController(accountCode: String? = nil) {

        let viewControllers: [UIViewController]

        if let accountCode {
            let qr = dcAccounts.getSelected().checkQR(qrCode: accountCode)
            if qr.state == DC_QR_BACKUP2 || qr.state == DC_QR_BACKUP_TOO_NEW {
                viewControllers = [WelcomeViewController(dcAccounts: dcAccounts, accountCode: accountCode)]
            } else {
                viewControllers = [
                    WelcomeViewController(dcAccounts: dcAccounts),
                    InstantOnboardingViewController(dcAccounts: dcAccounts, qrCodeData: accountCode)
                ]
            }
        } else {
            viewControllers = [WelcomeViewController(dcAccounts: dcAccounts)]
        }

        loginNavController.setViewControllers(viewControllers, animated: false)
        window.rootViewController = loginNavController
        window.makeKeyAndVisible()

        // the applicationIconBadgeNumber is remembered by the system even on reinstalls (just tested on ios 13.3.1),
        // to avoid appearing an old number of a previous installation, we reset the counter manually.
        // but even when this changes in ios, we need the reset as we allow account-deletion also in-app.
        NotificationManager.updateBadgeCounters(forceZero: true)
    }

    func presentChatsController() {
        window.rootViewController = splitViewController
        window.makeKeyAndVisible()
    }

    func presentQrCodeController() {
        presentChatsController()
        let qr = QrViewController(dcContext: dcAccounts.getSelected())
        navigationController.present(UINavigationController(rootViewController: qr), animated: true)
    }

    func resetChatsController() {
        navigationController.setViewControllers([createChatListViewController()], animated: false)
        detailNavigationController.popToRootViewController(animated: false)
        presentChatsController()
        NotificationManager.updateBadgeCounters()
    }
}

extension UIWindow {
    var appCoordinator: AppCoordinator? {
        // TODO: In the future we should get the scene delegate and get the app coordinator from there
        // Note that the following deprecation warning does not need to be fixed here
        (UIApplication.shared.delegate as? AppDelegate)?.appCoordinator
    }
}

// MARK: - UISplitViewControllerDelegate
extension AppCoordinator: UISplitViewControllerDelegate {
    // one column: the detail screens move on top of the chat list, so back navigation works as before
    func splitViewController(_ svc: UISplitViewController,
                             topColumnForCollapsingToProposedTopColumn proposedTopColumn: UISplitViewController.Column) -> UISplitViewController.Column {
        let details = Array(detailNavigationController.viewControllers.dropFirst())
        details.first?.navigationItem.hidesBackButton = false
        detailNavigationController.popToRootViewController(animated: false)
        navigationController.setViewControllers(navigationController.viewControllers + details, animated: false)
        return .primary
    }

    // two columns: chat lists stay on the left, everything opened from them moves to the right
    func splitViewController(_ svc: UISplitViewController,
                             displayModeForExpandingToProposedDisplayMode proposedDisplayMode: UISplitViewController.DisplayMode) -> UISplitViewController.DisplayMode {
        let lists = Array(navigationController.viewControllers.prefix { $0 is ChatListViewController })
        let details = Array(navigationController.viewControllers.dropFirst(lists.count))
        navigationController.setViewControllers(lists, animated: false)
        details.first?.navigationItem.hidesBackButton = true
        detailNavigationController.setViewControllers(Array(detailNavigationController.viewControllers.prefix(1)) + details, animated: false)
        return proposedDisplayMode
    }
}

// MARK: - UINavigationControllerDelegate
extension AppCoordinator: UINavigationControllerDelegate {
    // the chat lists mark the chat that now shows beside them
    func navigationController(_ detailNavigationController: UINavigationController, didShow viewController: UIViewController, animated: Bool) {
        for case let chatList as ChatListViewController in navigationController.viewControllers {
            chatList.updateOpenChat()
        }
    }
}

/// An empty chat background beside the chat list, until a chat or another screen opens.
private final class ChatPlaceholderViewController: UIViewController {
    private let backgroundView = UIImageView()

    override func loadView() {
        backgroundView.contentMode = .scaleAspectFill
        backgroundView.clipsToBounds = true
        view = backgroundView
        updateBackground()
    }

    override func traitCollectionDidChange(_ previousTraitCollection: UITraitCollection?) {
        super.traitCollectionDidChange(previousTraitCollection)
        updateBackground()
    }

    private func updateBackground() {
        backgroundView.image = UIImage(named: traitCollection.userInterfaceStyle == .light ? "background_light" : "background_dark")
    }
}
