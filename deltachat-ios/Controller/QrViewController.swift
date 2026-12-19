import Foundation
import SwiftUI
import DcCore
import SDWebImageSwiftUI

class QrViewController: UIViewController {
    private let dcContext: DcContext
    private let chatId: Int
    private let model: QRViewModel

    private lazy var closeButton = UIBarButtonItem(systemItem: .close, primaryAction: UIAction { [weak self] _ in
        self?.dismiss(animated: true)
    })

    private lazy var moreButton = UIBarButtonItem(
        image: UIImage(systemName: .ellipsisNavigation()),
        menu: UIMenu { [weak self] in
            UIAction(title: String.localized("menu_copy_to_clipboard"), image: UIImage(systemName: "document.on.document")) { [weak self] _ in
                UIPasteboard.general.url = self?.model.qr
            }
            if self?.model.showReader == true {
                if UIPasteboard.general.hasStrings || UIPasteboard.general.hasURLs {
                    UIAction(title: String.localized("paste_from_clipboard"), image: UIImage(systemName: "doc.on.clipboard")) { [weak self] _ in
                        self?.handleQrCode(UIPasteboard.general.string ?? UIPasteboard.general.url?.absoluteString ?? "")
                    }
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
            }
            UIAction(title: String.localized("withdraw_qr_code"), image: UIImage(systemName: "trash"), attributes: [.destructive]) { [weak self] _ in
                self?.withdrawQrCode()
            }
        }
    )

    init(dcContext: DcContext, chatId: Int = 0) {
        self.dcContext = dcContext
        self.chatId = chatId
        let qrCodeHint = if chatId == 0 {
            String.localized("qrshow_join_contact_hint", dcContext.displayname ?? .localized("unnamed"))
        } else {
            String.localized("qrshow_join_group_hint", dcContext.getChat(chatId: chatId).name)
        }
        self.model = QRViewModel(
            qrCodeHint: qrCodeHint,
            imageData: dcContext.getSecurejoinQrSVG(chatId: chatId)?.data(using: .utf8),
            qr: dcContext.getSecurejoinQr(chatId: chatId).flatMap(URL.init(string:)),
            showReader: chatId == 0
        )
        super.init(nibName: nil, bundle: nil)

        let host = UIHostingController(rootView: QRView(vc: self, model: model))
        addChild(host)
        view.addSubview(host.view)
        host.didMove(toParent: self)
        host.view.fillSuperview()
        host.view.clipsToBounds = true

        title = model.showReader ? nil : String.localized("qrshow_title")
        navigationItem.rightBarButtonItem = moreButton
    }

    required init?(coder _: NSCoder) { fatalError("init(coder:) has not been implemented") }

    override func viewWillAppear(_ animated: Bool) {
        super.viewWillAppear(animated)
        let isBeingPresented = navigationController?.isBeingPresented ?? isBeingPresented
        let isFirstVC = navigationController?.viewControllers.first == self
        navigationItem.leftBarButtonItem = isBeingPresented && isFirstVC ? closeButton : nil
    }

    private func share() {
        guard let inviteLink = model.qr else { return }
        Utils.share(url: inviteLink, parentViewController: self, sourceItem: moreButton)
    }

    private func withdrawQrCode() {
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
            dismiss(animated: true)
        }))
        present(alert, animated: true)
    }
}

// MARK: - QRCodeDelegate
extension QrViewController: QrCodeReaderDelegate {
    func handleQrCode(_ qrCode: String) {
        guard let appCoordinator = view.window?.appCoordinator else { return }
        dismiss(animated: true) {
            appCoordinator.coordinate(qrCode: qrCode, from: appCoordinator.navigationController)
        }
    }
}

private class QRViewModel: ObservableObject {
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

private struct QRView: View {
    weak var vc: QrViewController?
    @ObservedObject var model: QRViewModel
    @Environment(\.verticalSizeClass) private var verticalSizeClass
    @State private var temporarilyHideScanner: Bool = false
    private var showReader: Bool { model.showReader && !temporarilyHideScanner }
    private let qrCodeReaderOverlap: CGFloat = if #available(iOS 16.0, *) { 30 } else { 0 }

    @ViewBuilder private func stack<T: View>(@ViewBuilder content: () -> T) -> some View {
        if verticalSizeClass == .compact {
            HStack(spacing: 0, content: content)
        } else {
            VStack(spacing: 0, content: content)
        }
    }

    var body: some View {
        stack {
            if showReader {
                QrCodeReaderView(addHints: "", showTroubleshooting: false, delegate: vc, additionalSafeAreaInsets: .init(
                    top: 0,
                    leading: 0,
                    bottom: verticalSizeClass == .compact ? 0 : qrCodeReaderOverlap,
                    trailing: verticalSizeClass == .compact ? qrCodeReaderOverlap : 0
                ))
                    .ignoresSafeArea()
                    .overlay {
                        if #available(iOS 16.0, *) { // fontWeight is iOS 16+ and the viewfinder is not critical
                            Image(systemName: "viewfinder")
                                .resizable()
                                .scaledToFit()
                                .padding(50)
                                .fontWeight(.ultraLight)
                                .foregroundStyle(.white)
                                .padding(verticalSizeClass == .compact ? .trailing : .bottom, qrCodeReaderOverlap)
                        }
                    }
                    .transition(.move(edge: verticalSizeClass == .compact ? .leading : .top))
            }
            VStack {
                Spacer(minLength: 20)
                if let image = model.imageData {
                    Text(model.qrCodeHint)
                    Spacer(minLength: 20)
                    // Using AnimatedImage to decode the SVG data
                    AnimatedImage(data: image)
                        .resizable()
                        .clipShape(RoundedRectangle(cornerRadius: 20, style: .continuous))
                        .scaledToFit()
                        .accessibilityHint(model.qrCodeHint)
                    Spacer(minLength: 12)
                }
                if let qr = model.qr {
                    Text(String.localized("qrshow_cant_scan_code"))
                        .font(.callout)
                        .opacity(0.8)
                    if #available(iOS 16.0, *) {
                        ShareLink(String.localized("share_invite_link"), item: qr)
                    } else if let vc {
                        Button(String.localized("share_invite_link")) {
                            Utils.share(url: qr, parentViewController: vc, sourceView: vc.view)
                        }
                    }
                }
            }
            .padding(.horizontal, 20)
            .frame(maxWidth: verticalSizeClass == .compact && showReader ? nil : .infinity, maxHeight: .infinity)
            .modifier { view in
                // We are intentionally using model.showReader and not self.showReader to not return a
                // different view when showing/hiding scanner because that would break the animation.
                if #available(iOS 16.0, *), model.showReader {
                    view.background {
                        UnevenRoundedRectangle(
                            topLeadingRadius: 30,
                            bottomLeadingRadius: verticalSizeClass == .compact ? 30 : 0,
                            topTrailingRadius: verticalSizeClass == .compact ? 0 : 30,
                            style: .continuous
                        )
                        .fill(Color(uiColor: .secondarySystemBackground))
                        .shadow(radius: 20)
                        .ignoresSafeArea()
                    }.padding(verticalSizeClass == .compact ? .leading : .top, -qrCodeReaderOverlap)
                } else { view.background(Color(uiColor: .secondarySystemBackground)) }
            }
            .onTapGesture {
                withAnimation { temporarilyHideScanner.toggle() }
            }
        }
    }
}
