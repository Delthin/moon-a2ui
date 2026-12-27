# Development & Maintenance Guide

Core protocol parsing, validation, and state behavior must remain shared between the `native` and `js` targets.

## Prerequisites & Toolchains

- **MoonBit:** Use `moonc` 1.0.0-rc3 or newer. CI uses `1.0.0-rc3+59b6157b9` (`moon 0.1.20261218`). If using a pinned toolchain installation, set `MOON_HOME` to its root and prepend `$MOON_HOME/bin` to `PATH`.
- **Node.js:** `25.9.0` (used by `examples/browser` and the TypeScript reference benchmark).
- **Unix tools:** `mktemp`, `unzip`, `curl`, and `patch` (used by packaging, demo verification, and schema-maintenance scripts).

## Standard Checks

Run targeted package tests while iterating, then run the full check sequence from the repository root before packaging:

```sh
moon fmt --check
moon check --target native --deny-warn
moon check --target js --deny-warn
moon test --target native
moon test --target js
moon test --target native --release
moon test --target js --release
moon run examples/roundtrip --target native
moon run examples/roundtrip --target js
moon info --target native
moon info --target js
moon run --target native scripts/sdk-smoke.mbtx
```

CI runs the SDK on Ubuntu and macOS. To check the built UI with the official Lit renderer, run from the repository root with port 4178 free. The test launches headless Edge by default; set `BROWSER_CHANNEL=chrome` for an installed Google Chrome. It starts its own Native server on a temporary loopback port and closes both servers on exit.

```sh
moon build examples/native --target native --release
moon build examples/browser --target js --release
npm ci --prefix examples/browser
npm run build --prefix examples/browser
moon run --target js --deny-warn scripts/check-browser.mbtx
```

Both backends must recover from an empty form submission, render the same ¥597 quote from the actual button action, and complete all three tasks.

With the local Native service (`./_build/native/release/build/examples/native/native.exe`) running on `127.0.0.1:4180`, verify business error handling and recovery:

```sh
moon run --target native scripts/check-native-demo.mbtx
```

## Automation Scripts

| Script | Arguments | Purpose & Requirements |
| --- | --- | --- |
| `scripts/sdk-smoke.mbtx` | *(none)* | Packages module to `_build/verified-sdk`, extracts into a temp dir (respects `TMPDIR`), and runs independent Native & JS consumers; requires `mktemp` and `unzip` |
| `scripts/registry-smoke.mbtx` | `<VERSION>` | Verifies unauthenticated `moon add Delthin/moon_a2ui@<VERSION>` in an isolated `HOME` on Native & JS; requires `MOON_HOME` |
| `scripts/check-native-demo.mbtx` | *(none)* | Checks `400` business-error formatting and recovery against `http://127.0.0.1:4180/api`; requires running `native.exe` and `curl` |
| `scripts/benchmark.mbtx` | `[ITERATIONS WARMUP SAMPLES]` | Runs Native, MoonBit JS, and `@a2ui/web_core 0.16.1` benchmarks (defaults: `3000 300 5`) |
| `scripts/check-conformance.mbtx` | `<CASES_DIR> <RESULTS_JSON>` | Runs `conformance` on pinned official A2UI 1.0 fixtures and writes a JSON report |
| `scripts/embed-schemas.mbtx` | `<UPSTREAM_ROOT> <OUTPUT_FILE>` | Regenerates embedded verbatim schemas and the Basic Catalog from a pinned A2UI checkout |
| `scripts/vendor-schema.mbtx` | `<SOURCE_DIR> <DEST_DIR> <ABS_PATCH>` | Reproduces `internal/jsonschema` runtime files from `colmugx/json-schema` using `patch` |

## Official Protocol Fixture Check

Check out the pinned A2UI commit linked in the [README](../README.md#source-and-license), then pass its `specification/v1_0/test/cases` directory and an output report path:

```sh
moon run scripts/check-conformance.mbtx /path/to/a2ui/specification/v1_0/test/cases /path/to/results.json
```

Scope of `conformance`:
- Validates four official JSON schema groups (`agent_to_renderer.json`, `renderer_to_agent.json`, `catalog_definition.json`, `agent_capabilities.json`) plus `contact_form_example.jsonl`.
- Checks component definitions and directional function calls (`Caller::Agent` vs `Caller::Renderer`) against the Basic Catalog; for the official RPC fixture groups, it aliases `testing_catalog.json` to `basic_catalog_id` without modifying test inputs or expected validity.
- Applies the four contact-form messages in order, checks the bound first name and surface deletion, and exits nonzero on missing fixtures, unexpected validity, or unsupported groups.

## Reproduce the Performance Comparison

Install locked dependencies in `examples/browser` (`npm ci`) first, then run from the repository root:

```sh
moon run scripts/benchmark.mbtx 30000 10000 7
```

Arguments specify measured iterations, warm-up iterations, and sample count. MoonBit Native, MoonBit JavaScript, and the TypeScript reference (`bench/official.mjs` using `@a2ui/web_core 0.16.1`) parse the same JSON strings, apply the same data updates and component replacements on a two-node surface, reject an invalid component, and verify final state. Avoid concurrent builds during sampling and record all samples.

## Verify a Published Module

After publishing a release to Mooncakes, verify clean installation in an unauthenticated profile:

```sh
MOON_HOME=/path/to/moonbit-toolchain moon run --target native scripts/registry-smoke.mbtx 0.2.1
```

The script verifies `moon whoami` is unauthenticated inside a temporary `HOME`, installs the requested version from Mooncakes, executes Native and JavaScript consumers, and cleans up the temporary workspace.

## Refresh Upstream Definitions

- `scripts/embed-schemas.mbtx` refreshes `schemas_generated.mbt` from a pinned A2UI checkout while preserving upstream copyright headers and [NOTICE](../NOTICE) attributions.
- [internal/jsonschema/README.md](../internal/jsonschema/README.md) documents the vendored JSON Schema validator and how to replay `vendor.patch`. Update behavioral checks whenever updating upstream sources rather than editing downloaded `.mooncakes` caches.
