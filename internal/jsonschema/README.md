# Vendored JSON Schema Validator

This package vendors the runtime source from [colmugx/json-schema 0.2.0](https://mooncakes.io/docs/colmugx/json-schema@0.2.0) (Copyright 2026 colmugx, Apache-2.0; see [LICENSE](LICENSE)). Upstream tests and benchmarks are omitted.

## Embedded Meta-Schema License

`builtin_metaschemas.mbt` also embeds nine JSON Schema Draft 2020-12 meta-schemas from [json-schema-org/json-schema-spec at add836e705c9a07434c467b6b90946ba45258a73](https://github.com/json-schema-org/json-schema-spec/tree/add836e705c9a07434c467b6b90946ba45258a73). The [source revision's license grant](https://github.com/json-schema-org/json-schema-spec/blob/add836e705c9a07434c467b6b90946ba45258a73/README.md#license) offers AFL or BSD; this distribution uses **BSD-3-Clause**. [JSON-SCHEMA-LICENSE](JSON-SCHEMA-LICENSE) reproduces the [upstream license text](https://github.com/json-schema-org/json-schema-spec/blob/main/LICENSE), including Copyright (c) 2022 JSON Schema Specification Authors, the redistribution conditions and the disclaimer.

Source redistributions must retain that copyright notice, the BSD conditions and the disclaimer. Binary redistributions containing these meta-schemas must reproduce them in the accompanying documentation or materials. The copyright holders' and contributors' names may not be used to endorse derived products without prior written permission.

## Local Adaptations (`vendor.patch`)

- **Toolchain & doc-tests:** Keeps compiled patterns and schemas opaque, uses the upstream `Set` methods unchanged, and adds a test-only self-import for doc examples.
- **Format assertion inside unions:** Adds the private `x-a2ui-assert-format` keyword so format validation participates in `anyOf` and `oneOf` branch selection (ordinary JSON Schema `format` remains an annotation by default).
- **A2UI identifiers:** Implements the private `a2ui-identifier` format (`XID_Start` or `_`, followed by `XID_Continue`) using `moonbit-community/unicode-data/xid`.
- **Attribution:** Marks each modified upstream source/configuration file, corrects the meta-schema license reference, and includes `JSON-SCHEMA-LICENSE` in regenerated copies. The embedded JSON documents are unchanged.

## Reproducing From Upstream Source

Extract `colmugx/json-schema 0.2.0`, create an empty destination directory, and run from the repository root:

```sh
moon run scripts/vendor-schema.mbtx /absolute/path/to/json-schema /absolute/path/to/empty-destination "$PWD/internal/jsonschema/vendor.patch"
```

The script requires `patch` and does not generate this `README.md`, `vendor.patch`, or `pkg.generated.mbti`. Review the generated files before replacing the active package.
