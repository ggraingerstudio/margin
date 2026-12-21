# Contributing to Margin

Thanks for helping. Margin is a small, opinionated app, so please read this before opening a pull request.

## Before you start

- Work is tracked in Linear. Each pull request covers **one issue**. If there's no issue for what you want to change, open a GitHub issue first so we can agree on scope.
- Behavior and scope come from [`docs/SPEC.md`](docs/SPEC.md). Visuals come from the Figma file linked in [`AGENTS.md`](AGENTS.md). If the code, the spec and Figma disagree, open an issue rather than guessing.
- Margin's product rules: one keystroke away, no required fields, Tab makes a hierarchy, and it points to tickets rather than replacing them. Changes that break these are unlikely to be merged.

## Setup

```sh
make bootstrap
make build
make test
```

You need macOS 14+, Xcode 27+ (full Xcode, not only the Command Line Tools) and Homebrew. `Packages/MarginKit` also builds and tests on Linux.

## Branches and commits

- Branch from `main` using the Linear branch name, e.g. `yourname/ggs-123-short-title`.
- Keep commits focused. Mention the issue ID (e.g. `GGS-123`) in the PR title.
- `main` must always build. CI must pass before merge.

## Pull requests

Fill in the PR template: the Linear issue, what changed, how you tested it, and a screenshot or screen recording for any UI change.

## Code rules

- `MarginKit` imports Foundation only. No AppKit, SwiftUI or GRDB.
- Never edit a shipped database migration; add a new one.
- Never hand-edit `Margin.xcodeproj`. Change `project.yml` and run `make bootstrap`.
- Never hand-edit `Tokens.generated.swift`; run `make tokens`.
- Never commit secrets, signing certificates, provisioning profiles or `Local.xcconfig`.
- Dependencies must have permissive licenses (MIT, BSD, Apache-2.0). **No GPL code**, including from projects we read for reference such as boring.notch.

## Conduct

This project follows the [Code of Conduct](CODE_OF_CONDUCT.md). Report security problems as described in [SECURITY.md](SECURITY.md), not in public issues.

By contributing, you agree your contributions are licensed under the [MIT License](LICENSE).
