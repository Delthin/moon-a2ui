# Vendored JSON Schema Validator

This package vendors the runtime source from [colmugx/json-schema 0.2.0](https://mooncakes.io/docs/colmugx/json-schema@0.2.0) (Copyright 2026 colmugx, Apache-2.0; see [LICENSE](LICENSE)). Upstream tests and benchmarks are omitted.

## Local Adaptations (`vendor.patch`)

- **Toolchain & doc-tests:** Updates deprecated `Set` methods for the supported MoonBit toolchains and adds a test-only self-import for doc examples.
- **Format assertion inside unions:** Adds the private `x-a2ui-assert-format` keyword so format validation participates in `anyOf` and `oneOf` branch selection (ordinary JSON Schema `format` remains an annotation by default).
- **A2UI identifiers:** Implements the private `a2ui-identifier` format (`XID_Start` or `_`, followed by `XID_Continue`) using `moonbit-community/unicode-data/xid`.

## Reproducing From Upstream Source

Extract `colmugx/json-schema 0.2.0`, create an empty destination directory, and run from the repository root:

```sh
moon run scripts/vendor-schema.mbtx /absolute/path/to/json-schema /absolute/path/to/empty-destination "$PWD/internal/jsonschema/vendor.patch"
```

The script requires `patch` and does not generate this `README.md`, `vendor.patch`, or `pkg.generated.mbti`. Review the generated files before replacing the active package.
