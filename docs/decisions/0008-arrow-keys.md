# 0008: Arrow keys everywhere

Status: accepted · 2026-12-21 · GGS-177

Arrow keys used to work only while a task's text was being edited. Now they work everywhere in the open panel.

1. **One selection for the whole panel.** Anything you can click can be a `KeyTarget`. A light outline marks the selected one, yellow still means typing. Arrows go to the nearest target in that direction (`ArrowNavigation` in MarginKit), so new screens work by marking their buttons, with no order to keep up.
2. **Selecting and editing are separate.** Clicking a task's text edits it; clicking anywhere else on the row selects it. ↵ edits the selected task, Space checks it off, and ⌘↵, ⌘⌫, ⌥↑ ⌥↓ and Tab work as they do while typing. Esc stops editing and keeps the row selected; Esc again closes the panel.
3. **Text fields keep the keys they need.** ↑ and ↓ leave Home's field and a list's lines. ← and → stay with the text, except → in Home's empty field, which goes to the list's name. Names and due dates being typed keep every key.
4. **← goes back** when there's nothing to the left.
5. **An open menu takes the keys.** ↑ ↓ and ↵ pick; deleting still takes holding ↵, like holding the mouse.
6. **→ opens a task's details, and → again goes to its •••** (GGS-114). ← undoes each step: from ••• or a field back to the row, then it closes the details, then it leaves the list.
7. **The ••• menu teaches its keys** (GGS-178). Each option shows its key on the right, from `RowShortcut`, so the label and the key can't differ. − + and D are plain keys because a selected task isn't being typed in; while typing they're just text. ⇧↑ ⇧↓ move a task, and ⌥↑ ⌥↓ still do too.
