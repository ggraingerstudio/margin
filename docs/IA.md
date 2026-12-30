# Information architecture

Where everything in Margin lives and how you move between it. For what each screen does, see the [user manual](MANUAL.md). For which issue builds it, see the [feature map](FEATURES.md).

> How you get in follows [decision 0005](decisions/0005-quick-actions-and-shortcuts.md): hover the notch for Quick actions, click the notch for the last page, or press ⌥Space for Home.

## States and how you move between them

```mermaid
flowchart LR
    closed(["Closed<br/>chin: dots or logo"])
    quick(["Quick actions<br/>Lists · Logo · Notes"])
    subgraph panel [Panel]
        home["Home"]
        lists["Lists"]
        notes["Notes"]
        last["Last page shown"]
    end
    closed -- "hover 500 ms or ⌥↓" --> quick
    closed -- "click notch or chin" --> last
    closed -- "⌥Space" --> home
    closed -. "trackpad gesture, later" .-> quick
    quick -- Lists --> lists
    quick -- Logo --> home
    quick -- Notes --> notes
    quick -- "Esc, click away" --> closed
    panel -- "Esc, click outside, click notch, ⌥Space" --> closed
```

- **Closed:** the chin, showing up to 5 dots or the Margin mark.
- **Quick actions:** the Float Lists, logo and Notes buttons under the chin.
- **Panel:** the nav row plus one page.
- **Hover:** shows Quick actions after 500 ms. It can be turned off in Settings.
- **Click on the notch:** opens the last page shown (Home on first open).

## Screens

```mermaid
flowchart TD
    notch["Notch + chin<br/>dots or logo"]
    quick["Quick actions<br/>Lists · Logo · Notes"]
    menubar["Menu bar item<br/>Open · Settings · Quit"]
    nav["Nav row<br/>Search · Lists · Home · Notes · Settings"]

    notch -- "hover 500 ms" --> quick
    notch -- "click" --> nav
    notch -- "⌥Space" --> home
    quick --> nav
    menubar --> nav

    nav -- "⌘2 / logo" --> home
    nav -- "⌘1" --> lists
    nav -- "⌘3" --> notes
    nav -- "⌘F" --> search
    nav -- "⌘," --> settings

    subgraph HomePage [Home]
        home["Home dashboard"]
        capture["Capture field<br/>chips · ↵ to-do · note"]
        upnext["Up next, top 5"]
        recent["Recent and pinned notes"]
        homelists["Lists with progress"]
        home --- capture & upnext & recent & homelists
        firstrun["First run"]
        alldone["All clear"]
        home -. state .- firstrun & alldone
    end

    subgraph ListsPage [Lists]
        lists["Lists index<br/>Today · lists · templates"]
        newlist["New list"]
        list["List detail<br/>outline · sections · Done today"]
        details["Task details, inline<br/>note · due · priority · links"]
        picker["Template picker, inline<br/>/ · → preview · ↵ stamp"]
        listmore["List More menu<br/>Save as template · …"]
        rowmore["Row More menu<br/>GGS-161"]
        lists --> newlist --> list
        lists --> list
        list --> details
        list --> picker
        list --> listmore
        list --> rowmore
    end

    subgraph NotesPage [Notes]
        notes["Notes index<br/>search · pinned · recent"]
        newnote["New note"]
        note["Note editor<br/>Markdown · tags · links"]
        promote["Line to to-do<br/>⌘↵ Today · ⌘⇧↵ pick list"]
        notemore["Note More menu<br/>pin · tag · move · all lines · link · delete"]
        notes --> newnote --> note
        notes --> note
        note --> promote
        note --> notemore
    end

    subgraph SearchPage [Search]
        search["Search<br/>notes + to-dos · # for tags"]
    end

    subgraph SettingsPage [Settings]
        settings["Settings<br/>General · Notch · Connections · Permissions · About"]
        connect["Connect an AI app<br/>config · status · permissions"]
        settings --> connect
    end

    upnext --> list
    homelists --> list
    recent --> note
    search --> list
    search --> note
    promote -. adds dot .-> notch
```

## Where content lives

| Thing | Lives in | Also shows in |
| --- | --- | --- |
| A task | One list (Today by default) | Up next and a dot, if it's in the top 5; Search |
| Today | A built-in list that always exists | First on the Lists page |
| Up next | Computed: Today's order, plus due-today and overdue tasks from other lists | Home and the chin dots |
| A note | Notes | Recent notes on Home; Pinned on Home and Notes; Search |
| A promoted note line | The note **and** a list, linked | Checking either one checks both |
| A template | The Templates section of Lists | The `/` picker in any list |
| AI-added items | Wherever the AI app put them | A "from Claude" label on the row |
| Settings | Settings | The menu bar item opens it too |

## Back and close

- **Back:** the back button on a list or note returns to that page's index.
- **Esc:** closes an open task detail first, then closes the panel. The spec doesn't yet say whether Esc should also leave a list or note before closing the panel.
- **Switching pages:** GGS-104's router keeps a stack per page. Whether each page remembers its place when you switch away and come back is still to be decided in that issue.
