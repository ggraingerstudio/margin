# 0006: How the outline editor works

- **Status:** Accepted, 2026-12-20
- **Issues:** GGS-112, GGS-113, GGS-114

## Decisions

1. **One text field per row**, not one big text view. Rows have checkboxes, dots, badges and drag handles, which are plain SwiftUI this way.
   - The field shows its text only while it has the cursor. The rest of the time a `Text` on top draws it, because a field can't be crossed out or shortened with "…".
2. **Keys are read in one place**, `OutlineEditor.handle`, before the text field sees them. Text fields treat Tab, the arrows and ⌘⌫ differently from an outline. Input methods that are mid-word keep all their keys.
3. **Changes run one at a time.** Each waits for the last one's rows to be on screen, so typing fast can't put a line in the wrong place.
4. **Where lines go is worked out in MarginKit** (`Outline+Editing.swift`), from the rows on screen. Typing, Tab, pasting and dragging all use it.
5. **A new section takes in the tasks below it**, up to the next section (Figma L2.3 to L2.4).
6. **Folding is saved but isn't undoable.** It changes how a list looks, not what's in it.
7. **A task can't be finished before the ones under it.** The rule is in `CommandRunner`, so every way of checking a task off follows it. Skipping is always allowed, and so is reopening a task under a finished one.

## Still open

- Clicking a row's text puts the cursor in it. Decision [0005](0005-quick-actions-and-shortcuts.md) also wants a click to open details; GGS-114 has to do both.
- Space doesn't check a task off, because it types a space. ⌘↵ does.
