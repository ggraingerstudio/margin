# Margin

**To-dos and notes in a panel that grows out of your MacBook notch.** One keystroke away, no required fields, and it points to your tickets instead of replacing them.

> **Status: Developer preview.** Margin is under active development and not ready for daily use. Expect breaking changes and data resets.

<!-- Screenshot: export "Margin / Home" (Figma node 24:1696) to docs/images/home.png and uncomment.
![Margin's Home panel open under the notch](docs/images/home.png)
-->

## What it is

- **No main window.** Every screen is a state of the notch panel. Click the notch, or press ⌥Space from anywhere.
- **A to-do is just a line.** Type "Call dentist tmrw 4pm #personal !high" and Margin parses the date, list and priority.
- **Tab makes a hierarchy.** Any list can be saved as a template and stamped out again with `/`.
- **Notch dots.** Up to five dots under the notch show what's next: red for overdue, yellow for next, gray for the rest.
- **Local and private.** One SQLite file on your Mac, a local MCP server for AI apps you allow, and no telemetry.

## Requirements

- macOS 14 Sonoma or later
- To build: Xcode 27 or later (full Xcode, not only the Command Line Tools), [XcodeGen](https://github.com/yonaskolb/XcodeGen) and Homebrew

## Build from source

```sh
git clone https://github.com/ggraingerstudio/Margin.git
cd Margin
make bootstrap   # installs XcodeGen if needed and generates Margin.xcodeproj
make build       # builds the app
make test        # runs the package tests
make run         # builds and launches Margin
```

To sign with your own team, copy `Config/Local.xcconfig.example` to `Config/Local.xcconfig` and set `DEVELOPMENT_TEAM`. That file is gitignored.

The core logic in `Packages/MarginKit` uses Foundation only, so its tests also run on Linux with `swift test`.

## Project layout

| Path | What it holds |
| --- | --- |
| `Packages/MarginKit` | Models, capture parser, dot ranking, templates. Foundation only. |
| `Packages/MarginStore` | GRDB database, migrations, FTS5 search |
| `Packages/MarginDesign` | Tokens generated from Figma, fonts, button styles, motion |
| `Packages/MarginMCP` | Local MCP server and per-app permissions |
| `App/` | The Margin app target (panel, notch, screens, hotkey, menu bar item) |
| `docs/` | Product spec, decision records, walkthrough frames |

## Contributing

See [CONTRIBUTING.md](CONTRIBUTING.md). Coding agents should start with [AGENTS.md](AGENTS.md).

## License

[MIT](LICENSE). Bundled fonts are under the SIL Open Font License; their licenses ship alongside them.
