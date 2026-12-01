# Development conventions

- Keep protocol parsing and state transitions in MoonBit. Examples consume the same public API.
- Use A2UI 1.0 schemas as the wire contract. Keep JSON property names and protocol version distinct from SDK versions.
- Keep UI frameworks and I/O outside the core package. Validate untrusted messages before changing state.
- Use `moon ide doc` for API discovery and `.mbtx` for automation.
- Test meaningful protocol boundaries, run `moon fmt` and `moon info`, and review generated public interfaces.
- Document actual supported behavior, installation, usage and source attribution. Preserve upstream notices.
