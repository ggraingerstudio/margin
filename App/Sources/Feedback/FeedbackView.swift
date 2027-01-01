import AppKit
import MarginDesign
import MarginKit
import SwiftUI

/// Settings → Send feedback (Figma: Send feedback UI, F2 416:58229 and F3 416:58499). The page
/// shows everything that will be sent.
struct FeedbackView: View {
    @Bindable var model: FeedbackModel
    let onBack: () -> Void
    @State private var showsPicture = false
    @FocusState private var focus: Field?
    @Environment(\.marginPalette) private var palette

    private enum Field {
        case message
        case email
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            HStack(spacing: 10) {
                Button(action: onBack) { Image(systemName: "chevron.left") }
                    .buttonStyle(.margin(.icon))
                    .accessibilityLabel("Back")
                    .keyTarget(.back, action: onBack)
                PageTitle(title: "Send feedback", detail: "Private, straight to the person who builds Margin")
            }
            SegmentedChoice(
                options: [(.bug, "Bug"), (.idea, "Idea"), (.question, "Question")],
                selection: $model.kind,
                name: "Kind of feedback",
                fills: true
            )
            message
            VStack(spacing: 0) {
                screenshot
                RowDivider()
                email
            }
            .background(Color.Margin.bgPanel, in: RoundedRectangle(cornerRadius: NotchMetrics.cardRadius))
            SettingsGroup(title: "Sent with it") {
                SettingsRow(title: model.app, detail: "\(model.system) · \(model.device)") {}
                RowDivider()
                SettingsRow(
                    title: "Your lists and notes stay here",
                    detail: "Only what you see on this page is sent"
                ) {}
            }
            actions
        }
        .padding(.horizontal, NotchMetrics.panelPadding)
        .onAppear { focus = .message }
    }

    private var message: some View {
        let shape = RoundedRectangle(cornerRadius: NotchMetrics.cardRadius)
        return VStack(alignment: .leading, spacing: 6) {
            TextEditor(text: $model.message)
                .scrollContentBackground(.hidden)
                .marginText(.body)
                .foregroundStyle(Color.Margin.textPrimary)
                .tint(palette.accentColor)
                .focused($focus, equals: .message)
                .accessibilityLabel(prompt)
                // The editor keeps 5 pt beside its text.
                .padding(.horizontal, 12 - FeedbackMetrics.editorInset)
                .padding(.vertical, 12)
                .frame(height: FeedbackMetrics.messageHeight)
                .overlay(alignment: .topLeading) {
                    if model.message.isEmpty {
                        Text(prompt)
                            .marginText(.body)
                            .foregroundStyle(Color.Margin.textMuted)
                            .padding(12)
                            .allowsHitTesting(false)
                            .accessibilityHidden(true)
                    }
                }
                .background(Color.Margin.bgPanel, in: shape)
                .overlay {
                    shape.strokeBorder(focus == .message ? palette.accentColor : Color.Margin.borderRule)
                }
                .keyTarget(
                    .setting("feedback.message"),
                    radius: NotchMetrics.cardRadius,
                    showsRing: focus != .message
                ) { focus = .message }
            if model.isMessageTooLong {
                Text("That's too long to send. Keep it under \(FeedbackReport.maxMessageLength) characters.")
                    .marginText(.small)
                    .foregroundStyle(palette.overdue)
                    .padding(.horizontal, 12)
            }
        }
    }

    private var prompt: String {
        switch model.kind {
        case .bug: "What happened, and what did you expect?"
        case .idea: "What would you like Margin to do?"
        case .question: "What would you like to know?"
        }
    }

    @ViewBuilder
    private var screenshot: some View {
        if let data = model.screenshot, let picture = NSImage(data: data) {
            HStack(spacing: 10) {
                Button { showsPicture.toggle() } label: {
                    Image(nsImage: picture)
                        .resizable()
                        .scaledToFill()
                        .frame(width: FeedbackMetrics.thumbnail.width, height: FeedbackMetrics.thumbnail.height)
                        .clipShape(RoundedRectangle(cornerRadius: 6))
                        .overlay(RoundedRectangle(cornerRadius: 6).strokeBorder(Color.Margin.borderRule))
                }
                .buttonStyle(.plain)
                .accessibilityLabel(showsPicture ? "Hide the screenshot" : "Show the screenshot larger")
                .keyTarget(.setting("feedback.picture"), radius: 6) { showsPicture.toggle() }
                .padding(.leading, 12)
                // The row brings its own 12 pt.
                .padding(.trailing, -12)
                SettingsRow(title: "Screenshot added", detail: "Check it before you send") {
                    SettingsButton(title: "Remove", target: .setting("feedback.screenshot")) {
                        showsPicture = false
                        model.removeScreenshot()
                    }
                }
            }
            if showsPicture {
                Image(nsImage: picture)
                    .resizable()
                    .scaledToFit()
                    .frame(maxWidth: .infinity, maxHeight: FeedbackMetrics.pictureHeight)
                    .padding(.horizontal, 12)
                    .padding(.bottom, 12)
                    .accessibilityLabel("The screenshot you added")
            }
        } else {
            SettingsRow(title: "Screenshot", detail: model.screenshotError ?? "Paste one or choose a file") {
                SettingsButton(title: "Add", target: .setting("feedback.screenshot")) { model.chooseScreenshot() }
            }
        }
    }

    private var email: some View {
        SettingsRow(
            title: "Your email",
            detail: model.isEmailFine || focus == .email
                ? "Only if you want a reply"
                : "That address doesn't look right"
        ) {
            TextField(
                "Your email",
                text: $model.email,
                prompt: Text("Optional").foregroundStyle(Color.Margin.textDim)
            )
            .textFieldStyle(.plain)
            .marginText(.small)
            .foregroundStyle(Color.Margin.textSecondary)
            .tint(palette.accentColor)
            .multilineTextAlignment(.trailing)
            .textContentType(.emailAddress)
            .autocorrectionDisabled()
            .focused($focus, equals: .email)
            .frame(width: FeedbackMetrics.emailWidth)
            .keyTarget(.setting("feedback.email"), radius: 6, showsRing: focus != .email) { focus = .email }
        }
    }

    private var actions: some View {
        HStack(spacing: 8) {
            Spacer()
            SettingsButton(title: "Cancel", target: .setting("cancel")) {
                model.clear()
                onBack()
            }
            Button("Send  ⌘↵", action: send)
                .buttonStyle(.margin(model.canSend ? .primary : .secondary))
                .disabled(!model.canSend)
                .accessibilityLabel("Send")
                .keyTarget(.setting("feedback.send"), action: send)
        }
    }

    private func send() {
        if model.send() {
            onBack()
        }
    }
}

private enum FeedbackMetrics {
    static let messageHeight: CGFloat = 120
    static let editorInset: CGFloat = 5
    static let thumbnail = CGSize(width: 52, height: 34)
    static let pictureHeight: CGFloat = 260
    static let emailWidth: CGFloat = 220
}
