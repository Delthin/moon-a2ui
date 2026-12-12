# Moon A2UI

[A2UI](https://github.com/a2ui-project/a2ui) is a JSON protocol for agent-driven interfaces: an agent emits declarative component trees and data models, a client renderer displays them, and structured user actions flow back to update the same interface.

**Moon A2UI** implements the **A2UI 1.0** protocol and client/agent runtime in pure MoonBit. The same library compiles to **Native** and **JavaScript** (`native` and `js` targets), enabling applications to build messages, validate catalogs, track surface state, evaluate reactive bindings, and route bidirectional function calls without coupling to a UI framework, model provider, or npm runtime.

[中文说明](README.zh-CN.md) · [Live Demo](https://delthin.github.io/moon-a2ui/) · [Mooncakes API](https://mooncakes.io/docs/Delthin/moon_a2ui@0.2.0) · [Runtime Guide](docs/runtime.md) · [Scenarios](docs/scenarios.md) · [Development](docs/development.md)

## How It Fits Together

```text
  Your Agent / App (MoonBit Native or JS)
    │  constructs Message / handles Action
    ▼
  Moon A2UI Core (Messages · Catalogs · SurfaceStore · Runtime)
    │  JSON wire messages ("version": "1.0")
    ▼
  Your Transport (HTTP · WebSocket · JS Bridge)
    ▼
  A2UI 1.0 Renderer (e.g. @a2ui/lit) ──► user Action / RPC JSON back to MoonBit
```

| Layer | Responsibility |
| --- | --- |
| **Moon A2UI** | Wire schema & catalog validation, atomic surface state, JSON Pointer updates, dynamic bindings, Basic functions, and bidirectional RPC correlation |
| **Your Application** | Transport framing, authentication, business authorization, model calls, and platform side effects (such as `openUrl`) |
| **A2UI Renderer** | Rendering components from A2UI 1.0 catalogs and emitting user actions or renderer function responses |

> **Versions & targets:** A2UI wire messages carry `"version": "1.0"`, independent of the SDK package version (`0.2.0`). Verified compilation targets are `native` and `js`.

## Installation

Use `moonc` 1.0.0-rc1 or later. Run `moon version --all` to check your compiler.

In your MoonBit application directory, install the SDK from Mooncakes:

```sh
moon add Delthin/moon_a2ui@0.2.0
```

Import the root package in your `moon.pkg`:

```text
import { "Delthin/moon_a2ui" @a2ui }
```

The SDK includes `parse_wire_json` and resumable actions. When you edit the SDK itself, place this repository next to your application and run `moon work init app moon-a2ui` from their parent directory.

## Quick Start

To try the three interactions in a terminal, download the [0.2.0 source package](https://github.com/Delthin/moon-a2ui/releases/tag/v0.2.0) and run these commands in the extracted module. Native requires a C toolchain; JavaScript requires Node.js.

```sh
moon update
moon run examples/roundtrip --target native
moon run examples/roundtrip --target js
```

Both runs confirm the project name, compute a monthly budget of ¥597 for three managed instances, and finish three protocol checks. [The example](examples/roundtrip/main.mbt) uses the declared input bindings and buttons and checks the rendered state against the application after each exchange.

To try the installed SDK in your own application, save this test in `greeting_test.mbt` next to the `moon.pkg` above and run `moon test --target native`. The app receives the button action and updates its label to `Hello, Ada`:

```mbt check
///|
test {
  let ui = @a2ui.Runtime::new()
  let create = @a2ui.Message::create_surface(
    "welcome",
    catalog_id=@a2ui.basic_catalog_id,
    components=[
      @a2ui.Component::new("root", "Button", properties={
        "child": "label",
        "action": {
          "event": {
            "name": "greet",
            "context": { "name": { "@path": "/name" } },
          },
        },
      }),
      @a2ui.Component::new("label", "Text", properties={
        "text": { "@path": "/label" },
      }),
    ],
    data_model={ "name": "Ada", "label": "Hello" },
  )
  ui.apply(@a2ui.Message::parse(create.to_json().stringify()))
  ui.validate_complete("welcome")
  guard ui.activate("welcome", "root", "2026-12-01T12:00:00Z")
    is Some(@a2ui.UserAction(event)) else {
    fail("expected button action")
  }
  let action = @a2ui.Action::parse(event.to_json().stringify())
  guard action.name == "greet" &&
    action.context() is { "name": String(name), .. } else {
    fail("unexpected action")
  }
  ui.apply(
    @a2ui.Message::update_data(
      action.surface_id,
      Json::string("Hello, " + name),
      path="/label",
    ),
  )
  assert_true(
    ui.component_properties("welcome", "label") is { "text": "Hello, Ada", .. },
  )
}
```

For a single message, use `Action::parse` or `RendererMessage::parse`. For a transport wrapper, use `parse_wire_json` first, then pass the extracted message to the corresponding `from_json` function. See the [Runtime Guide](docs/runtime.md) for reactive bindings, watchers, Basic functions, and bidirectional RPC.

## Core Capabilities & API Map

| Area | Key Types & Entry Points | What It Handles |
| --- | --- | --- |
| **Wire Messages** | `AgentMessage`, `RendererMessage`, `Message`, `Action`, `FunctionCall`, `FunctionResponse`, `RendererError` | Decodes and constructs all 6 agent-to-renderer and 4 renderer-to-agent A2UI 1.0 message families |
| **Surface State** | `SurfaceStore` | Multi-surface isolation, atomic rollback on invalid updates, JSON Pointer updates, progressive component refs with `validate_complete`, metadata/extensions, and `renderer_data_model` |
| **Catalogs & Capabilities** | `Catalog`, `CatalogRegistry`, `AgentCapabilities` | Embedded Basic Catalog (18 components), registered and consented inline catalogs, cross-catalog references, Unicode UAX #31 identifiers, and schema validation without network fetches |
| **Reactive Runtime & RPC** | `Runtime`, `EvaluationContext`, `Evaluation` | Absolute/scoped `@path` bindings, template `@index`, Basic functions, property watchers, bidirectional `callAgentFunction`/`callRendererFunction`, resumable actions, and host activation boundaries |

Use `Message` + `Action` + `SurfaceStore` when an agent only needs typed message construction, catalog validation, and surface state snapshots; use `Runtime` + `AgentMessage` / `RendererMessage` when you also evaluate bindings, run checks, watch properties, or handle bidirectional function calls.

Key protocol defaults and bounds:
- JSON text parsing rejects duplicate keys, caps nesting depth at 64, and preserves number literals across wire round-trips (numeric Basic functions compute with `Double`).
- Data updates use path replacement rather than deep object merge; `null` deletes an object field, keeps an array slot `null`, or resets the root to `{}`. JSON Pointer supports `~0`/`~1` and bounds array growth at index 10,000.
- Basic formatting uses `en-US`; regular expressions use the bounded A2UI safe subset.

## Interactive Demo

Open the [Live Demo](https://delthin.github.io/moon-a2ui/) to run three shared MoonBit scenarios rendered with the official `@a2ui/lit` renderer (the demo UI is in Simplified Chinese; no model service or API key is required):

| Scenario | UI Tab | What It Demonstrates |
| --- | --- | --- |
| **Project Name Form** | `信息填写` | Structured input binding, empty-name validation, and in-place surface update |
| **Deployment Budget** | `方案选择` | `ChoicePicker` + `Slider` action context computing an example monthly estimate |
| **Protocol Checks** | `任务跟踪` | Template list + `@checks` executing message round-trip, catalog rejection, and cycle rejection |

![Native deployment-budget scenario](docs/images/native-plans.png)

### Run Native and JavaScript Locally

Clone the repository and build both targets from the repository root:

```sh
git clone --branch v0.2.0 https://github.com/Delthin/moon-a2ui.git
cd moon-a2ui
moon update
moon build examples/browser --target js --release
moon build examples/native --target native --release
```

Start the Native HTTP service (`127.0.0.1:4180`) in one terminal (runs without Node.js):

```sh
./_build/native/release/build/examples/native/native.exe
```

In another terminal, build and preview the browser UI from `examples/browser` (requires Node.js and npm):

```sh
cd examples/browser
npm ci
npm run build
npm run preview
```

Open `http://127.0.0.1:4178` and switch between **JavaScript** (runs the compiled MoonBit JS module in-browser) and **Native** (proxies requests to `127.0.0.1:4180`). Open `http://127.0.0.1:4178/?backend=native` to start directly on Native without downloading the MoonBit JS engine. See the [Scenario Walkthrough](docs/scenarios.md) for expected inputs and outputs.

## Repository Layout

| Path | Role |
| --- | --- |
| `/` (`*.mbt`) | Core A2UI 1.0 protocol, catalog validation, `SurfaceStore`, and `Runtime` library |
| `examples/roundtrip` | Run all three interactions from the terminal on either target |
| `examples/form` | Shared form-session example consumed by the scenario runner |
| `examples/scenarios` | Shared three-scenario session engine compiled for both Native and JS |
| `examples/native` | Standalone MoonBit Native HTTP service (`127.0.0.1:4180`) |
| `examples/browser` | Vite + `@a2ui/lit` browser demo and JS ESM bridge |
| `bench` | Micro-benchmark comparing MoonBit Native, MoonBit JS, and `@a2ui/web_core` |
| `conformance` | Runner checking pinned official A2UI 1.0 fixture groups |
| `internal/*` | Vendored `jsonschema`, bounded `safe_regex`, `interpolation`, and `formatting` |
| `docs/` | [Runtime Guide](docs/runtime.md), [Scenarios](docs/scenarios.md), and [Development Guide](docs/development.md) |

## Security Notes

- The browser example pins `@a2ui/lit 0.16.0` / `@a2ui/web_core 0.16.1`, which depend transitively on Zod 3 ([GHSA-mrhx-c7xc-m3w5](https://github.com/advisories/GHSA-mrhx-c7xc-m3w5)).
- To contain this in the example, `examples/native` binds to loopback (`127.0.0.1:4180`), checks request origins, and caps request bodies at 64 KiB, while `examples/browser` serves only fixed scenarios and validates response size, depth, collection length, and node count before handing packets to the renderer.
- Accepting arbitrary remote A2UI messages or catalogs in a browser application requires resolving the upstream Zod 3 dependency first. The MoonBit core library itself has no npm dependencies.

## Source and License

- Wire contract and Basic Catalog follow [A2UI 1.0](https://github.com/a2ui-project/a2ui/tree/780bb6f0803d90a237d47e9bf733d3389680968f/specification/v1_0) (`Apache-2.0`).
- JSON Schema validation vendors and adapts `colmugx/json-schema 0.2.0` (`Apache-2.0`; see [internal/jsonschema/README.md](internal/jsonschema/README.md)).
- Safe regex, expression interpolation, and `en-US` formatting follow the pinned A2UI reference; currency symbols derive from Unicode CLDR 48.0 (`Unicode-3.0`).
- Full attribution is in [NOTICE](NOTICE). Moon A2UI is licensed under [Apache-2.0](LICENSE).
