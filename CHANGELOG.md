# Changelog

## 0.2.2

- Build the Native and JavaScript SDK with MoonBit 1.0.0-rc3 or later. A2UI wire messages still use version `1.0`.
- The browser demo exports `request` using the current JavaScript library format. Run the Native demo with `--ephemeral` to use an available loopback port.
- Verify the official Lit renderer against both backends with `moon run --target js scripts/check-browser.mbtx` after building the demo. The check covers form recovery, the three-instance quote and task completion.

## 0.2.1

- Adding a property watcher no longer re-runs existing bindings or calls their host functions. Updates visit only watchers on the affected surface.
- Removing a property or metadata listener during notification cancels its pending callback. Recreating a surface during deletion keeps the new listeners separate.
- Component updates report changed metadata in message order and skip unchanged components.

## 0.2.0

- Run `moon run examples/roundtrip --target native` or `--target js` to try all three interactions in a terminal.
- `parse_wire_json` reads wrapped messages with the same 64-level nesting limit, duplicate-key rejection, and number preservation as the typed parsers.
- Repeated component IDs and ambiguous input bindings are rejected before they can overwrite state.
- Resuming an action no longer repeats completed effects or merges separate requests with identical arguments. Shared checks leave unrelated requests queued.
- Failed bindings clear only the affected property. Cancelled and deleted requests are removed before dispatch.

## 0.1.6

### Fixed

- The browser demo includes license and copyright notices for its bundled dependencies.
- Source packages include the notices for MoonBit runtime, regular expression, Unicode data, and simdutf dependencies.

## 0.1.3

### Fixed

- Source distributions now include the complete upstream license for the embedded JSON Schema Draft 2020-12 meta-schemas and identify BSD-3-Clause as the selected license.
- Modified vendored JSON Schema files carry file-level change notices, including the A2UI format-assertion changes.

## 0.1.2

### Fixed

- Renderer RPC validates all static nested function permissions before evaluating arguments, rejects undeclared outgoing calls, and returns protocol-specific failure codes.
- Root-level object and array templates resolve item bindings and input writes correctly, including escaped object keys.
- A failed action reports an execution error without preventing other actions waiting on the same RPC from completing.

## 0.1.1

### Fixed

- Concurrent actions waiting on a shared remote validation call now all resume when its response arrives.
- Schema validation errors preserve their field paths so callers can identify invalid properties.
- Native and JavaScript examples surface business validation messages consistently, and Native connection failures explain how to start the local service.

### Added

- Published release includes a tagged GitHub source archive and an independently installable Mooncakes package (`Delthin/moon_a2ui@0.1.1`).

## 0.1.0

### Added

- A2UI 1.0 agent and renderer messages, catalog validation, atomic surface state, JSON Pointer updates, and metadata extensions.
- Dynamic bindings, Basic functions, scoped template indices, bidirectional function calls, and resumable actions.
- Shared Native and JavaScript examples for form submission, deployment selection, and task progress, alongside the browser demo and documentation.
