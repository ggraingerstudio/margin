# Feature map

Every v1.0 feature, cross-referenced across the three sources:
- the Figma **Concept UI** page
- the **walkthrough trailer** ([frames](walkthrough/README.md))
- the **spec** ([SPEC.md](SPEC.md))

Each feature also lists the technology it needs and the Linear issue that builds it.

- **Figma** wins on visuals, and the **spec** wins on behavior. The **trailer** is only a reference for motion and feel.
- ✅ **Decided** marks a conflict settled on 2026-12-20; see [Decisions](#decisions) and [decision 0005](decisions/0005-quick-actions-and-shortcuts.md).
- ❌ marks something no Linear issue covers yet.

Last checked against spec revision 20, Figma Concept UI and Linear on 2026-12-20.

## Notch shell

| Feature | Figma | Trailer | How it works | Technology | Issue |
| --- | --- | --- | --- | --- | --- |
| Closed notch and chin | Notch components; Concepts `2:583` | 04, 05 | Only the chin shows below the notch: up to 5 dots, or the Margin mark when there are no tasks. Nothing is drawn in the notch itself. | `NSPanel` at `.statusBar` level; notch rect from `NSScreen.safeAreaInsets` and `auxiliaryTopLeftArea` / `auxiliaryTopRightArea` | GGS-91, GGS-105 |
| Quick actions | `24:1548` "01 · Quick actions" | not shown | Resting the pointer on the notch for 500 ms (or ⌥↓) shows three floating buttons (Lists, logo, Notes) below the chin, using the Float button variants. Picking one opens the panel on that page. A trackpad gesture comes later. | `NSTrackingArea` hover intent; Float button styles (`.navPill(context: .float)`, `.logo(context: .float)`) | GGS-92 (triggers), GGS-160 (view), GGS-165 (gesture). ✅ **D1** |
| Panel open and close | `24:1696` "02 · Home — click the logo" | 06–07, 29 | The panel grows out of the notch with one spring of about 350 ms and shrinks back into it. Esc, a click outside, or ⌥Space closes it. Unsaved text is kept as a draft. The app you were in keeps focus. | `.nonactivatingPanel`, `canBecomeKey`; `NSEvent.addGlobalMonitorForEvents` for clicks outside; SwiftUI spring | GGS-91, GGS-92, GGS-123 |
| ⌥Space hotkey | H1.1 `52:6969` | 06 | Opens straight to Home with the capture field focused, even over full-screen apps. It can be rebound. | [KeyboardShortcuts](https://github.com/sindresorhus/KeyboardShortcuts) (Carbon hotkeys; no Accessibility permission needed) | GGS-93 |
| Click the notch | — | — | Opens the panel on the last screen (Home on first open). | Click handling on the chin view | GGS-92 |
| Global nav and router | Every panel frame | 11, 21 | A 68 pt row: Search · Lists · logo (Home) · Notes · Settings. A router keeps a stack per page (Lists → list → back). | SwiftUI and Observation | GGS-104 |
| Screen transitions | — | 11 → 12, 21 | The panel height animates to fit the new screen over 0.4–0.45 s, and the content crossfades. | SwiftUI `animation`, measured content height | GGS-123 |
| No-notch pill and displays | ❌ not designed yet (GGS-86) | — | External displays and Macs without a notch get a black pill at top center. Margin follows the main display (or the pointer's), and re-lays itself out on display changes, Space changes and wake. | `didChangeScreenParametersNotification`, `NSWorkspace` wake and Space notifications | GGS-86 (design), GGS-94 |
| Launch at login | H3.1 | — | On by default. | `SMAppService.mainApp` | GGS-95 |
| Menu bar item | Menu Bar Template glyph | — | Open Margin, Settings…, Send Feedback…, Quit. A fallback way in. | `NSStatusItem` | GGS-90 ✅ PR #1 |

## Data and shared behavior

| Feature | Figma | Trailer | How it works | Technology | Issue |
| --- | --- | --- | --- | --- | --- |
| Local store | — | — | One SQLite file shared by the app and the MCP server. Soft deletes, fractional sort keys, full-text search. | [GRDB](https://github.com/groue/GRDB.swift), FTS5, `ValueObservation` | GGS-96 |
| Undo and toasts | Toasts in H1.3, L1.4, L4.3, N4.2 | 10, 20 | Every action is a `Command` that records its inverse. ⌘Z and ⇧⌘Z work everywhere. Toasts show for 4 s with Undo. | `MarginStore` command log | GGS-107 |
| Export to Markdown | — | — | Listed as v1.0 in the spec's Scope table. Exports every list and note as Markdown files. | `NSSavePanel` or a folder picker, Markdown writer in `MarginKit` | GGS-163 |
| `margin://` links | N4.1 "Copy link" | — | `margin://note/<id>` (and list links) open the panel at that item. | `CFBundleURLTypes`, Apple Event URL handler | GGS-164 |

## Home

| Feature | Figma | Trailer | How it works | Technology | Issue |
| --- | --- | --- | --- | --- | --- |
| Home dashboard | `24:1696` | 07 | Date and "3 of 8 done today", the capture field, Up next (the same 5 as the dots), Recent notes, and Lists with progress bars. | SwiftUI, store observation | GGS-108 |
| H1 Quick capture | H1.1–H1.3 `52:6969`–`52:7420` | 08–10 | Type a sentence and dates, `#list` and `!priority` become chips. ↵ adds a to-do. A toast confirms, and the field clears and keeps focus. | Hand-written parser in `MarginKit` (`NSDataDetector` doesn't exist on Linux) | GGS-106, GGS-109. ✅ ⇧↵ saves a note (**D2**). ✅ `/n` `/t` switch the field; `/` `!` `#` suggest (GGS-179) |
| H2 First run and all done | H2.1 `52:7643`, H2.2 `52:7817` | 04, 30 | First run teaches "a to-do is just a line". All done shows "All clear" and a peek at tomorrow. | — | GGS-110. Where "see tomorrow" leads isn't defined |

## Lists

| Feature | Figma | Trailer | How it works | Technology | Issue |
| --- | --- | --- | --- | --- | --- |
| Lists index | `25:1842` | 12 | Today first, then lists with progress, then a Templates section ("4 lists · 2 templates"). A yellow "New list" button. | SwiftUI | GGS-111 |
| L1 Create a list | L1.1–L1.4 `49:1655` | 17 | New list (or ⌘N) → type the title → ↵ → first line. A toast confirms. | — | GGS-111 (⌘N adopted, **D4**) |
| L2 Nest and sections | L2.1–L2.4 `49:2490` | — | Tab and ⇧Tab nest and un-nest (max depth 4). `## ` makes a section with a done count. Click a section or press ⌘. to fold it. | Outline editor: SwiftUI rows with `FocusState`, outline ops in `MarginKit` | GGS-112 (⌘. adopted, **D4**) |
| L3 Complete, skip, reorder | L3.1–L3.5 `49:3337` | 13–16 | Hovering a row shows a drag handle, a date shortcut and More. Checking strikes the row through, its dot pulses green, and about 600 ms later it moves to "Done today". ⌘⌫ skips. Drag to reorder; list order is dot order. | SwiftUI drag and drop (`draggable` / `dropDestination`) | GGS-113; the row More menu is GGS-161 |
| L4 Templates | L4.1–L4.4 `50:3857` | 18–20 | `/` on an empty line opens the picker, → previews, ↵ stamps (relative dates resolve). More → Save as template. | Stamping in `MarginKit` | GGS-124 |
| L5 Task details | L5.1–L5.3 `50:4773` | — | → on a selected row, ⌘↓ while editing, or ••• expands the row in place. Note, due date, priority, links. A pasted ticket URL becomes an ID chip. | URL parsing in `MarginKit`; lookups are post-1.0 | GGS-114. ✅ **D3** |
| L6 Share | L6.1–L6.3 | 12 (ignore) | Post-1.0. | — | GGS-131 |
| List More menu | Shown on list detail | — | Save as template, rename and delete are specced; the menu itself isn't designed. | — | GGS-161 (design), GGS-111, GGS-124 |

## Notes and search

| Feature | Figma | Trailer | How it works | Technology | Issue |
| --- | --- | --- | --- | --- | --- |
| N1 Notes index and editor | `26:2184`, `26:2394`, N1.1–N1.3 | 21–22 | New note (or ⌘N on the Notes tab) → title focused. Live Markdown: headings, bullets, `#tags`, `[[links]]`. Autosaves. | TextKit 2 `NSTextView` wrapped for SwiftUI | GGS-115 |
| N2 Line → to-do | N2.1–N2.3 `51:6117` | 23–24 | ⌘↵ on a line promotes it to Today with a linked checkbox, and a new dot drops in. ⌘⇧↵ picks a list first. | Built: hidden ` ^id` at the line's end + `noteLineId`; checks sync both ways | GGS-117 |
| N3 Search and tags | N3.1–N3.2 `51:6592` | — | ⌘F or the search button. Notes and to-dos together, grouped, matches highlighted. `#` switches to tag chips. | FTS5 prefix search (< 50 ms for 10,000 notes) | GGS-116 |
| N4 Pin and organize | N4.1–N4.2 `51:7005` | — | More: Pin, Add tag, Move into a list, Make every line a to-do, Copy link, Delete. Pinned notes show on Home. | `NSPasteboard`; needs `margin://` links | GGS-118 |
| N5 Nested lists | N5.1 `373:1293` | — | Tab / ⇧Tab nest list items up to 4 levels, with indent guides and • ◦ ▪ bullets. | Built: paragraph indents + `NoteLists` | GGS-181 |
| N10 Toolbar & sidebar | N10.1–N10.3 `375:10178` | — | An open note shows the other notes in a sidebar and a toolbar (Heading, Bullet, Checkbox, Indent, Outdent, Link, Tag, Make to-do). | Built: panel widens to 720 pt for a note; `NoteLineFormat` + the same edits as the keys | GGS-187 |
| N12 Folders | — | — | Folders for notes, in the sidebar and on the Notes page, with an option to title new notes with the day. | Built: `folder` table, `note.folderId`; add, edit, delete and move commands with undo | GGS-189 |
| N6 Formatting | To design | — | Numbered lists, bold, italic, strike, code, quotes, dividers, code blocks; ⌘B ⌘I ⌘⇧X ⌘E. | `NoteText.spans` + `NoteStyle` | GGS-182 |
| N7 `/` in a note | To design | — | `/` at the start of a line picks what the line becomes. | Shares the `[[` picker plumbing | GGS-184 |
| N8 Tables | To design | — | Keyboard-edited grids saved as Markdown tables. | Custom TextKit layout or attachment view (spike first) | GGS-185 |
| N9 Paste and links | — | — | Rich paste becomes Markdown; URLs clickable. | `NSPasteboard` HTML/RTF → Markdown in MarginKit | GGS-183 |

## Notch dots

| Feature | Figma | Trailer | How it works | Technology | Issue |
| --- | --- | --- | --- | --- | --- |
| Ranking | Notch rule; motion A–M | 05 | Up next order, overdue first, top 5. The first non-overdue dot is yellow, the rest gray. | Pure `MarginKit`, one test per motion frame | GGS-119 |
| Chin and row dots | Todo / Dot components | 07, 13 | Rows with a dot show it next to their text. | SwiftUI | GGS-120 |
| Dot motion A–M | `41:2431` | 05, 14–15, 24, 30 | Built as a diff between two ranked states. Pop curve, slides, chin width. Reduce Motion crossfades instead. | SwiftUI animation, `MarginDesign.Motion` | GGS-121 |
| Overdue timer | — | — | A timer to the next due time, plus checks on wake and time-zone change. No polling. | `Timer`, `NSWorkspace.didWakeNotification`, `NSSystemTimeZoneDidChange` | GGS-122 |

## Settings and AI

| Feature | Figma | Trailer | How it works | Technology | Issue |
| --- | --- | --- | --- | --- | --- |
| H3.1 Settings | `52:7985` | — | One scrolling screen: General, Notch, Connections, About. | KeyboardShortcuts recorder, `SMAppService` | GGS-125. The Figma frame is missing "Show on" and About; it shows a Linear connection, which is post-1.0 (GGS-132) |
| Local MCP server | — | 25–28 | Streamable HTTP on `127.0.0.1` plus a `margin-mcp` stdio binary. Seven tools. Each client gets a token and three switches. | [MCP Swift SDK](https://github.com/modelcontextprotocol/swift-sdk) (check that its server-side Streamable HTTP transport is ready) | GGS-126 |
| H3.2 Connect an AI app | `52:8215` | 28 | Copyable config, live "Server running" status, per-app switches. AI-added rows show "from Claude". | — | GGS-127 |

## Motion that isn't the dots

The trailer defines motion that no issue mentions yet. The values are in [walkthrough/README.md](walkthrough/README.md#motion-and-interaction-reference):
- chips popping in as you type
- a captured to-do flying into its row and glowing
- the toast rising in
- a checked row sliding into Done today
- a stamped template's rows cascading in

| Feature | Trailer | Technology | Issue |
| --- | --- | --- | --- |
| Content motion with the pop curve | 09, 10, 16, 20 | `Motion.pop`, `Motion.move`, `matchedGeometryEffect` | GGS-162 |

## Release

| Feature | Issue |
| --- | --- |
| Sign, notarize, GitHub Releases, Homebrew cask | GGS-99 (needs a paid Apple Developer Program account) |
| Sparkle updates | GGS-128 ([Sparkle](https://github.com/sparkle-project/Sparkle)) |
| Accessibility and performance | GGS-129 |
| Public name | GGS-130 |

## Decisions

Settled on 2026-12-20 and written into the spec (revision 37). The full record is [decision 0005](decisions/0005-quick-actions-and-shortcuts.md).

| # | Conflict | Decided |
| --- | --- | --- |
| D1 | What opens Quick actions | Hovering the notch for 500 ms, or ⌥↓ (rebindable). Clicking the notch opens the panel on the last screen. ⌥Space goes straight to Home. A trackpad gesture comes later (GGS-165). |
| D2 | Capture-field key for "save as a note" | ⇧↵ |
| D3 | Key that expands a task's details | → on a selected row, ⌘↓ while editing. A click selects or edits instead (2026-12-21) |
| D4 | Shortcuts only Figma had | ⌘N (new list or note) and ⌘. (fold a section) are adopted |

## Still open

- Where "see tomorrow" on the all-done screen leads (GGS-110).
- A Figma design for the no-notch pill (GGS-86) and the More menus (GGS-161).
- Optional: an in-app shortcut cheat sheet. It isn't in Figma or the spec.
