# 0003 · Minimum macOS: 14 Sonoma

- **Status:** Accepted
- **Date:** 2026-12-02
- **Issue:** GGS-100 (applied in GGS-90)

## Decision

Margin requires macOS 14 Sonoma or later. `project.yml` and every package set the deployment target to 14.0.

## Why

- **Observation** (`@Observable`) is available from macOS 14, so view models don't need Combine.
- **`SMAppService.mainApp`** handles launch at login cleanly (macOS 13+).
- **Notch geometry:** `NSScreen.safeAreaInsets` and `auxiliaryTopLeftArea` / `auxiliaryTopRightArea` (macOS 12+) are all we need.
- Every notched MacBook (2021 and later) can run macOS 14, so 14 still covers almost everyone Margin is built for.

## Consequences

- APIs newer than macOS 14 need `if #available` checks with a fallback.
- Revisit when a newer API (for example a newer TextKit or SwiftUI feature) would remove a lot of code.
