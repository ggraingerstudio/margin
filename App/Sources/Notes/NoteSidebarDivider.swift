import AppKit
import MarginDesign
import SwiftUI

/// The line between a note's sidebar and its text (spec N10). Drag it to make the sidebar wider
/// or narrower; double-click it to put it back. The width is remembered.
struct NoteSidebarDivider: View {
    @Binding var width: Double
    @State private var startWidth: Double?
    @State private var isHovered = false

    var body: some View {
        Rectangle()
            .fill(isHovered || startWidth != nil ? Color.Margin.textDim : Color.Margin.borderRule)
            .frame(width: 1)
            .frame(width: Self.grabWidth)
            .contentShape(Rectangle())
            .offset(x: width - Self.grabWidth / 2)
            .onHover { hovering in
                isHovered = hovering
                if hovering {
                    NSCursor.resizeLeftRight.push()
                } else if startWidth == nil {
                    NSCursor.pop()
                }
            }
            // In the panel's space, so the line moving under the pointer doesn't feed back.
            .gesture(
                DragGesture(minimumDistance: 1, coordinateSpace: .global)
                    .onChanged { drag in
                        let start = startWidth ?? width
                        startWidth = start
                        width = Self.clamped(start + drag.translation.width)
                    }
                    .onEnded { _ in
                        startWidth = nil
                        if !isHovered {
                            NSCursor.pop()
                        }
                    }
            )
            .onTapGesture(count: 2) { width = Double(NoteSidebar.defaultWidth) }
            .animation(Motion.hover, value: isHovered)
            .accessibilityElement()
            .accessibilityLabel("Sidebar width")
            .accessibilityValue("\(Int(width)) points")
            .accessibilityAdjustableAction { direction in
                switch direction {
                case .increment: width = Self.clamped(width + 16)
                case .decrement: width = Self.clamped(width - 16)
                @unknown default: break
                }
            }
    }

    /// Wider than the line, so it's easy to grab.
    private static let grabWidth: CGFloat = 9

    private static func clamped(_ width: Double) -> Double {
        min(max(width, Double(NoteSidebar.widths.lowerBound)), Double(NoteSidebar.widths.upperBound))
    }
}
