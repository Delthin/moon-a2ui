# Vendored JSON Schema validator

This package contains runtime source from [colmugx/json-schema 0.2.0](https://mooncakes.io/docs/colmugx/json-schema@0.2.0), copyright 2026 colmugx, under Apache-2.0. The upstream license is in `LICENSE`. Upstream tests and benchmarks are not included.

The local version updates deprecated `Set` methods for the pinned MoonBit toolchain and adds a test-only self-import for the documentation examples. The A2UI adapter can insert the private `x-a2ui-assert-format` keyword so format validation participates in `anyOf` and `oneOf` branch selection. The private format `a2ui-identifier` uses Unicode XID_Start (or `_`) for the first code point and XID_Continue for the rest, using `moonbit-community/unicode-data/xid`. Ordinary JSON Schema `format` remains an annotation by default.

To reproduce the imported runtime files, extract the fixed upstream package, create an empty destination directory, and run from the repository root:

```sh
moon run scripts/vendor-schema.mbtx /absolute/path/to/json-schema /absolute/path/to/empty-destination "$PWD/internal/jsonschema/vendor.patch"
```

The script requires `patch` and does not generate this README, the patch file, or the package interface. Inspect the generated files before replacing the active package.
