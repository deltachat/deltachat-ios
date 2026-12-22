import WidgetKit
import SwiftUI
import DcCore

@available(iOS 17, *)
struct ShortcutsWidget: Widget {
    let kind: String = "DcWidget"

    var body: some WidgetConfiguration {
        AppIntentConfiguration(kind: kind, provider: ShortcutsProvider()) { entry in
            DcShortcutWidgetView(entry: entry).containerBackground(.fill.tertiary, for: .widget)
        }
        .supportedFamilies([.systemSmall, .systemMedium])
        .configurationDisplayName(String.localized("shortcuts_widget_title"))
        .description(String.localized("shortcuts_widget_description"))
    }
}

@available(iOS 17, *)
private struct DcShortcutWidgetView: View {
    var entry: ShortcutsProvider.Entry

    var body: some View {
        if entry.shortcuts.isEmpty {
            Text(String.localized("shortcuts_widget_description"))
        } else {
            let rows = [GridItem(.fixed(56)), GridItem(.fixed(56))]
            LazyHGrid(rows: rows) {
                ForEach(entry.shortcuts) { shortcut in
                    switch shortcut {
                    case let .app(_, _, _, _, _, image):
                        AppShortcutView(url: shortcut.url, image: image)
                    case let .chat(_, _, title, image, color):
                        ChatShortcutView(url: shortcut.url, title: title, image: image, color: color)
                    }
                }
            }
        }
    }
}

private struct AppShortcutView: View {
    let url: URL
    let image: UIImage?

    var body: some View {
        Link(destination: url) {
            if let image {
                Image(uiImage: image)
                    .fullColor()
            } else {
                Color(.systemBackground)
            }
        }
        .frame(width: 56, height: 56)
        .cornerRadius(12)
    }
}

private struct ChatShortcutView: View {
    let url: URL
    let title: String
    let image: UIImage?
    let color: UIColor

    var body: some View {
        Link(destination: url) {
            if let image {
                Image(uiImage: image)
                    .fullColor()
            } else if let colorImage = UIImage(color: color, size: CGSize(width: 56, height: 56)) {
                ZStack {
                    Image(uiImage: colorImage)
                    Text(DcUtils.getInitials(inputName: title))
                        .foregroundStyle(.white)
                        .font(.system(size: 34))
                }
            }
        }
        .frame(width: 56, height: 56)
        .clipShape(Circle())
    }
}

private extension Image {
    @ViewBuilder func fullColor() -> some View {
        if #available(iOS 18, *) {
            self.resizable()
                .widgetAccentedRenderingMode(.fullColor)
        } else {
            self.resizable()
        }
    }
}
