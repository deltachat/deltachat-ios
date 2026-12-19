import UIKit
import DcCore

class AddGroupMembersViewController: GroupMembersViewController {
    var onMembersSelected: ((Set<Int>) -> Void)?
    private let chat: DcChat?

    private lazy var cancelButton: UIBarButtonItem = {
        let button = UIBarButtonItem(barButtonSystemItem: .cancel, target: self, action: #selector(cancelButtonPressed))
        return button
    }()

    lazy var doneButton: UIBarButtonItem = {
        let button = UIBarButtonItem(barButtonSystemItem: .done, target: self, action: #selector(doneButtonPressed))
        return button
    }()

    // add members of new group, no chat object yet
    init(dcContext: DcContext, preselected: Set<Int>) {
        self.chat = nil
        super.init(dcContext: dcContext)
        selectedContactIds = preselected
    }

    // add members of existing group
    init(dcContext: DcContext, chatId: Int) {
        self.chat = dcContext.getChat(chatId: chatId)
        super.init(dcContext: dcContext)
        selectedContactIds = Set(dcContext.getChat(chatId: chatId).getContactIds(dcContext))
        onMembersSelected = { memberIds in
            let oldMemberIds = dcContext.getChat(chatId: chatId).getContactIds(dcContext)
            for contactId in oldMemberIds where !memberIds.contains(contactId) {
                _ = dcContext.removeContactFromChat(chatId: chatId, contactId: contactId)
            }
            for contactId in memberIds {
                _ = dcContext.addContactToChat(chatId: chatId, contactId: contactId)
            }
        }
    }

    required init?(coder _: NSCoder) {
        fatalError("init(coder:) has not been implemented")
    }

    // MARK: - lifecycle
    override func viewDidLoad() {
        super.viewDidLoad()
        title = String.localized("group_add_members")
        navigationItem.rightBarButtonItem = doneButton
        navigationItem.leftBarButtonItem = cancelButton
        contactIds = loadMemberCandidates()
    }

    @objc func cancelButtonPressed() {
        navigationController?.popViewController(animated: true)
    }

    @objc func doneButtonPressed() {
        if let onMembersSelected = onMembersSelected {
            onMembersSelected(selectedContactIds)
        }
        navigationController?.popViewController(animated: true)
    }

    func loadMemberCandidates() -> [Int] {
        return dcContext.getContacts(flags: DC_GCL_ADD_SELF)
    }

    // MARK: - search
    override open func filterContactIds(queryString: String) -> [Int] {
        return dcContext.getContacts(flags: DC_GCL_ADD_SELF, queryString: queryString)
    }
}
