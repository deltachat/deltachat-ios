import Foundation
import UIKit
import DcCore
import LocalAuthentication

extension URL {
    var isDeltaChatInvitation: Bool {
        if let host, host == Utils.inviteDomain {
            return true
        } else {
            return false
        }
    }
}
struct Utils {
    public static let inviteDomain = "i.delta.chat"

    // MARK: - Proxy

    static func isProxy(url proxyURL: URL, dcContext: DcContext) -> Bool {
        let parsedProxy = dcContext.checkQR(qrCode: proxyURL.absoluteString)

        return parsedProxy.state == DC_QR_PROXY
    }

    // MARK: - Email
    static func isEmail(url: URL) -> Bool {
        let mailScheme = "mailto"
        if let scheme = url.scheme {
            return mailScheme == scheme && DcContext.mayBeValidAddr(email: url.absoluteString.substring(mailScheme.count + 1, url.absoluteString.count))
        }
        return false
    }

    static func getEmailFrom(_ url: URL) -> String {
        let mailScheme = "mailto"
        return url.absoluteString.substring(mailScheme.count + 1, url.absoluteString.count)
    }

    public static func getBackgroundImageURL(name: String) -> URL? {
        let fileManager = FileManager.default
        let urls = fileManager.urls(for: .applicationSupportDirectory, in: .userDomainMask) as [URL]
        guard let identifier = Bundle.main.bundleIdentifier else {
            logger.error("backgroundImageURL: Could not find bundle identifier")
            return nil
        }
        guard let directoryURL = urls.last else {
            logger.error("backgroundImageURL: Could not find directory url for .applicationSupportDirectory in .userDomainMask")
            return nil
        }
        return directoryURL.appendingPathComponent(identifier).appendingPathComponent(name)
    }

    public static func getInviteLink(context: DcContext, chatId: Int) -> String? {
        return context.getSecurejoinQr(chatId: chatId)
    }

    public static func share(attachmentsOf messages: [DcMsg], parentViewController: UIViewController, sourceView: UIView? = nil, sourceItem: UIBarButtonItem? = nil) {
        var objectsToShare = [Any]()
        for message in messages {
            guard let scrambledURL = message.fileURL else { continue }

            let shareURL: URL
            if let filename = message.filename {
                let cleanURL = FileManager.default.temporaryDirectory.appendingPathComponent(filename)
                shareURL = FileHelper.copyIfPossible(src: scrambledURL, dest: cleanURL)
            } else {
                shareURL = scrambledURL
            }

            if message.type == DC_MSG_WEBXDC {
                let dict = message.getWebxdcInfoDict()
                let previewImage = message.getWebxdcPreviewImage()
                let previewText = dict["name"] as? String ?? shareURL.lastPathComponent
                objectsToShare.append(WebxdcItemSource(
                    title: previewText,
                    previewImage: previewImage,
                    url: shareURL
                ))
            } else {
                objectsToShare.append(shareURL)
            }
        }

        guard !objectsToShare.isEmpty else { return }

        let activityVC = UIActivityViewController(activityItems: objectsToShare, applicationActivities: nil)
        if objectsToShare.contains(where: { $0 is WebxdcItemSource }) {
            // WebxdcItemSource fails to copy so just hide the option
            activityVC.excludedActivityTypes = [.copyToPasteboard]
        }
        if let sourceItem {
            activityVC.popoverPresentationController?.barButtonItem = sourceItem
        } else if let sourceView {
            activityVC.popoverPresentationController?.sourceView = sourceView
        } else {
            logger.error("set sourceView or sourceItem to avoid iPad crashes")
            return
        }
        parentViewController.present(activityVC, animated: true, completion: nil)
    }

    public static func share(log: String, parentViewController: UIViewController, sourceItem: UIBarButtonItem) {
        guard let logData = log.data(using: .utf8) else { return }

        // UTF-8 byte order mark, commonly seen in text files. See [List Of file signatures](https://en.wikipedia.org/wiki/List_of_file_signatures)
        var data = Data([0xEF, 0xBB, 0xBF])
        data.append(logData)

        let tempLogfileURL = FileManager.default.temporaryDirectory.appendingPathComponent("deltachat-log.txt")
        try? FileManager.default.removeItem(at: tempLogfileURL)
        try? data.write(to: tempLogfileURL)
        
        Utils.share(url: tempLogfileURL, parentViewController: parentViewController, sourceItem: sourceItem)
            .completionWithItemsHandler = { _, _, _, _ in
                try? FileManager.default.removeItem(at: tempLogfileURL)
            }
    }

    public static func share(url: String, parentViewController: UIViewController, sourceItem: UIBarButtonItem) {
        guard let url = URL(string: url) else { return }
        Utils.share(url: url, parentViewController: parentViewController, sourceItem: sourceItem)
    }

    @discardableResult public static func share(url: URL, parentViewController: UIViewController, sourceItem: UIBarButtonItem) -> UIActivityViewController {
        let activityVC = UIActivityViewController(activityItems: [url], applicationActivities: nil)
        activityVC.popoverPresentationController?.barButtonItem = sourceItem
        parentViewController.present(activityVC, animated: true, completion: nil)
        return activityVC
    }

    public static func share(url: URL, parentViewController: UIViewController, sourceView: UIView) {
        let activityVC = UIActivityViewController(activityItems: [url], applicationActivities: nil)
        activityVC.popoverPresentationController?.sourceView = sourceView // iPad crashes without a source
        parentViewController.present(activityVC, animated: true, completion: nil)
    }

    enum PopoverSource {
        case view(UIView)
        case barButtonItem(UIBarButtonItem)
    }
    
    public static func share(text: String, parentViewController: UIViewController, source: PopoverSource) {
        let activityVC = UIActivityViewController(activityItems: [text], applicationActivities: nil)
        if let sourceItem {
            activityVC.popoverPresentationController?.barButtonItem = sourceItem
        } else if let sourceView {
            activityVC.popoverPresentationController?.sourceView = sourceView
        } else {
            logger.error("set sourceView or sourceItem to avoid iPad crashes")
            return
        }
        parentViewController.present(activityVC, animated: true, completion: nil)
    }

    public static func authenticateDeviceOwner(reason: String, callback: @escaping () -> Void) {
        let localAuthenticationContext = LAContext()
        var error: NSError?
        if localAuthenticationContext.canEvaluatePolicy(.deviceOwnerAuthentication, error: &error) {
            localAuthenticationContext.evaluatePolicy(.deviceOwnerAuthentication, localizedReason: reason) { success, error in
                DispatchQueue.main.async {
                    if success {
                        callback()
                    } else {
                        logger.info("local authentication aborted: \(String(describing: error))")
                    }
                }
            }
        } else {
            logger.info("local authentication unavailable: \(String(describing: error))")
            callback()
        }
    }
}
