# Margin user manual

Margin keeps your to-dos and notes in a panel that grows out of the MacBook notch. There is no window: everything happens in the notch and the panel under it.

> **Draft for v1.0.** This manual describes the app as designed, not what's built yet. It includes the [2026-12-20 decisions](decisions/0005-quick-actions-and-shortcuts.md). The map of screens is in [IA.md](IA.md).

## The three states

| State | What you see | How you get there |
| --- | --- | --- |
| **Closed** | The notch and a small chin under it. The chin shows up to 5 dots, one per task in Up next, or the Margin mark when you have none. | Esc, a click outside the panel, or ⌥Space again |
| **Quick actions** | Three floating buttons under the chin: **Lists**, the **logo** (Home) and **Notes**. | Rest the pointer on the notch for half a second, or press ⌥↓ |
| **Panel** | The full panel, with the nav row on top and a page below it. | Pick a quick action, click the notch (opens the last page), or press ⌥Space (opens Home) |

Closing never loses text: anything you were typing is kept as a draft. The app you were working in keeps focus the whole time.

Without a notch (an external display or an older Mac), Margin shows a black pill at the top center of the screen instead, and everything else works the same.

## Reading the dots

- **One dot is one task**, at most 5. Together they're your Up next: Today's tasks in your order, plus anything due today or overdue in other lists.
- **Red** is overdue. Overdue tasks always come first.
- **Yellow** is the next task that isn't overdue.
- **Gray** is the rest.
- **Green** flashes when you complete a task, then the dot pops and the others slide over.
- **The Margin mark** means nothing is left for today.

The same dot appears beside the task's row in the panel, so you can tell which row is which dot.

## The nav row

Every page has the same row at the top:

**Search** · **Lists** · **Logo (Home)** · **Notes** · **Settings**

The selected page's button is filled white. ⌘1, ⌘2 and ⌘3 jump to Lists, Home and Notes.

## Home

Home is the dashboard:
- the date and how many tasks are done today
- the capture field
- **Up next**: the same 5 tasks as the dots
- **Recent notes** and pinned notes
- your **Lists**, with progress bars

The first time Margin opens, with nothing in it yet, Home says **Welcome to Margin** and shows two hints in place of Up next: how to add a to-do, and how ⇧↵ makes a note.

When everything due today is done, Up next becomes **All clear**: a check, how many are due tomorrow, and **See tomorrow →**.

### Capturing

Press ⌥Space from any app, type a sentence, and press ↵.

| You type | Margin understands |
| --- | --- |
| `tomorrow 9am`, `fri`, `in 2 weeks`, `dec 4` | A due date and time |
| `#personal` | The list (fuzzy match on your lists) |
| `!high`, `!1`–`!3` | Priority |
| `/n`, then Space | Makes the field write a note instead, shown by a yellow **Note** tag. `/t` goes back to to-dos |

Recognized words turn into chips as you type. Backspace on a chip turns it back into plain text. Nothing is required: text Margin doesn't recognize just stays text.

| Key | Result |
| --- | --- |
| ↵ | Adds a to-do to the list named at the end of the field. Click the name to pick another list or make a new one |
| ⇧↵ | Saves the text as a new note instead |
| ⌫ in the empty field | Removes the **Note** or **To-do** tag |

Typing `/`, `!` or `#` at the start of a word lists what can follow: the commands, the priorities, or your lists. ↑ ↓ move through them, ↵ or Tab picks one, and Esc hides them. While you type, **Lists** or **Notes** turns yellow in the top bar to show where it's going.

A toast confirms where it went ("Added to Personal · Tomorrow 9:00 · Undo"), and the field clears for the next thought. Click the toast to go to that list. Tasks due tomorrow don't take a dot today.

## Lists

The Lists page shows **Today** first, then your lists with their progress, then your **templates**.

**New list** (or ⌘N): type a title, press ↵, and start typing tasks. A list is just a title and lines.

### Writing a list

| Key | Result |
| --- | --- |
| ↵ | New line |
| Tab / ⇧Tab | Nest under the line above / un-nest (up to 4 levels) |
| `## ` at the start of a line | Turns the line into a section with a done count, such as "Build 3/3" |
| ⌘. or click a section | Fold or unfold it (Margin remembers) |
| `/` on an empty line | Template picker; → previews, ↵ stamps |

### Working through a list

Hover a row to see its drag handle, a date shortcut and **More**.

| Action | Mouse | Keyboard |
| --- | --- | --- |
| Select a task | Click the row outside its text | ↑ ↓ |
| Check off | Click the box | Space or ⌘↵ |
| Skip (cross out, no celebration) | More | − (+ brings it back), or ⌘⌫ while typing |
| Reorder | Drag the handle | ⇧↑ / ⇧↓ |
| Open details | More | → on a selected row, ⌘↓ while typing in it |
| Close details | More | ← or Esc |

The task's ••• menu shows these keys next to each option, and they also work while it's open.

A checked task strikes through, its dot pulses green and pops, and about 600 ms later the row slides into **Done today**. Checking a parent doesn't check its children. List order is dot order, so dragging a task up moves its dot too.

### Task details

Details open in place, never in a window, one task at a time. Every field is optional:
- notes. ↵ starts a new line; Esc, ⌘↵ or a click elsewhere saves
- a due date, typed naturally ("fri 4pm")
- priority
- a ticket. Paste a Linear, GitHub or Jira URL to get a chip with its ID (for example `MRG-51`). Click the chip to open the ticket.

↑ and ↓ move between the fields and ↵ changes one. To link a ticket without opening the details, copy its URL, select the task and press ⌘V.

### Templates

1. Build a list once.
2. Choose ••• → **Save as template**. It's saved as `/` plus the list's name, such as `/release`.
3. In any list, type `/` in **Add a task**. The templates show under it; keep typing to filter, ↑ ↓ to pick, ↵ or Tab to add the whole outline at the end of the list. Esc closes the list.

A new Mac comes with two: `/weekly-review` and `/trip-packing`. A line saved with a due date keeps it as days from the day you saved it ("+2d", "+1w", "tomorrow"), and gets a real date the day you add it. A toast says how many lines were added and offers Undo. Claude can list, add, save and delete templates too.

## Notes

The Notes page has a search field on top, your folders on the left half, and **Pinned** notes then **Loose notes** on the right (notes outside any folder, newest edit first). ⌘F puts the cursor in it; start with `#` to filter by tag.

**New note** (⌘N on the Notes tab, or **+** beside an open note): type a title, press ↵, then write. Margin saves as you type. Esc stops typing; a second Esc closes the panel. Notes are Markdown, styled as you write:

| Type | Get |
| --- | --- |
| `# `, `## ` | Headings |
| `- ` | A bullet. ↵ starts the next one; ↵ on an empty one steps out a level, then ends the list |
| `- [ ] ` | A box |
| Tab / ⇧Tab on a bullet or box | Nest it under the one above, or step it out. Up to 4 levels; what's under it moves too |
| ⌫ just after a bullet | Step it out a level, then back to plain text |
| `#tag` | A tag (used to filter in Search) |
| `[[` | Pick a note to link to. Click the link to open it |
| `/` at the start of a line | Turn it into a heading, bullet, numbered line, checkbox, note link or table. Type to filter, ↵ or Tab picks, Esc keeps the `/` |
| A web address, or `[words](https://…)` | A link. Click it to open it in your browser |
| `\| a \| b \|` then ↵ | A table. Tab and ⇧Tab move between cells, Tab in the last cell or ↵ adds a row, ⌥→ adds a column, ⌫ in an empty row removes it |

Pasting from a web page or another app keeps its headings, lists and links as Markdown. ⇧⌘V pastes plain text. Images can't go in notes yet.

### The sidebar and the toolbar

While a note is open, the panel widens and your other notes sit on the left, **Pinned**, your folders, then **Loose notes**. Click one to switch to it; the note you leave is saved first. Back returns to the Notes page. Drag the line between the sidebar and the note to make the sidebar wider, so long folder and note names fit; double-click the line to put it back.

The bar under the note does the same as the keys and markers, on the line with the cursor. Rest the pointer on a button to see its key.

| Button | Does |
| --- | --- |
| Heading | Makes the line a heading, then a smaller one, then plain text again |
| Bullet · Checkbox | Turns the line into a bullet or a box, or back to plain text. Checkbox is ⇧⌘L; `[]` and a space at the start of a line makes one too |
| Indent · Outdent | Tab and ⇧Tab. Dimmed when the item can't move |
| Link · Tag | Link is ⌘K: types `[[` (pick a note), or links the words you picked to the note with that title. Tag types `#` |
| Make to-do | ⌘↵. Its arrow picks the list (⌘⇧↵). On a to-do line it reads **Check it off** |

The button for the kind of line you're on is outlined. ⌘Z takes back anything a button did.

### Folders

Folders keep notes together, like a **Standups** folder with one note a day. Click the folder button next to + to make one, and type its name. Click a folder to open or shut it.

- **+** on a folder (rest the pointer on it) makes a note inside.
- Hover a folder and click **•••** (or right-click it) to rename it, delete it, or turn on **Date new notes**: each new note in it is titled with the day, like "Mon, Dec 21", and you start typing straight into it.
- Drag a note onto a folder to move it in, or onto **Loose notes** to take it out. Right-click a note for the same, under **Move to Folder**.
- Deleting a folder keeps its notes; they go back to **Loose notes**. The toast's Undo puts them back in.

### Turning a line into a to-do

| Key | Result |
| --- | --- |
| ⌘↵ on a line | It becomes a to-do in Today, with a linked checkbox. A new dot drops into the chin. |
| ⌘⇧↵ on a line | Choose which list it goes to first: ↑ ↓ choose, ↵ picks, Esc closes |
| ⌘↵ on a to-do line | Checks or unchecks it |

**Picking lines.** Point just left of a line and a handle appears; click it to pick the whole line. Drag, or shift-click another line's handle, to pick everything between. Right-click (or two-finger click) picked lines, or any line, for a menu: **Convert to list** (or **Convert group to list**) makes them to-dos in a new list named for the heading above, or in a list you choose; **Turn into** makes them headings, bullets, checkboxes or plain text; **Check**, **Uncheck**, **Indent**, **Outdent**, **Copy** and **Delete** do what they say. ⌘Z or the toast's Undo takes any of it back.

A linked to-do looks like a task row. Long ones end in "…" until you click into them. To delete one, first delete its words; then press Delete again and hold it until the red bar fills. A quick press does nothing. Its task goes too, and the toast's Undo brings both back.

To change which list a to-do is in, click its list tag on the right ("→ Today") and pick another. Its current list is at the top, marked "Active list"; the others are under **Other lists**.

In the list, a to-do made from a note shows the note's name beside it. Click it to open the note; Back takes you back to the list.

The line shows which list it went to on its right. Checking either copy, in the note or in the list, checks both, and so does clicking the box. Renaming the task in its list leaves the note's words as they are. The toast's Undo, or ⌘Z, takes back both the task and the line.

### Note More menu

Pin · Add tag · Move into a list · Make every line a to-do · Copy link (`margin://note/…`) · Delete (with Undo)

## Search

Press ⌘F, or the search button. Search covers notes and to-dos together: notes first, then to-dos, each with the words you typed highlighted. A to-do shows which list it's in. Start with `#` to find notes with that tag. ↑ ↓ move through the results and ↵ opens one; ↵ in the field opens the best match. On the Notes page, ⌘F searches just your notes.

## Settings

Press ⌘, or the right-hand nav button.

| Group | Setting | Default |
| --- | --- | --- |
| General | Launch at login | On (Off in the App Store version) |
| General | Show Quick actions on hover | On |
| General | Show on: main display / display with the pointer | Main display |
| Appearance | Accent: yellow, orange, pink, purple, blue or green | Yellow |
| Appearance | Colorless: everything in greys, dots included | Off |
| Appearance | Animate changes | On (off when Reduce Motion is on) |
| Notch | When closed, show: task dots / Margin logo / nothing. Hovering still shows Quick actions | Task dots |
| Notch | Dot color: Color / Line. Line draws urgency in one color: solid = overdue, thick ring = next, thin ring = later | Color |
| Shortcuts | Every shortcut, including ⌥Space and ⌥↓ | See below |
| Connections | Claude, ChatGPT, any MCP app | Not connected |
| Permissions | For each connected app: add and change things / read lists and notes / check off, skip or delete | On / On / Off |
| Help & feedback | Send feedback, this manual, the Margin site | — |
| About | Version, check for updates (direct download only), GitHub, privacy policy, open-source licenses, Quit | — |

## Sending feedback

Settings → Help & feedback → **Write**, or **Send Feedback…** in the menu bar item. Say whether it's a bug, an idea or a question, and write what happened. You can paste or choose a screenshot, and add your email if you want a reply. **⌘↵** sends it.

It goes privately to the person who builds Margin. The form shows everything that is sent: your lists and notes never are. If you're offline, it waits on your Mac and sends later; Settings shows it with a **Cancel** button until then.

## Connecting an AI app

Margin runs a small server on your Mac (127.0.0.1, port 7337), only while Margin is running. Nothing leaves your computer, and web pages can't reach it.

1. In Settings → Connections, choose **Connect** next to the app.
2. Copy the setup into that app. Claude: Settings → Developer → Edit Config, inside `"mcpServers"`, then restart Claude. ChatGPT and others: add a server with the address and header shown.
3. Choose what it may do:
   - **Add and change to-dos, notes and lists** (on)
   - **Read lists and notes** (on)
   - **Check off, skip or delete** (off)
4. Choose **Done**. **Disconnect** forgets the app and its key.

Change your mind any time in Settings → Permissions. It applies at once; the app doesn't need a restart.

An AI app can do anything you can in Margin:

- **Lists:** make one (with its to-dos and sections in one go), rename it, delete it.
- **To-dos:** add them the way you type ("Call Dana fri 3pm !high #Work"), change the text, due date, priority, details or ticket link, nest and move them between lists, turn one into a section, fold or unfold sections, check off, skip, reopen or delete.
- **Notes and folders:** read, add, edit or add to a note, make a linked to-do from one of its lines (as ⌘↵ does), move it between folders; make, rename and delete folders, and turn dated titles on or off.
- **Reading:** your lists, Up next, notes, and search across all of it.
- **Undo:** take back its own last change, never yours.

Everything it does can be undone with ⌘Z, and anything it adds shows "from Claude" (or the app's name) on its row.

## All shortcuts

| Keys | Where | Action |
| --- | --- | --- |
| ⌥Space | Anywhere | Open Margin at Home, or close it |
| ⌥↓ | Anywhere, panel closed | Show Quick actions; ← → and ↵ pick one |
| Esc | Panel | Close details, then the panel |
| ⌘1 / ⌘2 / ⌘3 | Panel | Lists / Home / Notes |
| ⌘F | Panel | Search |
| ⌘, | Panel | Settings |
| ⌘N | Lists / Notes | New list / new note |
| ⌘Z / ⇧⌘Z | Panel | Undo / redo |
| ↵ | Capture field | Add a to-do |
| ⇧↵ | Capture field | Save as a note |
| ↑ ↓ ← → | Anywhere in the panel | Move the selection. ← goes back when nothing is to the left |
| ↵ | Selection | Open it. On a task in a list, edit it |
| Space | Selected task | Check it off. On a section, fold it |
| Esc | Typing in a task | Stop typing and keep it selected |
| Space or ⌘↵ | Selected task | Check off |
| − / + | Selected task | Skip, with Undo / bring it back (⌘⌫ while typing in it) |
| D | Selected task | Add or change the due date |
| Tab / ⇧Tab | Task line | Nest / un-nest |
| ⇧↑ / ⇧↓ | Task | Move up / down |
| → / ⌘↓ | Selected task / while editing | Open details. → again goes to ••• |
| ← | Task with open details | Close them |
| ⌘V | Task, with a ticket's URL copied | Link the ticket |
| ⌘. | Section | Fold / unfold |
| / | Empty line | Template picker (→ preview, ↵ stamp) |
| ⌘↵ / ⌘⇧↵ | Note line | Make it a to-do in Today / pick a list |

## Customizing shortcuts

Every shortcut can be changed in Settings → Shortcuts: click one, then press the new keys. Esc cancels, ⌫ clears it. Shortcuts that work anywhere, or in the panel, need ⌘, ⌥ or ⌃. Margin refuses a key another command already uses, and the arrows, ↵, Esc, Tab, ⌫ and Space on their own, which always do what's listed above. The arrow next to a changed shortcut puts it back; **Reset all** puts back every one. ⌥↓ only works while the panel is closed; inside the panel it moves a task down, like ⇧↓.

## Menu bar

Margin also adds a small icon to the menu bar, with **Open Margin**, **Settings…** and **Quit Margin**. Use it if the notch is ever out of reach.
