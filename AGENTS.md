# AGENTS.md

Instructions for coding agents (Claude Code, Codex, Cursor and others) working on Margin. Humans: see [CONTRIBUTING.md](CONTRIBUTING.md).

Margin is a native macOS to-do and notes app that lives in a panel growing out of the MacBook notch. There is no main window. Read [`docs/SPEC.md`](docs/SPEC.md) before starting any issue.

## Sources of truth

| Question | Answer comes from | Rule |
| --- | --- | --- |
| How should it look or move? | Figma (below) | **Figma wins on visuals.** |
| How should it behave? What's in scope? | [`docs/SPEC.md`](docs/SPEC.md) | **The spec wins on behavior.** |
| What should I work on? | Linear, project "Margin", team GGS | **One issue per PR.** |
| Which issue builds a feature? Where do Figma, trailer and spec disagree? | [`docs/FEATURES.md`](docs/FEATURES.md) | Decisions there (and in `docs/decisions/`) win over older spec text until the spec is re-exported. Anything under "Still open": ask, don't pick a side in code. |
| What are the shortcuts? Where does each screen live? | [`docs/MANUAL.md`](docs/MANUAL.md), [`docs/IA.md`](docs/IA.md) | Derived from the spec and Figma. If they disagree with the spec, the spec wins and the manual gets fixed. |
| Why was X chosen? | [`docs/decisions/`](docs/decisions) | Add a record when you make a lasting choice. |
| How should an animation, hover or press feel? | Walkthrough trailer ([`docs/walkthrough/`](docs/walkthrough), Figma `103:6790`) | **Reference for motion and interaction feel only.** It isn't 1:1 with the app: never take behavior or scope from it. |

Sharing (L6) and other post-1.0 features are out of scope until their milestone. Don't build for them early.

If the code, the spec and Figma disagree, stop and ask (or open an issue). Don't guess.

## Commands

```sh
make bootstrap   # install XcodeGen if needed, generate Margin.xcodeproj
make build       # xcodebuild the app (Debug) into build/DerivedData
make test        # swift test for every package in Packages/
make test-kit    # MarginKit tests only (fast)
make test-linux  # MarginKit tests in a swift Docker container
make run         # build, quit any running Margin, launch the new build
make tokens      # regenerate MarginDesign tokens from Figma (GGS-102)
make clean
```

Building the app and running tests needs **full Xcode** (27.x), not only the Command Line Tools: the Swift Testing and SwiftUI macro plugins ship with Xcode. Point the tools at it with `sudo xcode-select -s /Applications/Xcode.app`.

Before you open a PR: `make test` passes, `make build` succeeds, and for UI work you ran the app (`make run`) and compared it with the Figma frame.

## Module boundaries

| Module | Path | May import | Holds |
| --- | --- | --- | --- |
| `MarginKit` | `Packages/MarginKit` | **Foundation only** | Models, capture parser, dot ranking, template stamping, outline ops |
| `MarginStore` | `Packages/MarginStore` | MarginKit, GRDB | Database, migrations, FTS5 search, observation, undo log |
| `MarginDesign` | `Packages/MarginDesign` | SwiftUI | Generated tokens, fonts, button styles, motion curves |
| `MarginMCP` | `Packages/MarginMCP` | MarginStore, MCP Swift SDK | Local MCP server, tools, per-app permissions |
| `Margin` app | `App/` | All of the above, AppKit, KeyboardShortcuts | Panel, notch geometry, screens, hotkey, menu bar item |
| `margin-mcp` | (not yet created) | MarginMCP | stdio bridge |

- `MarginKit` must never import AppKit, SwiftUI, Combine or GRDB. Its tests run on Linux in CI.
- Put logic in `MarginKit` whenever it can be pure: parsing, ranking, ordering, date resolution. Views stay thin.
- Dependencies point downward only: Kit ← Store ← MCP ← App. Design is a leaf used by the App.

## Project file

- `Margin.xcodeproj` is **generated** from `project.yml` and gitignored. Never edit it or `App/Info.plist` by hand. Change `project.yml`, then `make project`.
- Add Swift files under `App/Sources` or a package's `Sources/`; XcodeGen and SwiftPM pick them up.
- New dependencies: permissive licenses only (MIT, BSD, Apache-2.0). **No GPL code**, including from boring.notch. Add the MCP SDK only in GGS-126 and Sparkle only in GGS-128.

## Code style

- Swift 6 language mode with strict concurrency. UI types are `@MainActor`. No `@unchecked Sendable` or `nonisolated(unsafe)` without a comment saying why.
- SwiftUI views hosted in AppKit. AppKit for the panel, status item, hotkey and window level.
- Tests use Swift Testing (`import Testing`, `@Test`, `#expect`), not XCTest.
- Every user action goes through the `Command` type so ⌘Z works (spec § Data model).
- Never edit a shipped database migration; add a new one.
- Colors, sizes and fonts come from `MarginDesign` tokens. No hex literals or magic numbers in views. Never edit `Tokens.generated.swift` by hand.
- Name views and styles after their Figma components (`TodoRow`, `NotchView`, `PanelView`, `MarginButtonStyle`, `Icon`) and match variant names.
- Accessibility labels on every control. Respect Reduce Motion.
- Keep comments for the why. Small files, one type per file where it helps.

## Workflow for one issue

1. Pick the issue in Linear and move it to **In Progress**.
2. Branch from `main` with Linear's branch name, e.g. `johnggrainger/ggs-91-notch-panel-nspanel-that-sits-exactly`.
3. Read the issue (including its **Agent notes**), the matching spec section and the linked Figma frames.
4. Implement. Run `make test` and `make build`; run the app for UI work.
5. Open a PR titled `GGS-123: …` using the PR template. Attach a screenshot or recording for UI changes. CI must pass.
6. A human reviews and merges; Linear moves the issue to Done.

Keep PRs to the issue's scope. Note follow-ups in the PR description instead of doing them.

## Never

- Commit secrets, `.env` files, signing certificates, provisioning profiles, notarization keys or `Config/Local.xcconfig`.
- Commit `Margin.xcodeproj`, `build/` or `.build/`.
- Copy code from GPL projects.
- Add telemetry or any network call that leaves the Mac. The one exception is Send feedback, only after the person presses Send ([0009](docs/decisions/0009-feedback.md)). The MCP server binds to `127.0.0.1` only.
- Add a required field or a main window. See the four opinions in the spec.

## Figma

File: [Margin](https://www.figma.com/design/K6eCEtowjaUis7yOXpXHqu/Margin) · file key `K6eCEtowjaUis7yOXpXHqu`

Use the Figma MCP (`get_design_context`, `get_screenshot`, `get_variable_defs`) with these node IDs.

| Pages | Node |
| --- | --- |
| Foundations (variables: color, size, type) | `1:3` |
| Components (Notch, Panel, Todo, Buttons, Icons, Logo) | `1:5` |
| Concept UI | `1:7` |

| Screen group (sections on Concept UI) | Node |
| --- | --- |
| Home (quick actions + home, H1–H3) | `44:1581` |
| Lists (L1–L6) | `44:1582` |
| Notes (N1–N4) | `44:1583` |
| Notch dots — motion (frames A–M) | `41:2431` |
| Concepts | `9:2661` |

Individual frame links for each flow (H1.1, L2.1, motion frame A and so on) are in [`docs/SPEC.md`](docs/SPEC.md) next to the behavior they illustrate.

## Linear

Project: [Margin](https://linear.app/swearwords/project/margin-00bd55425c90) (team GGS). Milestones M0 Repo & agent setup → M1 Design & brand → M2 Notch shell → M3 Data, Home & capture → M4 Lists & Notes → M5 Notch dots & motion → M6 Templates, Settings & MCP → M7 1.0 release → Later.

Cloud-friendly issues (pure `MarginKit`, no Mac needed): GGS-106 parser, GGS-119 ranking engine, the stamping half of GGS-124.
