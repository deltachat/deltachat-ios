import Foundation
import UIKit
import MobileCoreServices
import AVFoundation
import Intents

public struct DcUtils {

    public static func getInitials(inputName: String) -> String {
        if let firstLetter = inputName.first {
            return firstLetter.uppercased()
        } else {
            return ""
        }
    }

    public static func donateSendMessageIntent(context: DcContext, chatId: Int) {
        let chat = context.getChat(chatId: chatId)
        let me = context.getContact(id: Int(DC_CONTACT_ID_SELF))
        let intent = INSendMessageIntent(forChat: chat, msg: nil, sender: me)
        let userActivity = NSUserActivity(activityType: NSStringFromClass(INSendMessageIntent.self))
        let response = INSendMessageIntentResponse(code: .success, userActivity: userActivity)
        let interaction = INInteraction(intent: intent, response: response)
        interaction.groupIdentifier = "\(context.id)"
        interaction.direction = .outgoing
        interaction.donate(completion: { error in
            if error != nil {
                logger.error(error.debugDescription)
            }
        })
    }

    static func copyAndFreeArray(inputArray: OpaquePointer?) -> [Int] {
        var acc: [Int] = []
        let len = dc_array_get_cnt(inputArray)
        for i in 0 ..< len {
            let e = dc_array_get_id(inputArray, i)
            acc.append(Int(e))
        }
        dc_array_unref(inputArray)

        return acc
    }

    public static func getMimeTypeForPath(path: String) -> String {
        let url = NSURL(fileURLWithPath: path)
        let pathExtension = url.pathExtension

        if let uti = UTTypeCreatePreferredIdentifierForTag(kUTTagClassFilenameExtension, pathExtension! as NSString, nil)?.takeRetainedValue() {
            if let mimetype = UTTypeCopyPreferredTagWithClass(uti, kUTTagClassMIMEType)?.takeRetainedValue() {
                return mimetype as String
            }
        }
        return "application/octet-stream"
    }

    public static func getConnectivityString(dcContext: DcContext, connectedString: String) -> String {
        let connectivity = dcContext.getConnectivity()
        if connectivity >= DC_CONNECTIVITY_CONNECTED {
            return connectedString
        } else if connectivity >= DC_CONNECTIVITY_WORKING {
            return String.localized("connectivity_updating")
        } else if connectivity >= DC_CONNECTIVITY_CONNECTING {
          return String.localized("connectivity_connecting")
        } else if UserDefaults.nseFetching {
          return String.localized("connectivity_updating")
        } else {
          return String.localized("connectivity_not_connected")
        }
    }

    public static func showRecentlySeen(context: DcContext, chat: DcChat) -> Bool {
        var recentlySeen = false
        if !chat.isSelfTalk && !chat.isMultiUser && !chat.isDeviceTalk {
            let contactIds = chat.getContactIds()
            if contactIds.count == 1 {
                recentlySeen = context.getContact(id: contactIds[0]).freshness == DC_FRESHNESS_RECENTLY_SEEN
            }
        }
        return recentlySeen
    }
}

extension INSendMessageIntent {
    convenience init(forChat dcChat: DcChat, msg: DcMsg?, sender: DcContact?, webxdc: WebxdcInfo? = nil) {
        let dcContext = dcChat.dcContext
        let sender = sender ?? (msg?.fromContactId).map(dcContext.getContact)
        let overrideSenderName = webxdc?.name ?? sender.flatMap { msg?.getSenderName($0, markOverride: true) }
        let overrideSenderImage = webxdc.flatMap { msg?.getWebxdcBlob(filename: $0.icon) }?.nilIfEmpty
        self.init(
            recipients: dcChat.isMultiUser || sender?.id == Int(DC_CONTACT_ID_SELF) ? dcChat.getContacts().map {
                INPerson(forContact: $0, dcContext: dcContext)
            }.compactMap(\.self) : nil,
            outgoingMessageType: .outgoingMessageText,
            content: nil,
            speakableGroupName: dcChat.isMultiUser ? INSpeakableString(spokenPhrase: dcChat.name) : nil,
            conversationIdentifier: "\(dcContext.id).\(dcChat.id)",
            serviceName: "Delta Chat",
            sender: sender.map {
                INPerson(forContact: $0, name: overrideSenderName, image: overrideSenderImage, dcContext: dcContext)
            },
            attachments: nil
        )
        dcChat.profileImage?.pngData().map(setGroupImage)
    }

    /// There is a compiler bug that causes this to crash at runtime when the keypath is defined inside the convenience init block.
    /// Using it from a function like this works. See similar https://developer.apple.com/forums/thread/115786
    private func setGroupImage(_ imageData: Data) {
        setImage(INImage(imageData: imageData), forParameterNamed: \.speakableGroupName)
    }

    /// Derived from the conversationIdentifier
    public var conversation: (dcContextId: Int, dcChatId: Int)? {
        let components = conversationIdentifier?.components(separatedBy: ".").prefix(3).compactMap(Int32.init).map(Int.init) ?? []
        guard components.count == 2 else { return nil }
        return (components[0], components[1])
    }
}

extension INPerson {
    convenience init(forContact dcContact: DcContact, name: String? = nil, image: Data? = nil, dcContext: DcContext) {
        self.init(
            personHandle: INPersonHandle(value: "\(dcContext.id)-\(dcContact.id)", type: .unknown),
            nameComponents: nil,
            displayName: name ?? dcContact.displayName,
            image: (image ?? dcContact.profileImage?.pngData()).flatMap(INImage.init(imageData:)),
            contactIdentifier: UserDefaults.cnContacts["\(dcContext.id)-\(dcContact.id)"]?.identifier,
            customIdentifier: "\(dcContext.id)-\(dcContact.id)",
            isMe: dcContact.id == DC_CONTACT_ID_SELF
        )
    }

    public var dcContactIdentifier: String? {
        customIdentifier ?? contactIdentifier.flatMap { id in
            UserDefaults.cnContacts.first { id == $1.identifier }?.key
        }
    }
    
    public var contact: (dcContextId: Int, dcContactId: Int)? {
        let components = dcContactIdentifier?.components(separatedBy: ".").prefix(3).compactMap(Int32.init).map(Int.init) ?? []
        guard components.count == 2 else { return nil }
        return (components[0], components[1])
    }
}
