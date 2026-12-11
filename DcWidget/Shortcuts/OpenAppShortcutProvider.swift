import AppIntents

/// The naming is a bit confusing but this integrates our shortcuts to chats and mini apps with the Shortcuts.app

@available(iOS 16, *) // if you set this to 17, shortcuts crash delta chat
struct OpenAppShortcutProvider: AppShortcutsProvider {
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
    }
}

@available(iOS 16, *)
struct OpenShortcutIntent: OpenIntent {
    static var title: LocalizedStringResource = "Open shortcut"

    @Parameter(title: "Shortcut", requestValueDialog: IntentDialog("Which chat or mini app would you like to open?"))
    var target: Shortcut

    func perform() async throws -> some IntentResult {
        #if MAIN_APPLICATION
        await UIApplication.shared.open(target.url)
        #endif
        return .result()
    }
}
