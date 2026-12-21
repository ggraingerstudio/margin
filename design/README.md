# Design tokens

`tokens.json` is the single source for Margin's colors, type, sizes and motion in code.
`make tokens` turns it into `Packages/MarginDesign/Sources/MarginDesign/Tokens.generated.swift`.
CI fails if the generated file is out of date.

## Where the values come from

- **Colors, fonts, type styles, `radius/sm`, `radius/md`:** Figma variables and text styles in
  file `K6eCEtowjaUis7yOXpXHqu`, read with the Figma MCP `get_variable_defs` tool on the nodes
  listed under `source.nodes`. The Figma REST variables API needs an Enterprise plan, so the
  snapshot is refreshed by hand (or by an agent with the Figma MCP) and committed.
- **Every other size and all motion values:** not Figma variables. Each entry has a `source`
  field naming the Figma component or spec section it was measured from.

## Refreshing from Figma

1. Run `get_variable_defs` on each node in `source.nodes`.
2. Update `color`, `fontFamily` and `type` in `tokens.json`, and set `source.fetched` to today.
3. Run `make tokens` and commit both files.

## Fonts

Funnel Display, Funnel Sans and Sometype Mono ship as variable fonts in
`Packages/MarginDesign/Sources/MarginDesign/Fonts/`, each with its SIL Open Font License 1.1 text.
None of them contain the ⌘ ⌥ ⇧ ↵ glyphs, so `Keycap` always uses the system font.
