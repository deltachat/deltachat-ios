import DcCore
import _AppIntents_UIKit
import AppIntents
import WidgetKit
import SwiftUI

@available(iOS 17.0, *)
struct SelectShortcutsIntent: WidgetConfigurationIntent {
    static var title: LocalizedStringResource = "Select Shortcuts"

    @Parameter(
        title: "Shortcuts",
        size: [
            .systemSmall: .init(min: 1, max: 4),
            .systemMedium: .init(min: 1, max: 8),
        ],
        query: ShortcutQuery()
    )
    var shortcuts: [Shortcut]?
}

@available(iOS 16.0, *)
struct ShortcutQuery: EntityStringQuery {
    struct QueryOptions: OptionSet {
        let rawValue: Int
        static let includeWebxdc = Self(rawValue: 1 << 0)
        static let includeChats  = Self(rawValue: 1 << 1)
        static let includeAll: Self = [.includeWebxdc, .includeWebxdc]
    }
    
    var options: QueryOptions = .includeAll

    /// ----------------------------------
    /// **DO NOT** start dcAccounts.startIo() in widget.
    /// This works only for one process, and widgets may run concurrently to the main app in their own process.
    /// ----------------------------------

    func entities(for identifiers: [String]) async throws -> [Shortcut] {
        let dcAccounts = DcAccounts.shared
        #if !MAIN_APPLICATION
        dcAccounts.openDatabase(writeable: false)
        defer { dcAccounts.closeDatabase() }
        #endif
        return identifiers.compactMap { identifier in
            let parts = identifier.split(separator: "-")
            guard parts.count == 3 else { return nil }
            let (type, accountId, id) = (parts[0], Int(Int32(parts[1]) ?? 0), Int(Int32(parts[2]) ?? 0))
            let dcContext = dcAccounts.get(id: accountId)
            if type == "chat" && options.contains(.includeChats) {
                let chat = dcContext.getChat(chatId: id)
                guard chat.isValid else { return nil }
                return .chat(accountId: accountId, chatId: id, title: chat.name, image: chat.profileImage, color: chat.color)
            } else if type == "app" && options.contains(.includeWebxdc) {
                let msg = dcContext.getMessage(id: id)
                guard msg.isValid, let info = msg.getWebxdcInfo() else { return nil }
                let document = info.document ?? ""
                let title = document.isEmpty ? info.name : "\(document) – \(info.name)"
                let chat = dcContext.getChat(chatId: msg.chatId)
                let subtitle = chat.name.isEmpty ? nil : "Shared with " + chat.name
                return .app(accountId: accountId, chatId: msg.chatId, messageId: msg.id, title: title, subtitle: subtitle, image: msg.getWebxdcPreviewImage())
            } else {
                return nil
            }
        }
    }

    func suggestedEntities() async throws -> [Shortcut] {
        try await entities(matching: "")
    }

    func entities(matching string: String) async throws -> [Shortcut] {
        let dcAccounts = DcAccounts.shared
        #if !MAIN_APPLICATION
        dcAccounts.openDatabase(writeable: false)
        defer { dcAccounts.closeDatabase() }
        #endif
        var results: [Shortcut] = []
        for context in dcAccounts.getAll().map(dcAccounts.get(id:)) {
            if options.contains(.includeChats) {
                let chatlist = context.getChatlist(flags: 0 | DC_GCL_NO_SPECIALS, queryString: string.nilIfEmpty, queryId: 0)
                for i in 0..<chatlist.length {
                    let chat = context.getChat(chatId: chatlist.getChatId(index: i))
                    results.append(.chat(accountId: context.id, chatId: chat.id, title: chat.name, image: chat.profileImage, color: chat.color))
                }
            }
            if options.contains(.includeWebxdc) {
                let apps = context.getChatMedia(chatId: 0, messageType: DC_MSG_WEBXDC, messageType2: 0, messageType3: 0)
                for msg in apps.reversed().map(context.getMessage(id:))
                        where string.isEmpty || msg.getWebxdcAppName().localizedStandardContains(string) {
                    if let info = msg.getWebxdcInfo() {
                        let document = info.document ?? ""
                        let title = document.isEmpty ? info.name : "\(document) – \(info.name)"
                        let chat = context.getChat(chatId: msg.chatId)
                        let subtitle = chat.name.isEmpty ? nil : "Shared with " + chat.name
                        results.append(.app(accountId: context.id, chatId: msg.chatId, messageId: msg.id, title: title, subtitle: subtitle, image: msg.getWebxdcPreviewImage()))
                    }
                }
            }
        }
        return results
    }
}

@available(iOS 17, *)
struct ShortcutsProvider: AppIntentTimelineProvider {
    struct Entry: TimelineEntry {
        let date: Date
        let shortcuts: [Shortcut]
    }

    func placeholder(in context: Context) -> Entry {
        let shortcuts: [Shortcut] = [
            .app(accountId: 0, chatId: 0, messageId: 0, title: "checklist", image: UIImage(named: "checklist")),
            .app(accountId: 0, chatId: 1, messageId: 1, title: "hello", image: UIImage(named: "hello")),
            .app(accountId: 0, chatId: 2, messageId: 2, title: "packabunchas", image: UIImage(named: "packabunchas")),
            .chat(accountId: 0, chatId: 3, title: "Messages to self", image: UIImage(named: "saved-messages"), color: .green),
            .app(accountId: 0, chatId: 4, messageId: 4, title: "pixel", image: UIImage(named: "pixel")),
            .app(accountId: 0, chatId: 5, messageId: 5, title: "webxdc", image: UIImage(named: "webxdc")),
            .chat(accountId: 0, chatId: 6, title: "Broadcast", image: UIImage(named: "broadcast"), color: .red),
        ]
        let limit = context.family == .systemSmall ? 4 : 8
        return Entry(date: Date(), shortcuts: Array(shortcuts.prefix(limit)))
    }

    func snapshot(for configuration: SelectShortcutsIntent, in context: Context) async -> Entry {
        placeholder(in: context)
    }

    func timeline(for configuration: SelectShortcutsIntent, in context: Context) async -> Timeline<Entry> {
        Timeline(entries: [Entry(date: Date(), shortcuts: configuration.shortcuts ?? [])], policy: .never)
    }
}

@available(iOS 16.0, *)
enum Shortcut: Identifiable, AppEntity {
    case chat(accountId: Int, chatId: Int, title: String, image: UIImage?, color: UIColor)
    case app(accountId: Int, chatId: Int, messageId: Int, title: String, subtitle: String? = nil, image: UIImage?)

    static var defaultQuery = ShortcutQuery()
    static var typeDisplayRepresentation = TypeDisplayRepresentation(name: "Shortcut")
    var displayRepresentation: DisplayRepresentation {
        return switch self {
        case let .app(_, _, _, title, subtitle, image):
            DisplayRepresentation(title: "\(title)", subtitle: subtitle.map { "\($0)" }, image: image?.representation)
        case let .chat(_, _, title, image, _):
            DisplayRepresentation(title: "\(title)", image: image?.circularRepresentation)
        }
    }

    var id: String {
        return switch self {
        case let .chat(accountId, chatId, _, _, _): "chat-\(accountId)-\(chatId)"
        case let .app(accountId, _, messageId, _, _, _): "app-\(accountId)-\(messageId)"
        }
    }

    var url: URL {
        var urlComponents = URLComponents()
        urlComponents.scheme = "chat.delta.deeplink"
        switch self {
        case let .app(accountId, chatId, messageId, _, _, _):
            urlComponents.host = "webxdc"
            urlComponents.queryItems = [
                URLQueryItem(name: "msgId", value: "\(messageId)"),
                URLQueryItem(name: "chatId", value: "\(chatId)"),
                URLQueryItem(name: "accountId", value: "\(accountId)"),
            ]
        case let .chat(accountId, chatId, _, _, _):
            urlComponents.host = "chat"
            urlComponents.queryItems = [
                URLQueryItem(name: "chatId", value: "\(chatId)"),
                URLQueryItem(name: "accountId", value: "\(accountId)"),
            ]
        }
        return urlComponents.url!
    }
}

@available(iOS 16.0, *)
private extension UIImage {
    var representation: DisplayRepresentation.Image? {
        pngData().map({ DisplayRepresentation.Image(data: $0, isTemplate: false) })
    }
    var circularRepresentation: DisplayRepresentation.Image? {
        if #available(iOS 17.0, *) {
            pngData().map({ DisplayRepresentation.Image(data: $0, isTemplate: false, displayStyle: .circular) })
        } else {
            representation
        }
    }
}
