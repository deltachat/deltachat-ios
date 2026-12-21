import Foundation
import DcCore

enum RelayData {
    case forwardMessages(srcContextId: Int, ids: [Int])
    case forwardMessage(text: String?, fileData: Data?, fileName: String?)
    case forwardVCard(Data)
    case share([CodableNSItemProvider])
}

class RelayHelper {
    static var shared: RelayHelper = RelayHelper()
    var dialogTitle: String = ""
    var data: RelayData? {
        didSet {
            NotificationCenter.default.post(name: Event.relayHelperDidChange, object: nil)
        }
    }

    // forwarding messages

    func setForwardVCard(vcardData: Data) {
        finishRelaying()
        self.dialogTitle = String.localized("chat_share_with_title")
        self.data = .forwardVCard(vcardData)
    }

    func setForwardMessage(dialogTitle: String, text: String?, fileData: Data?, fileName: String?) {
        finishRelaying()
        self.dialogTitle = dialogTitle
        self.data = .forwardMessage(text: text, fileData: fileData, fileName: fileName)
    }

    func setForwardMessages(messageIds: [Int]) {
        finishRelaying()
        self.dialogTitle = String.localized("forward_to")
        self.data = .forwardMessages(srcContextId: DcAccounts.shared.getSelected().id, ids: messageIds)
    }
    
    func setShareItems(items: [CodableNSItemProvider]) {
        finishRelaying()
        self.dialogTitle = String.localized("chat_share_with_title")
        self.data = .share(items)
    }

    func isForwarding() -> Bool {
        switch data {
        case .forwardMessage, .forwardVCard, .forwardMessages: true
        default: false
        }
    }
    
    func isSharing() -> Bool {
        if case .share = data { true } else { false }
    }
    
    func shareAndFinishRelaying(to chatId: Int) {
        if case .share(let items) = data {
            let dcContext = DcAccounts.shared.getSelected()
            for item in items {
                let msg: DcMsg
                switch item {
                case let .contentsAt(url, viewType):
                    msg = dcContext.newMessage(viewType: viewType)
                    msg.setFile(filepath: url.relativePath)
                case .text(let text):
                    msg = dcContext.newMessage(viewType: DC_MSG_TEXT)
                    msg.text = text
                }
                dcContext.sendMessage(chatId: chatId, message: msg)
            }
            DcUtils.donateSendMessageIntent(
                context: dcContext,
                chatId: chatId,
                chatAvatar: dcContext.getChat(chatId: chatId).profileImage
            )
        }
        // Remove temp files in share extension dir
        try? FileManager.default.removeItem(at: shareExtensionDirectory)
        finishRelaying()
    }

    func forwardIdsAndFinishRelaying(to chatId: Int) {
        if case .forwardMessages(let srcContextId, let messageIds) = data {
            let srcContext = DcAccounts.shared.get(id: srcContextId)
            let dcContext = DcAccounts.shared.getSelected()

            if srcContext.id != dcContext.id {
                srcContext.forwardMessagesToAccount(messageIds: messageIds, destContextId: dcContext.id, destChatId: chatId)
            } else {
                if dcContext.getChat(chatId: chatId).isSelfTalk {
                    for id in messageIds {
                        let curr = dcContext.getMessage(id: id)
                        if curr.canSave && curr.savedMessageId == 0 && curr.chatId != chatId {
                            dcContext.saveMessages(with: [curr.id])
                        } else {
                            dcContext.forwardMessages(with: [curr.id], to: chatId)
                        }
                    }
                } else {
                    dcContext.forwardMessages(with: messageIds, to: chatId)
                }
            }
        }
        finishRelaying()
    }

    func forwardIdsCount() -> Int {
        if case .forwardMessages(_, let messageIds) = data {
            return messageIds.count
        }
        return 0
    }

    func finishRelaying() {
        dialogTitle = ""
        data = nil
    }
}
