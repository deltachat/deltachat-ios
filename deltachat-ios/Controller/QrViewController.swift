import Foundation
import SwiftUI
import DcCore
import SDWebImageSVGCoder
import SDWebImageSwiftUI

struct QrView: UIViewControllerRepresentable {
    let dcContext: DcContext
    var chatId: Int = 0
    var qrCodeHint: String = ""

    func makeUIViewController(context: Context) -> QrViewController {
        QrViewController(dcContext: dcContext, chatId: chatId, qrCodeHint: qrCodeHint)
    }

    func updateUIViewController(_ uiViewController: QrViewController, context: Context) {}
}

class QrViewController: UIViewController {
    private let dcContext: DcContext
    private let chatId: Int
    private let model: QRViewModel

    // Only relevant for group profiles. For QR-Code-Tab, this gets handled by QrPageController
    private lazy var moreButton = UIBarButtonItem(
        image: UIImage(systemName: .ellipsisNavigation()),
        menu: UIMenu { [weak self] in
            if self?.model.showReader == true {
                UIAction(title: String.localized("paste_from_clipboard"), image: UIImage(systemName: "doc.on.clipboard")) { [weak self] _ in
                    self?.handleQrCode(UIPasteboard.general.string ?? "")
                }
                if self?.dcContext.forceEncryption == false {
                    UIAction(title: String.localized("menu_new_classic_contact"), image: UIImage(systemName: "highlighter")) { [weak self] _ in
                        guard let self else { return }
                        self.navigationController?.pushViewController(NewContactController(dcContext: self.dcContext), animated: true)
                    }
                }
            } else {
                UIAction(title: String.localized("menu_share"), image: UIImage(systemName: "square.and.arrow.up")) { [weak self] _ in
                    self?.share()
                }
                UIAction(title: String.localized("menu_copy_to_clipboard"), image: UIImage(systemName: "document.on.document")) { [weak self] _ in
                    self?.copyToClipboard()
                }

            }
            UIAction(title: String.localized("withdraw_qr_code"), image: UIImage(systemName: "trash"), attributes: [.destructive]) { [weak self] _ in
                self?.withdrawQrCode()
            }
        }
    )

    init(dcContext: DcContext, chatId: Int = 0, qrCodeHint: String = "") {
        self.dcContext = dcContext
        self.chatId = chatId
        self.model = QRViewModel(qrCodeHint: qrCodeHint, imageData: nil, qr: nil, showReader: chatId == 0)
        super.init(nibName: nil, bundle: nil)
        updateModel()

        let host = UIHostingController(rootView: AAQRView(vc: self, model: model))
        addChild(host)
        view.addSubview(host.view)
        host.didMove(toParent: self)
        host.view.fillSuperview()
        host.view.clipsToBounds = true

        title = String.localized("qrshow_title")
        navigationItem.rightBarButtonItem = moreButton
    }

    required init?(coder _: NSCoder) { fatalError("init(coder:) has not been implemented") }

    func updateModel() {
        model.imageData = dcContext.getSecurejoinQrSVG(chatId: chatId)?.data(using: .utf8)
        model.qr = dcContext.getSecurejoinQr(chatId: chatId).flatMap(URL.init(string:))
    }

    // MARK: - Actions

    func share() {
        if let inviteLink = Utils.getInviteLink(context: dcContext, chatId: chatId) {
            Utils.share(url: inviteLink, parentViewController: self, sourceItem: moreButton)
        }
    }

    func copyToClipboard() {
        UIPasteboard.general.string = Utils.getInviteLink(context: dcContext, chatId: chatId)
    }

    func withdrawQrCode() {
        let chat = dcContext.getChat(chatId: chatId)
        let title = if chatId == 0 {
            String.localized("withdraw_verifycontact_explain")
        } else if chat.isOutBroadcast {
            String.localized("withdraw_joinbroadcast_explain", chat.name)
        } else {
            String.localized("withdraw_verifygroup_explain", chat.name)
        }
        let alert = UIAlertController(title: title, message: nil, preferredStyle: .safeActionSheet)
        alert.addAction(UIAlertAction(title: String.localized("cancel"), style: .cancel))
        alert.addAction(UIAlertAction(title: String.localized("withdraw_qr_code"), style: .destructive, handler: { [weak self] _ in
            guard let self, let code = dcContext.getSecurejoinQr(chatId: self.chatId) else { return }
            _ = dcContext.setConfigFromQR(qrCode: code)
            updateModel()
            navigationController?.popViewController(animated: true)
        }))
        present(alert, animated: true)
    }
}

// MARK: - QRCodeDelegate
extension QrViewController: QrCodeReaderDelegate {
    func handleQrCode(_ qrCode: String) {
        guard let appDelegate = UIApplication.shared.delegate as? AppDelegate, let navigationController else { return }
        navigationController.popToRootViewController(animated: false)
        appDelegate.appCoordinator.coordinate(qrCode: qrCode, from: navigationController)
    }
}

class QRViewModel: ObservableObject {
    @Published var qrCodeHint: String
    @Published var imageData: Data?
    @Published var qr: URL?
    @Published var showReader: Bool

    init(qrCodeHint: String, imageData: Data?, qr: URL?, showReader: Bool) {
        self.qrCodeHint = qrCodeHint
        self.imageData = imageData
        self.qr = qr
        self.showReader = showReader
    }
}

struct AAQRView: View {
    weak var vc: QrViewController?
    @ObservedObject var model: QRViewModel
    @Environment(\.verticalSizeClass) private var verticalSizeClass

    @ViewBuilder func stack<T: View>(@ViewBuilder content: () -> T) -> some View {
        if verticalSizeClass == .compact {
            HStack(spacing: 0, content: content)
        } else {
            VStack(spacing: 0, content: content)
        }
    }

    var body: some View {
        stack {
            if model.showReader {
                QrCodeReaderView(addHints: nil, showTroubleshooting: false, delegate: vc).overlay {
                    if #available(iOS 16.0, *) { // fontWeight is iOS 16+ and the viewfinder is not critical
                        Image(systemName: "viewfinder")
                            .resizable()
                            .scaledToFit()
                            .padding(40)
                            .fontWeight(.ultraLight)
                    }
                }
            }
            VStack {
                if let image = model.imageData {
                    // Using AnimatedImage to decode the SVG data
                    AnimatedImage(data: image)
                        .resizable()
                        .clipShape(RoundedRectangle(cornerRadius: 20, style: .continuous))
                        .scaledToFit()
                        .accessibilityHint(model.qrCodeHint)
                        .shadow(radius: 30)
                        .padding(30)
                }
                if let qr = model.qr {
                    if #available(iOS 16.0, *) {
                        ShareLink(String.localized("share_invite_link"), item: qr)
                    } else if let vc {
                        Button(String.localized("share_invite_link")) {
                            Utils.share(url: qr, parentViewController: vc, sourceView: vc.view)
                        }
                    }
                }
            }
            .frame(maxWidth: verticalSizeClass == .compact ? nil : .infinity, alignment: .center)
            .background(Color(uiColor: .secondarySystemBackground))
            .shadow(radius: 20)
        }
    }
}
