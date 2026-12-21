# 0005: Hover for Quick actions, and shortcut conflicts

- **Status:** Accepted, 2026-12-20
- **Issues:** GGS-92, GGS-160, GGS-109, GGS-114, GGS-111, GGS-112, GGS-115, GGS-125, GGS-165

## Context

The feature map ([FEATURES.md](../FEATURES.md)) cross-checked the Figma Concept UI page, the walkthrough trailer and the spec. Four places disagreed.

## Decisions

1. **How you get into Margin.**
   - **Hover:** rest the pointer on the notch or chin for **500 ms** and **Quick actions** appear: the Lists, logo (Home) and Notes buttons floating under the chin (Figma `24:1548`). Click one to open the panel on that page.
     - When the pointer leaves, they stay for a **300 ms** grace period, so moving from the notch down to a button doesn't drop them. Once the pointer has been on a button, the grace period is **1.5 s**. A 16 pt margin around the buttons counts as hovering them.
     - Dismissed, they shrink back up into the chin. A click elsewhere dismisses them at once. Hover never takes keyboard focus from the app you're in.
   - **Shortcut:** **⌥↓** also opens Quick actions. It's rebindable, and every other shortcut becomes customizable later.
     - From the shortcut, Quick actions take keyboard focus: ← → pick a button, ↵ opens it, and Esc or ⌥↓ again dismisses them. Moving the pointer doesn't dismiss them.
     - It's only registered while the panel is closed, so inside the panel ⌥↓ still moves a task down.
     - While Margin runs, other apps lose ⌥↓, which macOS text fields normally use for "end of paragraph". If that gets annoying, rebind it.
   - **⌥Space** still opens the panel straight to Home with the capture field focused.
   - **Clicking the notch** still opens the panel on the last screen, as in the spec. This is the reading of "try both" and can change once there's a build to try.
   - **Setting:** "Open on notch hover" (off by default, 150 ms) becomes **"Show quick actions on hover"**, on by default.
   - **Later:** a trackpad gesture is the long-term idea (GGS-165).
2. **Saving capture text as a note is ⇧↵**, not ⌘↵. This matches the Figma field hint, and keeps ⌘↵ meaning "make it a to-do" everywhere else.
3. **Opening task details:**
   - **→** on a selected row
   - **⌘↓** while editing the row's text, where → has to keep moving the text cursor
   - **click**, always
4. **Shortcuts only Figma had are adopted:**
   - **⌘N** for a new list or note, depending on the page
   - **⌘.** to fold a section

## Consequences

- The spec (revision 37) and `docs/SPEC.md` include these decisions.
- The Settings frame in Figma still says "Open on notch hover".
