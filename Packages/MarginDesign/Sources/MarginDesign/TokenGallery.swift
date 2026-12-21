import SwiftUI

/// Every token and button state on one dark canvas, laid out like the Figma Foundations and
/// Components pages so the two can be compared side by side. Open the preview in Xcode.
public struct TokenGallery: View {
    public init() {}

    public var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 40) {
                header
                colors
                type
                buttons
                keycaps
            }
            .padding(48)
            .frame(maxWidth: .infinity, alignment: .leading)
        }
        .background(Color.Margin.bgInk)
    }

    private var header: some View {
        VStack(alignment: .leading, spacing: 8) {
            Text("Foundations").marginText(.display).foregroundStyle(Color.Margin.textPrimary)
            Text("Dark first. Grayscale everywhere, one highlighter accent, red pen only for overdue.")
                .marginText(.body)
                .foregroundStyle(Color.Margin.textMuted)
        }
    }

    private var colors: some View {
        section("Color") {
            LazyVGrid(
                columns: [GridItem(.adaptive(minimum: 148, maximum: 148), spacing: 12)],
                alignment: .leading,
                spacing: 20
            ) {
                ForEach(ColorToken.allCases, id: \.self) { token in
                    VStack(alignment: .leading, spacing: 6) {
                        RoundedRectangle(cornerRadius: Size.radiusMd)
                            .fill(token.color)
                            .overlay {
                                RoundedRectangle(cornerRadius: Size.radiusMd)
                                    .strokeBorder(Color.Margin.borderRule)
                            }
                            .frame(width: 148, height: 80)
                        Text(token.rawValue).marginText(.body).foregroundStyle(Color.Margin.textPrimary)
                        Text(token.hexString).marginText(.monoLabel).foregroundStyle(Color.Margin.textDim)
                    }
                }
            }
        }
    }

    private var type: some View {
        section("Type — Funnel Display + Funnel Sans + Sometype Mono") {
            VStack(alignment: .leading, spacing: 20) {
                typeRow("Display", .display, "margin")
                typeRow("Title", .title, "Release v0.3")
                typeRow("Heading", .heading, "Distribute")
                typeRow("Body/Strong", .bodyStrong, "Windows installer")
                typeRow("Body", .body, "Update the ticket after standup")
                typeRow("Small", .small, "5 of 9 done · due fri")
                typeRow("Mono/ID", .monoID, "MRG-48 · ⌥SPACE")
                typeRow("Mono/Label", .monoLabel, "TODAY")
                typeRow("Pill", .pill, "Lists")
                typeRow("Pill/Strong", .pillStrong, "Lists")
            }
        }
    }

    private var buttons: some View {
        section("Buttons — Default / Hover / Pressed") {
            VStack(alignment: .leading, spacing: 24) {
                buttonRow("Button / Icon", .icon) { Image(systemName: "magnifyingglass").font(.system(size: 12)) }
                buttonRow("Button / Primary", .primary) {
                    HStack(spacing: 6) {
                        Image(systemName: "plus").font(.system(size: 12, weight: .semibold))
                        Text("New list")
                    }
                }
                buttonRow("Nav Pill · Panel", .navPill(context: .panel, selected: false)) { Text("Lists") }
                buttonRow("Nav Pill · Panel · Selected", .navPill(context: .panel, selected: true)) { Text("Lists") }
                buttonRow("Nav Pill · Float", .navPill(context: .float, selected: false)) { Text("Lists") }
                buttonRow("Logo · Panel", .logo(context: .panel, selected: false)) { logoPlaceholder }
                buttonRow("Logo · Panel · Selected", .logo(context: .panel, selected: true)) { logoPlaceholder }
                buttonRow("Logo · Float", .logo(context: .float, selected: false)) { logoPlaceholder }
                Text("Icons and the logo glyph are SF Symbol stand-ins until the Figma assets land (GGS-88).")
                    .marginText(.small)
                    .foregroundStyle(Color.Margin.textDim)
            }
        }
    }

    private var keycaps: some View {
        section("Keycaps (system font)") {
            HStack(spacing: 6) {
                ForEach(["⌥", "Space", "⌘", "↵", "⇧", "/"], id: \.self) { Keycap($0) }
            }
        }
    }

    private var logoPlaceholder: some View {
        Image(systemName: "line.diagonal").font(.system(size: 18, weight: .bold))
    }

    private func section(_ title: String, @ViewBuilder content: () -> some View) -> some View {
        VStack(alignment: .leading, spacing: 16) {
            Text(title.uppercased()).marginText(.monoLabel).foregroundStyle(Color.Margin.textMuted)
            content()
        }
    }

    private func typeRow(_ name: String, _ style: MarginTextStyle, _ sample: String) -> some View {
        HStack(alignment: .firstTextBaseline, spacing: 24) {
            Text(name).marginText(.monoLabel).foregroundStyle(Color.Margin.textDim).frame(
                width: 160,
                alignment: .leading
            )
            Text(sample).marginText(style).foregroundStyle(Color.Margin.textPrimary)
        }
    }

    private func buttonRow(
        _ name: String,
        _ kind: MarginButtonKind,
        @ViewBuilder label: @escaping () -> some View
    ) -> some View {
        HStack(spacing: 24) {
            Text(name).marginText(.monoLabel).foregroundStyle(Color.Margin.textDim).frame(
                width: 200,
                alignment: .leading
            )
            ForEach(InteractionState.allCases, id: \.self) { state in
                MarginButtonChrome(kind: kind, state: state, label: label)
            }
            Button(action: {}, label: label).buttonStyle(.margin(kind)).help("Live: hover and press me")
        }
    }
}

struct TokenGallery_Previews: PreviewProvider {
    static var previews: some View {
        TokenGallery()
            .frame(width: 1000, height: 1200)
            .preferredColorScheme(.dark)
    }
}
