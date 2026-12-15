import UIKit

class InstantOnboardingView: UIView {

    let imageButton: UIButton

    let nameTextField: UITextField
    let hintLabel: UILabel
    private let hintLabelWrapper: UIView
    let privacyButton: UIButton
    private let privacyButtonWrapper: UIView
    let agreeButton: UIButton
    let scanQrButton: UIButton

    private let contentStackView: UIStackView
    private(set) var contentScrollView: UIScrollView

    init(avatarImage: UIImage?, name: String?) {

        imageButton = UIButton()
        imageButton.translatesAutoresizingMaskIntoConstraints = false
        if let avatarImage {
            imageButton.setImage(avatarImage, for: .normal)
        } else {
            imageButton.setImage(UIImage(named: "camera"), for: .normal)
        }
        imageButton.backgroundColor = .lightGray
        imageButton.layer.masksToBounds = true
        imageButton.layer.cornerRadius = 50
        imageButton.contentVerticalAlignment = .fill
        imageButton.contentHorizontalAlignment = .fill

        nameTextField = UITextField()
        nameTextField.text = name
        nameTextField.textAlignment = .center
        nameTextField.translatesAutoresizingMaskIntoConstraints = false
        nameTextField.borderStyle = .roundedRect

        hintLabel = UILabel()
        hintLabel.translatesAutoresizingMaskIntoConstraints = false
        hintLabel.numberOfLines = 0
        hintLabel.font = UIFont.preferredFont(forTextStyle: .subheadline)

        hintLabelWrapper = UIView()
        hintLabelWrapper.translatesAutoresizingMaskIntoConstraints = false
        hintLabelWrapper.addSubview(hintLabel)

        agreeButton = UIButton()
        agreeButton.setTitle(String.localized("instant_onboarding_create"), for: .normal)
        agreeButton.translatesAutoresizingMaskIntoConstraints = false
        agreeButton.primaryCapsule()

        privacyButton = UIButton(type: .system)
        privacyButton.setTitle(String.localized("privacy_policy").markAsExternal(), for: .normal)
        privacyButton.translatesAutoresizingMaskIntoConstraints = false
        privacyButtonWrapper = UIView()
        privacyButtonWrapper.translatesAutoresizingMaskIntoConstraints = false
        privacyButtonWrapper.addSubview(privacyButton)

        scanQrButton = UIButton(type: .system)
        scanQrButton.setTitle(String.localized("scan_invitation_code"), for: .normal)
        scanQrButton.translatesAutoresizingMaskIntoConstraints = false
        scanQrButton.secondaryCapsule()

        contentStackView = UIStackView(arrangedSubviews: [imageButton, nameTextField, hintLabelWrapper, privacyButtonWrapper, agreeButton, scanQrButton])
        contentStackView.translatesAutoresizingMaskIntoConstraints = false
        contentStackView.axis = .vertical
        contentStackView.alignment = .center
        contentStackView.distribution = .fill
        contentStackView.setCustomSpacing(16, after: imageButton)
        contentStackView.setCustomSpacing(16, after: nameTextField)
        contentStackView.setCustomSpacing(16, after: hintLabelWrapper)
        contentStackView.setCustomSpacing(32, after: privacyButtonWrapper)
        contentStackView.setCustomSpacing(16, after: agreeButton)

        contentScrollView = UIScrollView()
        contentScrollView.translatesAutoresizingMaskIntoConstraints = false
        contentScrollView.addSubview(contentStackView)
        contentScrollView.keyboardDismissMode = .onDrag
        contentScrollView.alwaysBounceVertical = true

        super.init(frame: .zero)

        backgroundColor = .systemBackground
        nameTextField.backgroundColor = .secondarySystemBackground

        addSubview(contentScrollView)

        setupConstraints()
        validateTextfield(text: nameTextField.text)
    }

    required init?(coder: NSCoder) { fatalError("init(coder:) has not been implemented") }

    private func setupConstraints() {
        let constraints = [
            contentScrollView.topAnchor.constraint(equalTo: safeAreaLayoutGuide.topAnchor),
            contentScrollView.leadingAnchor.constraint(equalTo: safeAreaLayoutGuide.leadingAnchor),
            safeAreaLayoutGuide.trailingAnchor.constraint(equalTo: contentScrollView.trailingAnchor),
            safeAreaLayoutGuide.bottomAnchor.constraint(equalTo: contentScrollView.bottomAnchor),

            contentStackView.topAnchor.constraint(equalTo: contentScrollView.topAnchor, constant: 16),
            contentStackView.leadingAnchor.constraint(equalTo: contentScrollView.leadingAnchor, constant: 16),
            contentScrollView.trailingAnchor.constraint(equalTo: contentStackView.trailingAnchor, constant: 16),
            contentScrollView.bottomAnchor.constraint(greaterThanOrEqualTo: contentStackView.bottomAnchor),

            contentStackView.widthAnchor.constraint(equalTo: contentScrollView.widthAnchor, constant: -32),
            contentStackView.heightAnchor.constraint(lessThanOrEqualTo: contentScrollView.heightAnchor),
            nameTextField.widthAnchor.constraint(equalTo: contentStackView.widthAnchor),

            imageButton.widthAnchor.constraint(equalToConstant: 100),
            imageButton.heightAnchor.constraint(equalToConstant: 100),

            privacyButtonWrapper.widthAnchor.constraint(equalTo: contentStackView.widthAnchor),
            privacyButton.topAnchor.constraint(equalTo: privacyButtonWrapper.topAnchor),
            privacyButton.leadingAnchor.constraint(equalTo: privacyButtonWrapper.leadingAnchor),
            privacyButtonWrapper.trailingAnchor.constraint(greaterThanOrEqualTo: privacyButton.trailingAnchor),
            privacyButtonWrapper.bottomAnchor.constraint(equalTo: privacyButton.bottomAnchor),

            hintLabelWrapper.widthAnchor.constraint(equalTo: contentStackView.widthAnchor),
            hintLabel.topAnchor.constraint(equalTo: hintLabelWrapper.topAnchor),
            hintLabel.leadingAnchor.constraint(equalTo: hintLabelWrapper.leadingAnchor),
            hintLabelWrapper.trailingAnchor.constraint(greaterThanOrEqualTo: hintLabel.trailingAnchor),
            hintLabelWrapper.bottomAnchor.constraint(equalTo: hintLabel.bottomAnchor),

            scanQrButton.widthAnchor.constraint(greaterThanOrEqualTo: agreeButton.widthAnchor)
        ]

        NSLayoutConstraint.activate(constraints)
    }

    func validateTextfield(text: String?) {
        agreeButton.isEnabled = text?.isEmpty == false

        // dim to not let it look like the primary button if "Agree" is disabled on entering the dialog
        scanQrButton.alpha = text?.isEmpty == false ? 1 : 0.3
    }
}
