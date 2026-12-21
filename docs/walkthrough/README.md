# Walkthrough: key frames

The walkthrough is a 69-second trailer of Margin in use. This folder holds one PNG per key moment (1920×1080), and this file says what happens in each, what the user pressed, and how things move.

> **The trailer is not 1:1 with the app.** Use it for **animations, hover and press states, and the feel of interactions**. For behavior and scope, [`docs/SPEC.md`](../SPEC.md) wins. For exact sizes and colors, the Figma components win. The trailer has continuity slips and presentation-only effects; see [Ignore these](#ignore-these).

- **Video:** https://youtu.be/SzPm-rMg-AE
- **Source animation in Figma:** [Margin — unveil v6](https://www.figma.com/design/K6eCEtowjaUis7yOXpXHqu/Margin?node-id=103-6790) (node `103:6790`, 1920×1080, 69 s loop). The times and motion values below come from its keyframes, read with the Figma MCP `get_motion_context`.

To re-pull a frame: `ffmpeg -ss <seconds> -i walkthrough.mp4 -frames:v 1 NN-name.png`. The video itself is not in git.

## Frames

On-screen captions are quoted exactly.

| # | Time | Frame | What happens | User input | Spec |
| --- | --- | --- | --- | --- | --- |
| 01 | 0:01 | [01-intro-notch.png](01-intro-notch.png) | The real notch appears alone on black, a mirrored copy joins it, and the two halves form the Margin logo. | — | Brand |
| 02 | 0:03 | [02-intro-wordmark.png](02-intro-wordmark.png) | The logo halves part and the "margin" wordmark opens between them, then they close again. | — | Brand |
| 03 | 0:05 | [03-macbook-screen.png](03-macbook-screen.png) | The logo drops into the notch as a MacBook desktop fades in around it. | — | Notch shell |
| 04 | 0:07 | [04-chin-logo.png](04-chin-logo.png) | Zoomed on the notch: the chin shows the Margin mark (no tasks yet). | — | Closed state |
| 05 | 0:09 | [05-dots-fill-in.png](05-dots-fill-in.png) | The mark gives way to five dots filling in: red (overdue), yellow (next), three gray (motion I, then J). Caption: "Each dot under the notch is one of your to-dos." | — | Notch dots |
| 06 | 0:11 | [06-zoom-hotkey.png](06-zoom-hotkey.png) | Keycaps show ⌥ and Space over a normal desktop; the panel is still closed. | ⌥Space | H1 |
| 07 | 0:12 | [07-panel-open-home.png](07-panel-open-home.png) | The panel grows out of the notch into Home: nav row, "Tuesday, Dec 1 · 3 of 8 done today", focused capture field, and "Up next 5 of 5" rows with matching dots. Caption: "Press Option + Space to add a to-do from anywhere." | — | Open state, H1.1 |
| 08 | 0:14 | [08-typing.png](08-typing.png) | "Call dentist tmrw…" is typed into the capture field. | Typing | H1 |
| 09 | 0:17 | [09-chips.png](09-chips.png) | "Call dentist tmrw 9am #personal high" with chips under the field: "Tomorrow, 9:00", "Personal", "High". | — | H1.2 |
| 10 | 0:18 | [10-return-adds.png](10-return-adds.png) | Return pressed: the to-do flies into the list and lands as "Call dentist · #personal · Tmrw 9:00" with a glow; the field clears. Caption: "Press Return and it's added to your to-dos." | ↵ | H1.3 |
| 11 | 0:20 | [11-nav-to-lists.png](11-nav-to-lists.png) | The pointer clicks the Lists pill in the nav row. | Click Lists | Global nav |
| 12 | 0:22 | [12-lists-index.png](12-lists-index.png) | Lists index ("4 lists · 2 templates"): Today ("Auto · everything due today + overdue", 1 overdue, 3/8), Release v0.3 (due Fri, Dec 4, from /release), Groceries, Side project ideas, each with a progress ring. Templates: Release checklist `/release`, Weekly review `/weekly`. Yellow "New list" button. Caption: "Lists hold your to-dos. Indent with Tab to nest them." | — | L1 |
| 13 | 0:24 | [13-today-list.png](13-today-list.png) | Today list ("3 of 8 done"). The pointer hovers "Windows installer" and its row actions show. | Click Today, hover row | L3.1 |
| 14 | 0:26 | [14-check-off.png](14-check-off.png) | Close-up: "Windows installer" is checked and struck through; its dot turns green. Caption: "Check off a to-do and its dot pops." | Click checkbox | L3.2 |
| 15 | 0:27 | [15-dot-pops.png](15-dot-pops.png) | Close-up on the chin: the green dot pops with a burst ring and the remaining dots slide together (motion A). | — | Notch dots, motion A |
| 16 | 0:30 | [16-done-today.png](16-done-today.png) | The checked row has moved into "Done today"; the open rows closed the gap. | — | L3.3 |
| 17 | 0:33 | [17-back-new-list.png](17-back-new-list.png) | Back on Lists, the pointer clicks "New list". Caption: "New list: type / to start from a saved template." | Click back, click New list | L1, L4 |
| 18 | 0:34 | [18-template-picker.png](18-template-picker.png) | New list "Release v0.4": `/` on the first line opens the inline picker (Release checklist, Weekly review, Packing list). | / | L4.1 |
| 19 | 0:35 | [19-template-preview.png](19-template-preview.png) | → shows a preview of "Release checklist": Build, Distribute and Announce sections with their tasks. | → | L4.2 |
| 20 | 0:37 | [20-stamped.png](20-stamped.png) | ↵ stamps it: "Release v0.4 · 0 of 9 done · due Fri, Dec 11" with a "from /release" badge; sections and indented tasks cascade in, and a toast says "Stamped 9 tasks from /release · Undo". Caption: "The whole checklist is created for you." | ↵ | L4.3 |
| 21 | 0:39 | [21-notes-index.png](21-notes-index.png) | Notes pill: search field, Pinned (Margin — product notes, Packing list), Recent (Standup — Dec 1, Onboarding ideas…). Caption: "Notes live here too." | Click Notes | N1 |
| 22 | 0:41 | [22-open-note.png](22-open-note.png) | "Standup — Dec 1" opens: Yesterday / Today / Blockers with checkbox lines, and the pointer on the line "Send Dana the onboarding copy by Thu". | Click note, click line | N1 |
| 23 | 0:44 | [23-promote-line.png](23-promote-line.png) | ⌘↵ promotes the line: it gets a linked checkbox and a "→ Today" tag. Caption: "Press Command + Return to turn a line into a to-do." | ⌘↵ | N2.1 |
| 24 | 0:46 | [24-new-dot.png](24-new-dot.png) | Close-up: a new gray dot enters the chin (motion E). Caption: "…and it shows up as a new dot." | — | N2.2, motion E |
| 25 | 0:50 | [25-claude-chat.png](25-claude-chat.png) | A Claude chat window beside Home: "Remind me to book the dentist" is typed. Caption: "Claude and other AI apps can add to-dos via MCP." | (in Claude) | MCP |
| 26 | 0:51 | [26-mcp-confirm.png](26-mcp-confirm.png) | Claude replies "✓ Added "Book dentist" to Margin · Today". | — | MCP |
| 27 | 0:53 | [27-handoff.png](27-handoff.png) | A "Book dentist · from Claude" card flies from the chat into Up next. | — | MCP, "from \<app\>" label |
| 28 | 0:55 | [28-works-with.png](28-works-with.png) | Badges by the panel: Claude, ChatGPT, Any MCP client. | — | H3.2 |
| 29 | 0:58 | [29-panel-close.png](29-panel-close.png) | The panel has shrunk back into the notch; five dots in the chin over the desktop. Caption: "Out of the way, but always one click away." | Click outside | Closing |
| 30 | 1:00 | [30-dots-clear-logo.png](30-dots-clear-logo.png) | The dots clear one by one, the chin narrows, and the Margin mark returns (motion H). | — | Motion H |
| 31 | 1:04 | [31-outro-logo.png](31-outro-logo.png) | Screen dims; the logo opens on the wordmark again. | — | Brand |
| 32 | 1:07 | [32-outro-open-source.png](32-outro-open-source.png) | Tagline "Notes and to-dos, one keystroke away.", "OPEN SOURCE NOW" and github.com/ggraingerstudio/Margin. | — | — |

## Motion and interaction reference

This is what to take from the trailer. Values come from the Figma keyframes. Where the spec gives a number (panel spring, hover, press, toast duration), use the spec's number and the trailer's *shape*.

**The pop curve.** Almost everything that appears uses one overshoot curve, `cubic-bezier(0.45, 1.45, 0.8, 1)`. Put it in `MarginDesign` as the standard "pop" and use it for dots, chips, toasts, the chin logo and rows cascading in.

| Interaction | Frames | In the trailer | Build note |
| --- | --- | --- | --- |
| Panel open | 06 → 07 | Width 186 → 520 pt and height 34 → 478 pt over about 0.6 s, from the notch outward. Shadow `0 30 70 rgba(0,0,0,0.5)` fades in, ease `(0.5, 0, 0.5, 1)`. | Spec: one spring, about 350 ms, no bounce past the notch line. The trailer is slower; keep its shape (grow from the notch, shadow in). |
| Panel close | 29 | Reverse of open, about 0.55 s; the shadow fades out first. | Same spring as open. |
| Dots while open | 07 | Dots scale 1 → 1.4× and drop 5 pt, in sync with the panel. | Matches spec (1.4× under the notch). |
| Screen change | 11 → 12, 21 | The panel animates its height to fit the new screen (for example 478 → 601 pt) over 0.4–0.45 s. Content crossfades. | Resize the panel to content height; don't snap. |
| Chin width | 04 → 05, 30 | 54 → 82 pt over 0.45 s, staying centered under the notch. | Spec: width follows dot count. |
| Dots fill in | 05 | Each dot scales 0 → 1 over 0.42 s on the pop curve, staggered about 0.13 s, left to right. | Motion J. |
| Chin logo out / in | 05, 30 | Out: a quick swell to 1.35× then to 0 in 0.25 s. In: 0 → 1 over 0.5 s on the pop curve. | Motions I and H. |
| Check off → dot pops | 14 → 15 | Dot turns yellow → green `#4AE3A0` with a 6 pt green glow (0.14 s). It squashes to 0.8×, overshoots to 1.35×, then swells to 1.9× while fading out (about 0.6 s total). A ring scales 1 → 2.2× and fades over 0.4 s. | Motion A. The green should come from the color tokens. |
| Next dot turns yellow | 15 | Only after the pop finishes: gray → yellow over about 0.2 s while it slides 14 pt left over 0.4 s. A new dot enters from the right, scale 0.1 → 1 over 0.45 s on the pop curve. | Matches the spec rule "next turns yellow only once the pop finishes". |
| Dot appears from a note | 23 → 24 | The new dot drops 14 pt from under the notch edge and fades in over about 0.57 s. | Motion E: dots enter from under the notch. |
| Dots clear | 30 | Each dot swells to 1.6× in 0.1 s, then shrinks to 0 in 0.14 s, about 0.24 s apart; then the chin narrows and the logo pops in. | Motion H. |
| Capture chips | 09 | Each chip pops 0.3 → 1× over 0.45 s on the pop curve, about 0.2 s apart, as its token is recognized. | H1.2. |
| Captured to-do lands | 10 | The text flies from the field to its row in 0.65 s, ease `(0.45, 0, 0.2, 1)`. The new row glows (fade in 0.15 s, out over 1.2 s). | H1.3. The glow also marks MCP-added rows (frame 27). |
| Toast | 10, 20 | Rises 30 pt and scales 0.85 → 1 while fading in (0.18 s), settling over 0.5 s on the pop curve. Fades out in 0.18 s. | Spec: shown for 4 s. The trailer shortens it. |
| Row → Done today | 16 | The checked row slides down 133 pt over 0.65 s, ease `(0.4, 0, 0.2, 1)`, with a 1.03× bump. Rows below close the gap (34 pt) over 0.5 s, ease `(0.3, 0, 0.15, 1)`. | Spec: about 600 ms after the check. |
| Template stamp | 20 | Section rows and indented rows each rise 16 pt and fade in, 0.45 s on the pop curve, staggered about 0.08 s top to bottom. | L4.3. |
| Hover | 11, 13, 17, 22 | Nav pill, icon button, primary button and row hover overlays fade in over about 0.15 s and out over about 0.12 s. Row hover reveals the row actions (frame 13). | Spec: hover 120 ms ease-out, press 60 ms; colors from `state/*` tokens. |
| Button press | 11, 17, 21 | A brief pressed state just before the screen changes. | Spec: 60 ms. |

Easing is listed where the Figma export gives one. Segments without an easing are linear in the export; prefer the pop curve or a standard ease-out there.

## Ignore these

The trailer is a trailer. None of these are behavior to build:

- **Sharing** ("Shared with Sam", "shared · SK" in frame 12). Sharing comes after 1.0; v1 shows no shared labels or avatars.
- **Today's subtitle** "Auto · everything due today + overdue" (frame 12). Follow the spec: Today is a real built-in list, and Up next merges due-today and overdue tasks from other lists.
- **Continuity:** "Book dentist · from Claude" is in Up next at 0:12, before Claude adds it at 0:51.
- **The Claude chat and fly-in** (frames 25–27). An MCP add just appears as a new row with a "from Claude" label and the new-row glow.
- **Dots clearing at 1:00** (frame 30) with no tasks being completed. Motion H is "last task done → logo" (Figma 33:2766). Chin width follows the dot count.
- **Closing:** only a click is shown. Esc, click outside and ⌥Space all close the panel.
- **Notch size:** 186×34 in the trailer. Read real sizes from `NSScreen`.
- **Presentation layers:** keycap overlays, captions, click ripples, the camera zooms, the "macOS 27" pointer and the brand intro and outro. None of these ship in the app.
