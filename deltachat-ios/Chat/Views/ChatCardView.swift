import SwiftUI
import DcCore

/// Card shown atop of a chat, summarizing the chat and offering first actions
struct ChatCardView: View {
    let dcContext: DcContext
    let chat: DcChat
    let addMembers: () -> Void
    let qrInvite: () -> Void
    let editDescription: () -> Void
    let showProfile: () -> Void

    var body: some View {
        let isGroup = chat.type == DC_CHAT_TYPE_GROUP
        let contact = chat.isMultiUser ? nil : chat.getContactIds(dcContext).first.map { dcContext.getContact(id: $0) }
        let description = (contact?.status ?? dcContext.getChatDescription(chatId: chat.id)).trimmingCharacters(in: .whitespacesAndNewlines)

        VStack(spacing: 12) {
            VStack(spacing: 12) {
                avatar
                VStack(spacing: 4) {
                    Text(chat.name).font(.preferredFont(for: .title3, weight: .bold))
                    Group {
                        if let contact {
                            if let lastSeen = contact.getSubtitle(oldOnly: false) {
                                Text(lastSeen)
                            }
                            Text(sharedChats(contactId: contact.id))
                        } else if isGroup {
                            Text(String.localized("tab_group") + " · " + String.localized("n_members", chat.getContactIds(dcContext).count))
                        } else if chat.isOutBroadcast {
                            Text(String.localized("channel") + " · " + String.localized("n_recipients", chat.getContactIds(dcContext).count))
                        } else {
                            Text(String.localized("channel"))
                        }
                    }
                    .font(.preferredFont(for: .subheadline, weight: .regular))
                    .foregroundColor(.secondary)
                }

                if !description.isEmpty {
                    Text(description)
                        .lineLimit(8)
                        .multilineTextAlignment(.leading) // the text box is centered, its lines are left-aligned
                        .padding(.top, 12)
                }
            }
            .contentShape(Rectangle())
            .onTapGesture(perform: showProfile)
            .accessibilityElement(children: .combine)
            .accessibilityAddTraits(.isButton)
            .accessibilityAction(.default, showProfile)

            if description.isEmpty && chat.canSend && (isGroup || chat.isOutBroadcast) {
                Button(String.localized("chat_card_set_description"), action: editDescription)
                    .buttonStyle(.borderless)
                    .font(.preferredFont(for: .subheadline, weight: .regular))
                    .padding(.top, 12)
            }

            if chat.canSend && (isGroup || chat.isOutBroadcast) {
                Text(String.localized(isGroup ? "chat_card_group_explain" : "chat_card_channel_explain"))
                    .font(.preferredFont(for: .subheadline, weight: .regular))
                    .foregroundColor(.secondary)
                    .padding(.top, 12)
                VStack {
                    if isGroup {
                        Button(action: addMembers) {
                            Label(String.localized("group_add_members"), systemImage: "person.badge.plus").frame(maxWidth: .infinity)
                        }
                    }
                    Button(action: qrInvite) {
                        Label(String.localized("invite_via_link_or_qr_code"), systemImage: "qrcode").frame(maxWidth: .infinity)
                    }
                }
                .fixedSize(horizontal: true, vertical: false) // all buttons as wide as the widest one
            }
        }
        .fixedSize(horizontal: false, vertical: true) // wrap texts instead of truncating them
        .font(.preferredFont(for: .body, weight: .regular)) // same font as the bubbles; SwiftUI's text style fonts have larger line heights
        .multilineTextAlignment(.center)
        .modifier { view in
            if #available(iOS 26.0, *) {
                GlassEffectContainer {
                    view.buttonStyle(.glass)
                }
            } else {
                view.buttonStyle(.bordered)
            }
        }
        .padding()
        .frame(maxWidth: 500)
        .background(Color(DcColors.defaultBackgroundColor).opacity(0.9), in: RoundedRectangle(cornerRadius: 16))
        .padding(.vertical)
        .padding(.horizontal, 40) // same as EmptyStateLabel
        .ignoresSafeArea() // the card scrolls below navigation bar and input bar, their safe area must not shift it
    }

    private var avatar: some View {
        Group {
            if let image = chat.profileImage {
                Image(uiImage: image).resizable().scaledToFill()
            } else {
                Text(DcUtils.getInitials(inputName: chat.name))
                    .font(.largeTitle)
                    .foregroundColor(.white)
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
                    .background(Color(chat.color))
            }
        }
        .frame(width: 80, height: 80)
        .clipShape(Circle())
    }

    private func sharedChats(contactId: Int) -> String {
        let chatlist = dcContext.getChatlist(flags: 0, queryString: nil, queryId: contactId)
        let chatIds = (0..<chatlist.length).map { chatlist.getChatId(index: $0) }.filter { $0 != chat.id }
        guard let first = chatIds.first else { return String.localized("chat_card_no_shared_chats") }
        let name = dcContext.getChat(chatId: first).name
        if chatIds.count == 1 {
            return String.localized("chat_card_shared_chats", name)
        }
        return String.localized("chat_card_shared_chats_and_more", name, chatIds.count - 1)
    }
}
