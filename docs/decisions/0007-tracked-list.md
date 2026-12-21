# 0007: One tracked list feeds the dots

- **Status:** Accepted, 2026-12-20
- **Issue:** GGS-169

## Decisions

1. **Exactly one list is tracked**, Today by default. "Stop tracking" goes back to Today.
2. **A tracked list shows only its own tasks**, in list order, even ones due later. Overdue tasks still go first. Nothing from Today or other lists joins them.
3. **Home's Up next follows the dots.** "3 of 9 done today" on Home doesn't change, and neither does quick capture, which still starts at Today. Its label picks another list (Spec § H1).
4. **It's saved in the `setting` table and isn't undoable**, like folding. If the tracked list is deleted, Today takes over; undoing the delete tracks it again.
5. **Delete is press and hold, not a dialog.** macOS menus can't do that, so the menu is drawn inside the panel. VoiceOver deletes with one action, and Undo covers mistakes.
