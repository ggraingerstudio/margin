import MarginDesign
import MarginKit
import SwiftUI

/// The pictures a setting's tip can show: what picking it looks like, before picking it.
enum TipPreview: Equatable {
    /// The closed notch with dots, the logo, or nothing under it.
    case notch(NotchIdle)
    /// The five dots in color, or in line weights.
    case dots(line: Bool)
    /// Two displays, and which one Margin opens on.
    case display(DisplayChoice)
    /// Quick actions sliding out of the notch on hover.
    case quickActions
}

/// A tip with a sentence, and a picture above it.
struct TipCard: View {
    let tip: Tip

    var body: some View {
        let shape = RoundedRectangle(cornerRadius: 10, style: .continuous)
        VStack(alignment: .leading, spacing: 8) {
            if let preview = tip.preview {
                TipPreviewView(preview: preview)
                    .frame(width: 216, height: 92)
                    .clipShape(RoundedRectangle(cornerRadius: 6, style: .continuous))
            }
            Text(tip.name)
                .marginText(.bodyStrong)
                .foregroundStyle(Color.Margin.textPrimary)
            if let detail = tip.detail {
                Text(detail)
                    .marginText(.small)
                    .foregroundStyle(Color.Margin.textSecondary)
                    .fixedSize(horizontal: false, vertical: true)
            }
        }
        .frame(width: 216, alignment: .leading)
        .padding(10)
        .background(shape.fill(Color.Margin.bgRaised))
        .overlay(shape.strokeBorder(Color.Margin.borderRule, lineWidth: 1))
        .fixedSize()
    }
}

private struct TipPreviewView: View {
    let preview: TipPreview
    @AppStorage(ShellPreferences.accentKey) private var accent = MarginAccent.yellow
    @AppStorage(ShellPreferences.colorlessKey) private var isColorless = false

    private var palette: MarginPalette {
        MarginPalette(accent: accent, isColorless: isColorless)
    }

    var body: some View {
        ZStack {
            LinearGradient(
                colors: [Color(red: 0.23, green: 0.25, blue: 0.36), Color(red: 0.42, green: 0.29, blue: 0.43)],
                startPoint: .topLeading,
                endPoint: .bottomTrailing
            )
            // A loop, so the picture shows the change happening, not just the end of it.
            TimelineView(.animation(minimumInterval: 1 / 30, paused: PanelController.reduceMotion)) { context in
                let phase = context.date.timeIntervalSinceReferenceDate.truncatingRemainder(dividingBy: 3) / 3
                scene(phase: PanelController.reduceMotion ? 0.5 : phase)
            }
        }
    }

    @ViewBuilder
    private func scene(phase: Double) -> some View {
        switch preview {
        case let .notch(idle): NotchScene(idle: idle, palette: palette, phase: phase)
        case let .dots(line): MiniNotch { DotsRow(palette: palette, line: line || isColorless) }
        case let .display(choice): DisplayScene(choice: choice, phase: phase)
        case .quickActions: QuickActionsScene(phase: phase)
        }
    }
}

/// The hardware notch with a chin under it holding `content`.
private struct MiniNotch<Content: View>: View {
    @ViewBuilder let content: Content

    var body: some View {
        VStack(spacing: 0) {
            UnevenRoundedRectangle(bottomLeadingRadius: 10, bottomTrailingRadius: 10)
                .fill(.black)
                .frame(width: 120, height: 26)
                .overlay(alignment: .bottom) { content.padding(.bottom, 5) }
            Spacer()
        }
    }
}

/// The five dots: overdue, next, then three later ones.
private struct DotsRow: View {
    let palette: MarginPalette
    let line: Bool

    var body: some View {
        HStack(spacing: 5) {
            dot(.overdue)
            dot(.next)
            dot(.later)
            dot(.later)
            dot(.later)
        }
    }

    private enum Rank { case overdue, next, later }

    @ViewBuilder
    private func dot(_ rank: Rank) -> some View {
        if line {
            switch rank {
            case .overdue: Circle().fill(Color.Margin.textPrimary).frame(width: 6, height: 6)
            case .next: Circle().strokeBorder(Color.Margin.textPrimary, lineWidth: 2).frame(width: 6, height: 6)
            case .later: Circle().strokeBorder(Color.Margin.textPrimary, lineWidth: 1).frame(width: 6, height: 6)
            }
        } else {
            let color = switch rank {
            case .overdue: palette.overdue
            case .next: palette.accentColor
            case .later: Color.Margin.textDim
            }
            Circle().fill(color).frame(width: 6, height: 6)
        }
    }
}

/// What the closed notch shows. "Nothing" shows the pointer arriving and Quick actions coming
/// out anyway.
private struct NotchScene: View {
    let idle: NotchIdle
    let palette: MarginPalette
    let phase: Double

    var body: some View {
        switch idle {
        case .dots:
            MiniNotch { DotsRow(palette: palette, line: palette.isColorless) }
        case .logo:
            MiniNotch {
                MarginGlyph().fill(Color.Margin.textPrimary).frame(width: 8, height: 8)
            }
        case .nothing:
            QuickActionsScene(phase: phase, showsChin: false)
        }
    }
}

/// The pointer moves up to the notch and Quick actions slide out under it.
private struct QuickActionsScene: View {
    let phase: Double
    var showsChin = true

    var body: some View {
        let arrived = phase > 0.45
        ZStack {
            MiniNotch {
                if showsChin {
                    MarginGlyph().fill(Color.Margin.textPrimary).frame(width: 8, height: 8)
                }
            }
            HStack(spacing: 4) {
                pill("Lists")
                Circle().fill(.black).frame(width: 18, height: 18)
                    .overlay(MarginGlyph().fill(Color.Margin.textPrimary).frame(width: 9, height: 9))
                pill("Notes")
            }
            .offset(y: -6)
            .opacity(arrived ? 1 : 0)
            .scaleEffect(arrived ? 1 : 0.6, anchor: .top)
            .animation(.spring(duration: 0.35, bounce: 0.3), value: arrived)
            Image(systemName: "cursorarrow")
                .font(.system(size: 13))
                .foregroundStyle(.white)
                .shadow(radius: 1)
                .offset(x: 6, y: 36 - 42 * min(phase / 0.4, 1))
        }
    }

    private func pill(_ title: String) -> some View {
        Text(title)
            .font(.system(size: 7, weight: .medium))
            .foregroundStyle(Color.Margin.textPrimary)
            .frame(width: 34, height: 14)
            .background(.black, in: Capsule())
    }
}

/// Two displays. "Main display" keeps Margin on the left one; "where the pointer is" moves it
/// to whichever the pointer is on.
private struct DisplayScene: View {
    let choice: DisplayChoice
    let phase: Double

    var body: some View {
        let onRight = phase > 0.5
        let marginRight = choice == .pointer && onRight
        HStack(spacing: 10) {
            display(isMain: true, hasMargin: !marginRight, hasPointer: !onRight)
            display(isMain: false, hasMargin: marginRight, hasPointer: onRight)
        }
        .animation(.easeInOut(duration: 0.35), value: onRight)
    }

    private func display(isMain: Bool, hasMargin: Bool, hasPointer: Bool) -> some View {
        RoundedRectangle(cornerRadius: 4)
            .fill(Color.white.opacity(0.12))
            .overlay(RoundedRectangle(cornerRadius: 4).strokeBorder(Color.white.opacity(0.35), lineWidth: 1))
            .frame(width: 84, height: 56)
            .overlay(alignment: .top) {
                VStack(spacing: 2) {
                    Rectangle().fill(Color.white.opacity(isMain ? 0.35 : 0.15)).frame(height: 5)
                    UnevenRoundedRectangle(bottomLeadingRadius: 5, bottomTrailingRadius: 5)
                        .fill(.black)
                        .frame(width: 30, height: 9)
                        .overlay(MarginGlyph().fill(Color.Margin.textPrimary).frame(width: 5, height: 5))
                        .opacity(hasMargin ? 1 : 0)
                        .offset(y: -7)
                }
            }
            .overlay {
                Image(systemName: "cursorarrow")
                    .font(.system(size: 11))
                    .foregroundStyle(.white)
                    .shadow(radius: 1)
                    .opacity(hasPointer ? 1 : 0)
                    .offset(x: 10, y: 8)
            }
            .overlay(alignment: .bottom) {
                Text(isMain ? "Main" : "Second")
                    .font(.system(size: 7, weight: .medium))
                    .foregroundStyle(.white.opacity(0.7))
                    .padding(.bottom, 3)
            }
    }
}
