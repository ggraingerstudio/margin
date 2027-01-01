import MarginDesign
import SwiftUI

/// A group on Settings: a small label, then its rows on one card (Figma H3.1 52:7985). Put a
/// `RowDivider` between rows.
struct SettingsGroup<Content: View>: View {
    let title: String
    /// What search looks through besides the title: its rows' names and other words for them.
    var searches: [String] = []
    @ViewBuilder let content: Content
    @Environment(\.settingsFilter) private var filter

    var body: some View {
        if filter.matches([title] + searches) {
            card.environment(\.settingsFilter, SettingsFilter(query: filter.query, showsAll: filter.matches([title])))
        }
    }

    private var card: some View {
        VStack(alignment: .leading, spacing: 8) {
            Text(title.uppercased())
                .marginText(.monoLabel)
                .foregroundStyle(Color.Margin.textMuted)
                .padding(.leading, 8)
                .accessibilityAddTraits(.isHeader)
            VStack(spacing: 0) { content }
                .background(Color.Margin.bgPanel, in: RoundedRectangle(cornerRadius: NotchMetrics.cardRadius))
        }
    }
}

/// The line between two rows of a group.
struct RowDivider: View {
    @Environment(\.settingsFilter) private var filter

    var body: some View {
        // While searching, the rows left are too few to need lines between them.
        if !filter.isActive || filter.showsAll {
            line
        }
    }

    private var line: some View {
        Rectangle()
            .fill(Color.Margin.borderRule)
            .frame(height: 1)
            .padding(.leading, 12)
    }
}

/// A sentence on what an option does, and a picture of it when one helps.
struct OptionTip {
    var detail: String
    var preview: TipPreview?
}

extension View {
    @ViewBuilder
    func optionTip(title: String, _ tip: OptionTip?) -> some View {
        if let tip {
            self.tip(title, detail: tip.detail, preview: tip.preview)
        } else {
            self
        }
    }
}

/// One row: what it is on the left, its control on the right.
struct SettingsRow<Trailing: View>: View {
    let title: String
    var detail: String?
    /// Other words search finds it by.
    var also: [String] = []
    /// Explains the setting when the pointer rests on its name.
    var tip: OptionTip?
    @ViewBuilder let trailing: Trailing
    @Environment(\.settingsFilter) private var filter

    var body: some View {
        if filter.shows([title, detail ?? ""] + also) {
            row
        }
    }

    private var row: some View {
        HStack(spacing: 12) {
            VStack(alignment: .leading, spacing: 3) {
                Text(title)
                    .marginText(.body)
                    .foregroundStyle(Color.Margin.textPrimary)
                    .optionTip(title: title, tip)
                if let detail {
                    Text(detail)
                        .marginText(.small)
                        .foregroundStyle(Color.Margin.textMuted)
                        .fixedSize(horizontal: false, vertical: true)
                }
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            // The name and detail read as one; the controls stay their own, so a row with two
            // buttons or a set of choices keeps each one reachable.
            .accessibilityElement(children: .combine)
            trailing
        }
        .padding(.horizontal, 12)
        .frame(minHeight: detail == nil ? 44 : 54)
        .accessibilityElement(children: .contain)
    }
}

/// On or off, in the accent (Figma: the yellow switch).
struct MarginSwitch: View {
    @Binding var isOn: Bool
    var label: String
    var target: KeyTarget
    @Environment(\.marginPalette) private var palette
    @Environment(\.isEnabled) private var isEnabled

    var body: some View {
        Button { isOn.toggle() } label: {
            Capsule()
                .fill(isOn ? palette.accentColor : Color.Margin.stateHover)
                .frame(width: 30, height: 18)
                .overlay(alignment: isOn ? .trailing : .leading) {
                    Circle()
                        .fill(isOn ? Color.Margin.bgInk : Color.Margin.textMuted)
                        .frame(width: 12, height: 12)
                        .padding(3)
                }
                .animation(Motion.hover, value: isOn)
                .opacity(isEnabled ? 1 : 0.4)
        }
        .buttonStyle(.plain)
        .accessibilityLabel(label)
        .accessibilityValue(isOn ? "On" : "Off")
        .accessibilityAddTraits(.isToggle)
        .keyTarget(target, radius: 9) { isOn.toggle() }
    }
}

/// Two or three choices side by side; the picked one is white (Figma: Dot style, Show on).
struct SegmentedChoice<Value: Hashable>: View {
    let options: [(Value, String)]
    @Binding var selection: Value
    var name: String
    /// What each option does, shown when the pointer rests on it.
    var tip: ((Value) -> OptionTip?)?
    /// Equal parts across the whole width, for a control on its own line.
    var fills = false
    @Environment(\.isEnabled) private var isEnabled

    var body: some View {
        HStack(spacing: 2) {
            ForEach(options, id: \.0) { value, title in
                let isPicked = value == selection
                Button { selection = value } label: {
                    Text(title)
                        .marginText(isPicked ? .pillStrong : .pill)
                        .foregroundStyle(isPicked ? Color.Margin.bgInk : Color.Margin.textMuted)
                        .padding(.horizontal, 10)
                        .frame(maxWidth: fills ? .infinity : nil)
                        .frame(height: 24)
                        .background(
                            isPicked ? Color.Margin.textPrimary : .clear,
                            in: RoundedRectangle(cornerRadius: 6)
                        )
                        .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .optionTip(title: title, tip?(value))
                .accessibilityAddTraits(isPicked ? .isSelected : [])
                .keyTarget(.setting("\(name).\(title)"), radius: 6) { selection = value }
            }
        }
        .padding(2)
        .background(Color.Margin.bgRaised, in: RoundedRectangle(cornerRadius: 8))
        .opacity(isEnabled ? 1 : 0.4)
        // To VoiceOver, a native set of radio buttons.
        .accessibilityRepresentation {
            Picker(name, selection: $selection) {
                ForEach(options, id: \.0) { value, title in
                    Text(title).tag(value)
                }
            }
            .pickerStyle(.radioGroup)
        }
    }
}

/// A small flat button for a row: "Check for updates", "Connect", "Reset all".
struct SettingsButton: View {
    let title: String
    let target: KeyTarget
    /// It opens something outside Margin: a web page, or another app.
    var leavesApp = false
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            HStack(spacing: 5) {
                Text(title)
                if leavesApp {
                    Image(systemName: "arrow.up.right")
                        .font(.system(size: 9, weight: .semibold))
                        .foregroundStyle(Color.Margin.textMuted)
                }
            }
            .lineLimit(1)
        }
        .buttonStyle(.margin(.secondary))
        .fixedSize()
        .keyTarget(target, action: action)
        .accessibilityHint(leavesApp ? "Opens outside Margin" : "")
    }
}

/// A round swatch per accent color; the picked one has a ring.
struct AccentSwatches: View {
    @Binding var selection: MarginAccent
    var isColorless: Bool

    var body: some View {
        HStack(spacing: 8) {
            ForEach(MarginAccent.allCases) { accent in
                let isPicked = accent == selection
                Button { selection = accent } label: {
                    Circle()
                        .fill(MarginPalette(accent: accent).accentColor)
                        .frame(width: 16, height: 16)
                        .padding(3)
                        .overlay(Circle().strokeBorder(isPicked ? Color.Margin.textPrimary : .clear, lineWidth: 1.5))
                        .saturation(isColorless ? 0 : 1)
                }
                .buttonStyle(.plain)
                .tip(accent.title)
                .accessibilityLabel(accent.title)
                .accessibilityAddTraits(isPicked ? .isSelected : [])
                .keyTarget(.setting("accent.\(accent.rawValue)"), radius: 11) { selection = accent }
            }
        }
        .accessibilityElement(children: .contain)
        .accessibilityLabel("Accent")
    }
}
