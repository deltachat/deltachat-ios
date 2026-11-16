import XCTest
@testable import DcCore

// Disable line length because it triggers when using "record steps"
// swiftlint:disable superfluous_disable_command line_length

let springboard = XCUIApplication(bundleIdentifier: "com.apple.springboard")
let dc = XCUIApplication()
let transport = URL(string: "ci-chatmail.testrun.org")!
let sharedResources = URL(string: ProcessInfo.processInfo.environment["SIMULATOR_SHARED_RESOURCES_DIRECTORY"]!)!

final class DcUITests: XCTestCase {

    override func setUpWithError() throws {
        localizationBundle = Bundle(for: type(of: self))
        continueAfterFailure = false
    }

    override func tearDownWithError() throws {
        DcAccounts.host.removeTestProfiles()
        DcAccounts.simulator.opened { $0.removeTestProfiles() }
    }

    @MainActor func testOnBoarding() throws {
        DcAccounts.simulator.opened {
            $0.selectUnconfiguredProfile()
        }
        dc.launch()
        dc.buttons[.localized("onboarding_create_instant_account")].tap()
        dc.typeText("Onboarding Test")
        dc.buttons[.localized("instant_onboarding_create")].tap()
        XCTAssert(dc.staticTexts[.localized("device_talk")].waitForExistence(timeout: 3))
        XCTAssert(dc.staticTexts[.localized("saved_messages")].waitForExistence(timeout: 3))
    }

    @MainActor func testDeletingProfile() throws {
        let dcContext = DcAccounts.simulator.opened {
            $0.selectConfiguredProfile(online: false)
        }
        dc.launch()
        dc.buttons[.localized("switch_account")].tap()
        dc.staticTexts[dcContext.displayname!].press(forDuration: 1)
        dc.buttons[.localized("delete")].tap()
        springboard.typeText("1\n")
        XCTAssert(dc.buttons[.localized("delete_account")].wait(for: \.isHittable, toEqual: true, timeout: 3))
        dc.buttons[.localized("delete_account")].tap()
        XCTAssert(dc.staticTexts[dcContext.displayname!].waitForNonExistence(timeout: 3))
        XCTAssert(dc.staticTexts[.localized("welcome_desktop")].waitForExistence(timeout: 3))
    }

    @MainActor func testCreatingBackup() throws {
        DcAccounts.shared.opened {
            $0.selectConfiguredProfile(online: false)
        }
        dc.launch()
        dc.buttons[.localized("menu_more_options")].tap()
        dc.buttons[.localized("menu_settings")].tap()
        dc.cells.staticTexts[.localized("pref_chats")].tap()
        dc.cells.staticTexts[.localized("export_backup_desktop")].tap()
        springboard.typeText("1\n")
        XCTAssert(dc.buttons[.localized("pref_backup_export_this")].wait(for: \.isHittable, toEqual: true, timeout: 3))
        dc.buttons[.localized("pref_backup_export_this")].tap()
        XCTAssert(dc.staticTexts[containing: .localized("backup_successful_explain_ios")].waitForExistence(timeout: 5))

        // Remove backup file
        for case let url as URL in FileManager.default.enumerator(
            at: sharedResources, includingPropertiesForKeys: nil
        ) ?? .init() where url.lastPathComponent.hasPrefix("delta-chat-backup-") {
            try FileManager.default.removeItem(at: url)
        }
    }

    @MainActor func testCompose() throws {
        DcAccounts.simulator.opened { $0.selectConfiguredProfile(online: true) }
        let contact = DcAccounts.host.selectConfiguredProfile(online: true)
        guard let qr = contact.getSecurejoinQr(chatId: 0).flatMap(URL.init(string:)) else {
            return XCTFail("Failed to get secure join qr")
        }
        dc.open(qr)
        dc.buttons[.localized("ok")].tap()
        XCTAssert(dc.staticTexts[.localized("chat_protection_enabled_tap_to_learn_more")].waitForExistence(timeout: 3))
        XCTAssert(dc.textViews[.localized("write_message_desktop")].waitForExistence(timeout: 10))
        return ()
        dc.textViews[.localized("write_message_desktop")].tap()
        dc.typeText("Hi")
        dc.buttons[.localized("menu_send")].tap()
        dc.backButton.tap()

        // Create group
        dc.buttons[.localized("menu_new_chat")].tap()
        dc.staticTexts[.localized("menu_new_group")].tap()
        dc.staticTexts[.localized("group_name") + ":"].tap()
        dc.typeText("Test Group")
        dc.staticTexts[.localized("chat_description")].tap()
        dc.typeText("Test Description")
        dc.staticTexts[.localized("group_add_members")].tap()
        dc.staticTexts[contact.displayname!].tap()
        dc.buttons["Done"].tap()
        dc.buttons[.localized("create")].tap()
        XCTAssert(dc.textViews[.localized("write_message_desktop")].waitForExistence(timeout: 3))
        dc.textViews[.localized("write_message_desktop")].tap()
        dc.typeText("Hi")
        dc.buttons[.localized("menu_send")].tap()
        // Check if compose vc is removed
        dc.backButton.tap()
        XCTAssert(dc.navigationBars[.localized("pref_chats")].waitForExistence(timeout: 1))
        // Check if group description was added
        dc.staticTexts["Test Group"].tap()
        dc.navigationBars.staticTexts["Test Group"].tap()
        XCTAssert(dc.buttons["Test Description"].exists)
        dc.backButton.tap()
        dc.backButton.tap()

        // Create Channel
        dc.buttons[.localized("menu_new_chat")].tap()
        dc.staticTexts[.localized("new_channel")].tap()
        dc.staticTexts[.localized("channel_name") + ":"].tap()
        dc.typeText("Test Channel")
        dc.staticTexts[.localized("chat_description")].tap()
        dc.typeText("Test Description")
        dc.buttons[.localized("create")].tap()
        XCTAssert(dc.textViews[.localized("write_message_desktop")].waitForExistence(timeout: 3))
        dc.textViews[.localized("write_message_desktop")].tap()
        dc.typeText("Hi")
        dc.buttons[.localized("menu_send")].tap()
        // Check if compose vc is removed
        dc.backButton.tap()
        XCTAssert(dc.navigationBars[.localized("pref_chats")].waitForExistence(timeout: 1))
        // Check if group description was added
        dc.staticTexts["Test Channel"].tap()
        dc.navigationBars.staticTexts["Test Channel"].tap()
        XCTAssert(dc.buttons["Test Description"].exists)
        dc.backButton.tap()
        dc.backButton.tap()
    }
}

// swiftlint:enable superfluous_disable_command line_length


extension DcAccounts {
    @available(*, deprecated, message: "Specifically use host or simulator database")
    static let shared: DcAccounts = simulator

    static let host: DcAccounts = {
        let accounts = DcAccounts()
        accounts.sharedDbLocation = URL(string: ProcessInfo.processInfo.environment["TMPDIR"]!)!
        accounts.openDatabase(writeable: true)
        return accounts
    }()

    static let simulator: DcAccounts = {
        let accounts = DcAccounts()
        accounts.sharedDbLocation = simulatorDBLocation() ?? {
            // The simulatorDB can't be located if the app was never launched.
            dc.launch()
            return simulatorDBLocation()
        }() ?? {
            XCTFail("Failed to find simulator database")
            return nil
        }()
        return accounts
    }()

    /// Find the accounts database that the simulator is using
    static func simulatorDBLocation() -> URL? {
        try? FileManager.default.contentsOfDirectory(
            at: sharedResources.appending(path: "Containers/Shared/AppGroup"),
            includingPropertiesForKeys: [.isDirectoryKey]
        )
        .filter { try $0.resourceValues(forKeys: [.isDirectoryKey]).isDirectory == true }
        .first { FileManager.default.fileExists(atPath: $0.appending(path: "accounts").path) }
    }

    @discardableResult
    func opened<T>(_ batch: (DcAccounts) -> T) -> T {
        dc.terminate()
        openDatabase(writeable: true)
        defer { closeDatabase() }
        return batch(self)
    }

    @discardableResult
    func selectUnconfiguredProfile() -> DcContext {
        let unconfigured = getAll().map(get(id:)).first(where: { !$0.isConfigured() }) ?? get(id: add())
        unconfigured.setConfig("test_relay_set", transport.absoluteString)
        unconfigured.setConfigBool("ui.ios.test_profile", true)
        XCTAssert(select(id: unconfigured.id))
        return unconfigured
    }

    @discardableResult
    func selectConfiguredProfile(online: Bool, caller: String = #function, line: Int = #line) -> DcContext {
        let newProfile = selectUnconfiguredProfile()
        let name = caller + ":\(line)"
        if online {
            XCTAssert(true == (try? newProfile.initTransports(qrCode: nil)))
            blockingCall(method: "wait_for_all_work_done", newProfile.id)
        } else {
            newProfile.addPseudoTransport(addr: "ios.test.\(name)@delta.chat")
            newProfile.setConfig("configured_addr", "ci-ios.test.\(name)@delta.chat")
            newProfile.setConfigBool("bcc_self", false)
        }
        newProfile.setConfig("displayname", "\(name)")
        return newProfile
    }

    func removeTestProfiles() {
        let profiles = getAll().compactMap(get(id:))
        for context in profiles where context.getConfigBool("ui.ios.test_profile") {
            _ = remove(id: context.id)
        }
    }
}

extension DcContext {
    public func addPseudoTransport(addr: String) {
        dc_add_pseudo_transport(contextPointer, addr)
    }
}

extension XCUIElementTypeQueryProvider {
    var backButton: XCUIElement {
        buttons["BackButton"]
    }
}

extension XCUIElementQuery {
    subscript(containing text: String) -> XCUIElement {
        matching(NSPredicate(format: "label CONTAINS %@", text)).firstMatch
    }
}
