import AppIntents
import UIKit
import DcCore

/// The naming is a bit confusing but this integrates our shortcuts to chats and mini apps with the Shortcuts.app

@available(iOS 16, *) // if you set this to 17, shortcuts crash delta chat
struct DcAppShortcutsProvider: AppShortcutsProvider {
    @AppShortcutsBuilder static var appShortcuts: [AppShortcut] {
        AppShortcut(
            intent: OpenShortcutIntent(),
            phrases: [
                "Open \(\.$target) in \(.applicationName)",
                "Open a shortcut in \(.applicationName)",
                "Open a chat in \(.applicationName)",
                "Open a mini app in \(.applicationName)",
            ],
            shortTitle: "Open a shortcut"
        )
        AppShortcut(
            intent: SendMessageIntent(),
            phrases: [
                "Send a message to \(\.$chat) in \(.applicationName)",
                "Send a message in \(.applicationName)",
            ],
            shortTitle: "Send a message"
        )
    }
}

@available(iOS 16, *)
struct OpenShortcutIntent: OpenIntent {
    static var title: LocalizedStringResource = "Open shortcut"

    @Parameter(title: "Shortcut", requestValueDialog: "Which chat or mini app would you like to open?")
    var target: Shortcut

    func perform() async throws -> some IntentResult {
        await UIApplication.shared.open(target.url)
        return .result()
    }
}

@available(iOS 16, *)
struct SendMessageIntent: AppIntent {
    static var title: LocalizedStringResource = "Send message"

    @Parameter(title: "Chat", requestValueDialog: "Which chat would you like to send a message to?", query: ShortcutQuery(options: .includeChats))
    var chat: Shortcut

    @Parameter(title: "Message")
    var text: String

    static var parameterSummary: some ParameterSummary {
        Summary("Send \(\.$text) to \(\.$chat)")
    }

    @MainActor func perform() async throws -> some IntentResult {
        switch chat {
        case let .chat(accountId, chatId, _, _, _):
            (UIApplication.shared.delegate as? AppDelegate)?.ensureMainIoIsRunning()
            let dcContext = DcAccounts.shared.get(id: accountId)
            let msg = dcContext.newMessage(viewType: DC_MSG_TEXT)
            msg.text = text
            dcContext.sendMessage(chatId: chatId, message: msg)
            return .result()
        default: throw SendError.invalidChatSelected
        }
    }
    enum SendError: Error {
        case invalidChatSelected
    }
}

