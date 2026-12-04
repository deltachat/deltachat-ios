import DcCore
import SDWebImageSwiftUI
import SwiftUI

var isLiquidGlassEnabled: Bool = if #available(iOS 26.0, *) { true } else { false }

/// Layout the chat sets on the input bar from outside.
final class InputBarLayout: ObservableObject {
    /// How far the button row moves down into the bottom safe area.
    @Published var bottomOffset: CGFloat = 0
}

// TODO: For animations and transitions we need to either rethink the intrinsicContentSize or embed this inside a SwiftUI view (aka rewrite chatviewcontroller to use SwiftUI)
struct InputBarView: View {
    @StateObject var draft: DraftModel
    @FocusState private var textEditorFocus: Bool
    @State private var imageViewId = UUID()
    weak var chatViewController: ChatViewController?
    var updateIntrinsicContentSize: () -> Void
    @ObservedObject var layout: InputBarLayout

    /// The space around the bar's content.
    static let padding: CGFloat = 10

    static var buttonSize: CGFloat {
        isLiquidGlassEnabled ? 42 : 36
    }

    var buttonSize: CGFloat {
        Self.buttonSize
    }

    /// This interactivity causes Menu buttons to not be tappable on iOS 27 (#3299).
    /// We should check back later to see if this iOS bug is fixed and enable it again.
    private let glassEffectInteractivityOnInputField = if #available(iOS 27, *) { false } else { true }

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            if let msg = draft.sendEditRequestForMsg ?? draft.quoteMessage {
                HStack {
                    QuoteViewSwiftUI(
                        msg: msg,
                        isEditing: draft.sendEditRequestForMsg != nil,
                        dcContext: draft.dcContext
                    ).padding(.horizontal, 10)
                    Button(action: {
                        if draft.sendEditRequestForMsg != nil {
                            draft.clear()
                        } else {
                            draft.setQuote(quotedMsg: nil)
                        }
                    }, label: {
                        Label(String.localized("cancel"), systemImage: "xmark")
                            .padding(4)
                    }).layoutPriority(-1).labelStyle(.iconOnly)
                }.modifier { glassEffect(view: $0, interactive: false) }
            }
            if draft.attachment != nil {
                HStack {
                    attachmentPreview
                    Spacer()
                    Button(action: draft.clearAttachment, label: {
                        Label(String.localized("cancel"), systemImage: "xmark")
                            .padding(4)
                    }).layoutPriority(-1).labelStyle(.iconOnly)
                }
                .onTapGesture {
                    chatViewController?.onAttachmentTapped()
                }
                .modifier { glassEffect(view: $0, interactive: false) }
            }
            HStack(alignment: .bottom, spacing: 6) {
                if draft.sendEditRequestForMsg == nil {
                    UncachedMenu(content: { clipperMenu }, label: {
                        Image("ic_attach_file_36pt", label: Text(String.localized("menu_add_attachment")))
                            .renderingMode(.template)
                            .resizable()
                            .scaledToFit()
                            .padding(2)
                    })
                    .frame(height: buttonSize)
                    // This fixes the attach button being hidden sometimes on iOS 15
                    .fixedSize(horizontal: true, vertical: false)
                }
                VStack {
                    InputBarTextView(
                        text: $draft.text,
                        imagePasteDelegate: chatViewController,
                        textContainerInset: UIEdgeInsets(top: 4, left: 12, bottom: 4, right: 12),
                        maxHeight: 150
                    )
                    .focused($textEditorFocus)
                    .background(alignment: .leading) {
                        if draft.text.isEmpty && !textEditorFocus {
                            Text(String.localized("chat_input_placeholder"))
                                .foregroundColor(Color(uiColor: DcColors.placeholderColor))
                                .accessibilityHidden(true)
                                .padding(.horizontal, 12)
                        }
                    }
                    .modifier { glassEffect(view: $0, padding: 0, minHeight: buttonSize, interactive: glassEffectInteractivityOnInputField) }
                    .accessibilityLabel(String.localized("write_message_desktop"))
                }.frame(maxHeight: .infinity)
                if !draft.canSend() && draft.sendEditRequestForMsg == nil {
                    Button(action: {
                        chatViewController?.showVoiceMessageRecorder()
                    }, label: {
                        // Color.clear takes up all available space unlike system image
                        Color.clear.overlay {
                            Image(systemName: "mic")
                                .renderingMode(.template)
                                .resizable()
                                .scaledToFit()
                                .accessibilityLabel(String.localized("voice_message"))
                                .padding(5)
                        }
                    }).frame(width: buttonSize, height: buttonSize)
                } else {
                    Button(action: {
                        if draft.send() {
                            chatViewController?.showSentMessage()
                        }
                    }, label: {
                        Image("paper_plane", label: Text(String.localized("menu_send")))
                            .renderingMode(.template)
                            .resizable()
                            .scaledToFit()
                            .padding(2)
                    })
                    .modifier { view in
                        if #available(iOS 26.0, *) {
                            view.buttonStyle(.glassProminent)
                        } else {
                            view
                        }
                    }
                    .frame(height: buttonSize)
                    .disabled(!draft.canSend())
                }
            }
        }
        .padding(.horizontal, Self.padding)
        .padding(.top, Self.padding)
        .padding(.bottom, Self.padding - layout.bottomOffset)
        .onChange(of: draft.text, perform: _updateIntrinsicContentSize)
        .onChange(of: layout.bottomOffset, perform: _updateIntrinsicContentSize)
        .onChange(of: draft.quoteMessage?.id, perform: _updateIntrinsicContentSize)
        .onChange(of: draft.attachment, perform: _updateIntrinsicContentSize)
        .onChange(of: draft.isFieldFocused) {
            if textEditorFocus != $0 {
                textEditorFocus = $0
            }
        }
        .onChange(of: textEditorFocus) {
            if draft.isFieldFocused != $0 {
                draft.isFieldFocused = $0
            }
        }
        .onAppear {
            textEditorFocus = draft.isFieldFocused
            _updateIntrinsicContentSize(())
        }
        .onWillDisappear {
            if textEditorFocus {
                // iOS 26 doesn't correctly give back the first responder inside a SwiftUI
                // view so we just resign it before another view is shown over this.
                // It is not enough to just do `textEditorFocus = false`.
                UIResponder.currentFirstResponder?.resignFirstResponder()
            }
        }
        .modifier { view in
            if #available(iOS 26.0, *) {
                GlassEffectContainer(spacing: 8) {
                    view.buttonBorderShape(.circle)
                        .buttonStyle(.glass)
                }
            } else {
                view.background(Material.bar, ignoresSafeAreaEdges: .bottom)
                    .overlay(alignment: .top, content: Divider.init)
                    .padding(.top, 8)
            }
        }
        .fixedSize(horizontal: false, vertical: true)
    }

    @ViewBuilder var attachmentPreview: some View {
        switch draft.viewType {
        case DC_MSG_IMAGE, DC_MSG_GIF:
            WebImage(url: draft.draftMsg?.fileURL)
                .placeholder { ProgressView().padding() }
                .resizable()
                .scaledToFit()
                .frame(height: 100)
                .clipShape(RoundedRectangle(cornerRadius: buttonSize / 3, style: .continuous))
                .id(imageViewId)
                .onReceive(draft.$draftMsg) { _ in
                    // on draft change we reload the image view because the cache might've
                    // been cleared by DraftModel.reloadAttachmentPreview
                    imageViewId = UUID()
                }
        case DC_MSG_VIDEO:
            let thumbnail = DcUtils.generateThumbnailFromVideo(url: draft.draftMsg?.fileURL)
            let fallback = UIImage(named: "ic_attach_file_36pt")?.maskWithColor(color: DcColors.grayTextColor)
            Image(uiImage: thumbnail ?? fallback ?? UIImage())
                .resizable()
                .scaledToFit()
                .frame(height: 100)
                .clipShape(RoundedRectangle(cornerRadius: buttonSize / 3, style: .continuous))
        case DC_MSG_FILE, DC_MSG_WEBXDC:
            if let msg = draft.draftMsg {
                FileViewRepresentable(message: msg, webxdcSummary: String.localized("webxdc_draft_hint"))
                    .frame(minHeight: 50, maxHeight: 75)
            }
        case DC_MSG_VCARD:
            if let msg = draft.draftMsg {
                ContactCardViewRepresentable(message: msg, dcContext: draft.dcContext)
                    .frame(height: 50)
            }
        default:
            EmptyView()
        }
    }

    @ViewBuilder var clipperMenu: some View {
        Button(String.localized("camera"), systemImage: "camera") {
            chatViewController?.showCameraViewController()
        }
        Button(String.localized("gallery"), systemImage: "photo.on.rectangle") {
            chatViewController?.showPhotoVideoLibrary()
        }
        Divider()
        Button(String.localized("file"), systemImage: "doc") {
            chatViewController?.showFilesLibrary()
        }
        if chatViewController?.dcChat.isOutBroadcast == false {
            Button(String.localized("webxdc_app"), systemImage: "apps.iphone") {
                chatViewController?.showAppPicker()
            }
        }
        if UserDefaults.standard.bool(forKey: "location_streaming") {
            let isLocationStreaming = chatViewController?.isLocationStreaming ?? false
            Button(
                String.localized(isLocationStreaming ? "stop_sharing_location" : "location"),
                systemImage: isLocationStreaming ? "location.slash" : "location"
            ) {
                chatViewController?.locationStreamingButtonPressed()
            }
        }
        Button(String.localized("contact"), systemImage: "person.crop.circle") {
            chatViewController?.showContactList()
        }
    }

    @ViewBuilder func glassEffect<V: View>(view: V, padding: CGFloat = 8, minHeight: CGFloat? = nil, interactive: Bool) -> some View {
        if #available(iOS 26.0, *) {
            view.padding(padding)
                .frame(minHeight: minHeight, alignment: .center)
                .glassEffect(.regular.interactive(interactive), in: .rect(cornerRadius: buttonSize / 2, style: .continuous))
        } else {
            view
        }
    }

    private func _updateIntrinsicContentSize(_: Any) {
        if Thread.isMainThread {
            updateIntrinsicContentSize()
            // Queue another update for after layout settles
            DispatchQueue.main.async(execute: updateIntrinsicContentSize)
        } else {
            DispatchQueue.main.async(execute: updateIntrinsicContentSize)
        }
    }
}
