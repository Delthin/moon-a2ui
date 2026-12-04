# Development Conventions

## Architecture

- Keep protocol parsing, validation, and state transitions in MoonBit so Native and JavaScript share one implementation.
- Keep UI frameworks, transport protocols, and platform I/O outside the core package; examples consume the public root API.

## Protocol & Versioning

- Treat A2UI 1.0 schemas as the wire contract (`"version": "1.0"`), independent of the SDK package version.
- Validate untrusted messages and inputs before mutating surface state.

## Verification

- Use `moon ide doc` for API discovery and `.mbtx` scripts for repository automation.
- Test meaningful protocol boundaries across both `native` and `js`, run `moon fmt --check` and `moon info`, and review changes to `pkg.generated.mbti`.

## Documentation & Attribution

- Document actual supported behavior, installation, usage bounds, and security boundaries for users and maintainers.
- Preserve upstream copyright notices and attributions in [NOTICE](NOTICE) and dependency-local license files.
