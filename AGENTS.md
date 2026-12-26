# tana — repository guide

`tana` is a Flutter app for tracking personal expenses, subscriptions, and preorders, not a budgeting app. Always spell the product name `tana`, including in UI copy. `lib/` contains the Dart app; `android/` and `ios/` contain the platform runners. Do not add IDE-specific configuration unless requested.

## UI and UX

Before changing layout, visual tokens, navigation, copy, settings, or monthly totals, read the relevant sections of [DESIGN.md](DESIGN.md). It defines the accepted Shelf design and the UI behavior to preserve. Keep the specification and implementation aligned when an approved change alters that contract. The local HTML under `docs/prototypes/` is an optional visual reference, not a runtime dependency; `docs/` is ignored and may be absent from a checkout.

## Graft — repository context graph

Use Graft first for code discovery and change scoping. Use the exposed Graft MCP tools when available; the CLI equivalents are:

| Task | Command |
| --- | --- |
| Orient yourself in the repository | `graft map` |
| Locate behavior or definitions | `graft ask "<question or symbol>" --source` |
| Inspect a known file’s symbols | `graft skeleton <file>` |
| Find callers or all indexed literal matches | `graft callers <symbol>` or `graft grep "<literal>"` |

Ranked hits are not exhaustive. Read the exact source spans for missing detail; fall back to targeted source search for files or languages the index does not cover. After substantial code changes, refresh the local graph with `graft build`. Do not commit `graft/`.

## Verification

Use `flutter analyze` for Dart changes. Run the relevant Flutter tests when behavior changes and verify the actual mobile surface for UI changes; use the acceptance cases in `DESIGN.md`. Report the checks actually run and any platform or tooling limits. After significant implementations, keep any learning notes short, in French, and local under `docs/learning/`.
