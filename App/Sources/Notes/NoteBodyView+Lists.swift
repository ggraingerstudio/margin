import AppKit
import MarginDesign
import MarginKit
import SwiftUI

/// Nested lists in a note's text view (spec N5, Figma N5.1).
extension NoteBodyView {
    /// A thin line down each level a nested item sits in, under its parent's bullet.
    func drawIndentGuides() {
        guard let storage = textStorage, storage.length > 0 else { return }
        let text = string as NSString
        let bullet = NSAttributedString(string: "•", attributes: [.font: NoteStyle.font(.body)]).size().width
        NSColor(Color.Margin.borderRule).setFill()
        storage.enumerateAttribute(.noteLevel, in: NSRange(location: 0, length: storage.length)) { value, range, _ in
            guard let level = value as? Int, level > 0 else { return }
            text.enumerateSubstrings(in: range, options: [.byLines, .substringNotRequired]) { _, line, _, _ in
                guard let item = NoteLists.item(at: line.location, in: self.string) else { return }
                let top = self.caretRect(at: min(item.contentStart, NSMaxRange(line)))
                let bottom = self.caretRect(at: NSMaxRange(line))
                let minY = top.minY - NoteStyle.paragraphGap / 2
                let maxY = max(bottom.maxY, top.maxY) + NoteStyle.paragraphGap / 2
                for depth in 0 ..< level {
                    let x = self.textLeft + CGFloat(depth) * NoteStyle.levelIndent + bullet / 2
                    NSRect(x: floor(x), y: minY, width: 1, height: maxY - minY).fill()
                }
            }
        }
    }
}
