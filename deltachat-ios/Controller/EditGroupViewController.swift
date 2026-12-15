import UIKit
import DcCore

class EditGroupViewController: UITableViewController, MediaPickerDelegate {
    private let dcContext: DcContext
    private let chat: DcChat

    private var changeGroupImage: UIImage?
    private var deleteGroupImage: Bool = false

    enum EditRows {
        case name
        case avatar
        case description
    }
    private let editRows: [EditRows]

    var avatarSelectionCell: AvatarSelectionCell

    private lazy var mediaPicker: MediaPicker? = {
        let mediaPicker = MediaPicker(dcContext: dcContext, navigationController: navigationController)
        mediaPicker.delegate = self
        return mediaPicker
    }()

    lazy var groupNameCell: TextFieldCell = {
        let cell = TextFieldCell(description: String.localized(chat.isOutBroadcast ? "channel_name" : "group_name"), placeholder: self.chat.name)
        cell.setText(text: self.chat.name)
        cell.onTextFieldChange = self.groupNameEdited(_:)
        return cell
    }()

    private lazy var descriptionCell: MultilineTextFieldCell = {
        let cell = MultilineTextFieldCell(description: String.localized("chat_description"),
                                          multilineText: dcContext.getChatDescription(chatId: chat.id),
                                          placeholder: String.localized("chat_description"),
                                          lineCount: 6)
        cell.onTextFieldChange = self.descriptionEdited(_:)
        return cell
    }()

    lazy var doneButton: UIBarButtonItem = {
        let button = UIBarButtonItem(barButtonSystemItem: .done, target: self, action: #selector(saveContactButtonPressed))
        button.isEnabled = false
        return button
    }()

    lazy var cancelButton: UIBarButtonItem = {
        let button = UIBarButtonItem(barButtonSystemItem: .cancel, target: self, action: #selector(cancelButtonPressed))
        return button
    }()

    private var focusDescription: Bool

    init(dcContext: DcContext, chat: DcChat, focusDescription: Bool = false) {
        self.dcContext = dcContext
        self.chat = chat
        self.focusDescription = focusDescription
        self.avatarSelectionCell = AvatarSelectionCell(image: chat.profileImage)
        self.editRows = [.name, .avatar, .description]
        super.init(style: .insetGrouped)
        self.avatarSelectionCell.hintLabel.text = String.localized("image")
        self.avatarSelectionCell.onAvatarTapped = onAvatarTapped
        title = String.localized(chat.isOutBroadcast ? "global_menu_edit_desktop" : "menu_edit_group")
    }

    required init?(coder aDecoder: NSCoder) {
        fatalError("init(coder:) has not been implemented")
    }

    override func viewDidLoad() {
        super.viewDidLoad()
        navigationItem.rightBarButtonItem = doneButton
        navigationItem.leftBarButtonItem = cancelButton
        tableView.rowHeight = UITableView.automaticDimension
    }

    override func viewDidAppear(_ animated: Bool) {
        super.viewDidAppear(animated)
        if focusDescription {
            focusDescription = false
            descriptionCell.textField.becomeFirstResponder()
        }
    }

    override func tableView(_ tableView: UITableView, cellForRowAt indexPath: IndexPath) -> UITableViewCell {
        switch editRows[indexPath.row] {
        case .name: return groupNameCell
        case .avatar: return avatarSelectionCell
        case .description: return descriptionCell
        }
    }

    override func tableView(_ tableView: UITableView, numberOfRowsInSection section: Int) -> Int {
        return editRows.count
    }
    
    @objc func saveContactButtonPressed() {
        let newName = groupNameCell.getText()
        if let groupImage = changeGroupImage {
            AvatarHelper.saveChatAvatar(dcContext: dcContext, image: groupImage, for: chat.id)
        } else if deleteGroupImage {
            AvatarHelper.saveChatAvatar(dcContext: dcContext, image: nil, for: chat.id)
        }
        _ = dcContext.setChatName(chatId: chat.id, name: newName ?? "")
        dcContext.setChatDescription(chatId: chat.id, descr: descriptionCell.textField.text)
        navigationController?.popViewController(animated: true)
    }

    @objc func cancelButtonPressed() {
        navigationController?.popViewController(animated: true)
    }

    private func groupNameEdited(_ textField: UITextField) {
        doneButton.isEnabled = true
    }

    private func descriptionEdited(_ textField: UITextView) {
        doneButton.isEnabled = true
    }

    private func onAvatarTapped() {
        let alert = UIAlertController(title: String.localized(chat.isOutBroadcast ? "image" : "select_group_image_desktop"), message: nil, preferredStyle: .safeActionSheet)

        let cameraAction = UIAlertAction(title: String.localized("take_photo"), style: .default, handler: cameraButtonPressed(_:))
        cameraAction.setValue(UIImage(systemName: "camera"), forKey: "image")
        alert.addAction(cameraAction)

        let galleryAction = UIAlertAction(title: String.localized("choose_from_gallery"), style: .default, handler: galleryButtonPressed(_:))
        galleryAction.setValue(UIImage(systemName: "photo.on.rectangle"), forKey: "image")
        alert.addAction(galleryAction)

        if avatarSelectionCell.isAvatarSet() {
            alert.addAction(UIAlertAction(title: String.localized("delete"), style: .destructive, handler: deleteGroupAvatarPressed(_:)))
        }
        alert.addAction(UIAlertAction(title: String.localized("cancel"), style: .cancel, handler: nil))

        self.present(alert, animated: true, completion: nil)
    }

    private func galleryButtonPressed(_ action: UIAlertAction) {
        mediaPicker?.showGallery(allowCropping: true)
    }

    private func cameraButtonPressed(_ action: UIAlertAction) {
        mediaPicker?.showCamera(allowCropping: true, supportedMediaTypes: .photo)
    }

    private func deleteGroupAvatarPressed(_ action: UIAlertAction) {
        changeGroupImage = nil
        deleteGroupImage = true
        doneButton.isEnabled = true
        avatarSelectionCell.setAvatar(image: nil)
    }

    func onImageSelected(image: UIImage) {
        changeGroupImage = image
        deleteGroupImage = false
        doneButton.isEnabled = true
        avatarSelectionCell.setAvatar(image: changeGroupImage)
    }
}
