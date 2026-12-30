import SwiftUI

/// One page: cards stacked in a scroll view. Toggles and labeled rows inside take the card row look.
struct SettingsTab<Content: View>: View {
    @ViewBuilder var content: Content

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 20) { content }
                .padding(.horizontal, 28)
                .padding(.top, 16)
                .padding(.bottom, 24)
                .frame(maxWidth: .infinity, alignment: .leading)
        }
        .labeledContentStyle(SettingsRowStyle())
        .toggleStyle(SettingsToggleStyle())
    }
}

/// A card of rows under a small capitals title, with an optional note below.
struct SettingsGroup<Content: View>: View {
    private let title: LocalizedStringKey?
    private let footer: LocalizedStringKey?
    private let content: Content

    init(_ title: LocalizedStringKey? = nil, footer: LocalizedStringKey? = nil, @ViewBuilder content: () -> Content) {
        self.title = title
        self.footer = footer
        self.content = content()
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            if let title {
                Text(title)
                    .font(.system(size: 11, weight: .semibold))
                    .tracking(0.9)
                    .textCase(.uppercase)
                    .foregroundStyle(.secondary)
                    .padding(.leading, 4)
            }
            // Each row draws its divider below itself: the last one is pushed out and clipped.
            VStack(spacing: 0) { content }
                .padding(.bottom, -1)
                .background(Color.primary.opacity(0.04))
                .clipShape(RoundedRectangle(cornerRadius: 10))
                .overlay(RoundedRectangle(cornerRadius: 10).strokeBorder(Color.primary.opacity(0.1)))
            if let footer {
                Text(footer)
                    .font(.system(size: 11.5))
                    .foregroundStyle(.secondary)
                    .fixedSize(horizontal: false, vertical: true)
                    .padding(.leading, 4)
            }
        }
    }
}

/// A label, an optional hint under it, and the control on the right.
struct SettingsRow<Control: View>: View {
    private let label: Text
    private let hint: Text?
    private let control: Control

    init(_ label: Text, hint: Text? = nil, @ViewBuilder control: () -> Control) {
        self.label = label
        self.hint = hint
        self.control = control()
    }

    init(_ label: LocalizedStringKey, hint: LocalizedStringKey? = nil, @ViewBuilder control: () -> Control) {
        self.init(Text(label), hint: hint.map { Text($0) }, control: control)
    }

    var body: some View {
        HStack(spacing: 14) {
            VStack(alignment: .leading, spacing: 2) {
                label.font(.system(size: 13))
                if let hint {
                    hint.font(.system(size: 11.5)).foregroundStyle(.secondary).fixedSize(horizontal: false, vertical: true)
                }
            }
            Spacer(minLength: 8)
            control.layoutPriority(1)
        }
        .settingsRow()
    }
}

extension View {
    /// The padding and divider of a card row, for content that is not a `SettingsRow`.
    func settingsRow() -> some View {
        padding(.horizontal, 14)
            .padding(.vertical, 8)
            .frame(maxWidth: .infinity, minHeight: 44, alignment: .leading)
            .overlay(alignment: .bottom) { Divider() }
    }
}

/// `LabeledContent` as a card row, so the controls shared with the setup assistant fit in.
private struct SettingsRowStyle: LabeledContentStyle {
    func makeBody(configuration: Configuration) -> some View {
        HStack(spacing: 14) {
            configuration.label.font(.system(size: 13))
            Spacer(minLength: 8)
            configuration.content
        }
        .settingsRow()
    }
}

/// A toggle as a card row: the label on the left, an accent switch on the right.
private struct SettingsToggleStyle: ToggleStyle {
    func makeBody(configuration: Configuration) -> some View {
        HStack(spacing: 14) {
            configuration.label.font(.system(size: 13))
            Spacer(minLength: 8)
            AccentSwitch(isOn: configuration.$isOn) { configuration.label }
        }
        .settingsRow()
    }
}

/// One choice of an `OutlinedMenu`, with a checkmark on the current one.
struct MenuChoice: View {
    let title: String
    let selected: Bool
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            if selected {
                Label(title, systemImage: "checkmark")
            } else {
                Text(verbatim: title)
            }
        }
    }
}

/// A menu drawn as an outlined box with its current value, instead of the system pop-up button.
/// Its items are `MenuChoice` buttons: a `Picker` in there would take the page's row styles.
struct OutlinedMenu<Items: View, Value: View>: View {
    let title: LocalizedStringKey
    @ViewBuilder var items: Items
    @ViewBuilder var value: Value

    var body: some View {
        Menu {
            items
        } label: {
            HStack(spacing: 7) {
                value.font(.system(size: 12.5)).lineLimit(1)
                Image(systemName: "chevron.up.chevron.down").font(.system(size: 9, weight: .semibold)).foregroundStyle(.secondary)
            }
            .padding(.horizontal, 10)
            .frame(minHeight: 28)
            .overlay(RoundedRectangle(cornerRadius: 7).strokeBorder(Color.primary.opacity(0.2)))
            .contentShape(Rectangle())
        }
        .menuStyle(.button)
        .buttonStyle(.plain)
        .menuIndicator(.hidden)
        .fixedSize()
        .accessibilityLabel(Text(title))
    }
}

/// The switch alone, in the accent color; its label is kept for VoiceOver.
struct AccentSwitch<Label: View>: View {
    @Binding var isOn: Bool
    @ViewBuilder var label: Label

    var body: some View {
        Toggle(isOn: $isOn) { label }
            .labelsHidden()
            .toggleStyle(.switch)
            .tint(Theme.accent)
    }
}
