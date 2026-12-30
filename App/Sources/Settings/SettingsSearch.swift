import MarginDesign
import SwiftUI

/// What's typed in Settings' search, and whether the group showing matched it whole.
struct SettingsFilter: Equatable {
    var query = ""
    /// The group's title or words matched, so every row in it shows.
    var showsAll = false

    var isActive: Bool {
        !query.trimmingCharacters(in: .whitespaces).isEmpty
    }

    /// Every word typed appears somewhere in `texts`, ignoring case and accents.
    func matches(_ texts: [String]) -> Bool {
        guard isActive else { return true }
        let haystack = texts.joined(separator: " ")
        return query.split(whereSeparator: \.isWhitespace).allSatisfy {
            haystack.range(of: $0, options: [.caseInsensitive, .diacriticInsensitive]) != nil
        }
    }

    /// A row shows when nothing's typed, its group matched, or it matches itself.
    func shows(_ texts: [String]) -> Bool {
        !isActive || showsAll || matches(texts)
    }
}

extension EnvironmentValues {
    @Entry var settingsFilter: SettingsFilter = .init()
}

/// "Search settings" at the top of the page.
struct SettingsSearchField: View {
    @Binding var query: String
    @Environment(\.marginPalette) private var palette
    @FocusState private var isFocused: Bool

    var body: some View {
        HStack(spacing: 10) {
            Image(decorative: "icon-search")
                .foregroundStyle(Color.Margin.textMuted)
            TextField(
                "Search settings",
                text: $query,
                prompt: Text("Search settings").foregroundStyle(Color.Margin.textDim)
            )
            .textFieldStyle(.plain)
            .marginText(.body)
            .foregroundStyle(Color.Margin.textPrimary)
            .tint(palette.accentColor)
            .focused($isFocused)
            .accessibilityLabel("Search settings")
            if !query.isEmpty {
                Button { query = "" } label: { Image(systemName: "xmark.circle.fill") }
                    .buttonStyle(.plain)
                    .foregroundStyle(Color.Margin.textMuted)
                    .accessibilityLabel("Clear search")
            }
        }
        .padding(.horizontal, 12)
        .frame(height: 36)
        .background(Color.Margin.bgPanel, in: RoundedRectangle(cornerRadius: 10))
        .overlay {
            RoundedRectangle(cornerRadius: 10)
                .strokeBorder(isFocused ? palette.accentColor : Color.Margin.borderRule, lineWidth: 1)
        }
        .keyTarget(.setting("search"), radius: 10) { isFocused = true }
    }
}
