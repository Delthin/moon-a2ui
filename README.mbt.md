# Moon A2UI

Build A2UI 1.0 interfaces and process their state in MoonBit. The same library compiles to Native and JavaScript, so an agent can construct messages, validate catalogs, evaluate bindings and handle user actions without depending on a UI framework or model provider.

[中文说明](README.zh-CN.md) · [Live demo](https://delthin.github.io/moon-a2ui/) · [Mooncakes API](https://mooncakes.io/docs/Delthin/moon_a2ui@0.1.0)

## Install

Use MoonBit `0.1.20261117` / moonc `v0.10.21+06da1ed44`. In your application directory:

```sh
moon add Delthin/moon_a2ui@0.1.0
```

Import the root package in your application’s `moon.pkg`:

```moonbit
import { "Delthin/moon_a2ui" @a2ui }
```

For source development, place this checkout beside your application and run `moon work init app moon-a2ui` from their parent directory.

## Create and update an interface

A catalog defines the component properties that a renderer understands. This example binds a Text component to the surface's data model:

```mbt check
///|
test {
  let runtime = @a2ui.Runtime::new()
  let message = @a2ui.Message::create_surface(
    "greeting",
    catalog_id=@a2ui.basic_catalog_id,
    components=[
      @a2ui.Component::new("root", "Text", properties={
        "text": { "@path": "/greeting" },
      }),
    ],
    data_model={ "greeting": "Hello" },
  )
  runtime.apply(message)
  runtime.apply(
    @a2ui.Message::update_data("greeting", "你好", path="/greeting"),
  )
  assert_true(
    runtime.component_properties("greeting", "root") ==
    ({ "text": "你好" } : Json),
  )
}
```

Send `message.to_json().stringify()` through your transport to an A2UI renderer. Decode an incoming user action with `Action::parse`, validate its business inputs, and return further `Message` values. The [runtime guide](docs/runtime.md) covers functions, reactive bindings and bidirectional calls.

## Try Native and JavaScript execution

Open the [live demo](https://delthin.github.io/moon-a2ui/) to confirm a project name, calculate a deployment budget, or advance a protocol-check task. The hosted version executes in your browser. Follow the [scenario walkthrough](docs/scenarios.md) to run the same operations through Native. Both targets use the shared MoonBit scenario implementation and the official Lit renderer.

![Native deployment-budget scenario](docs/images/native-plans.png)

Clone the source, then build the shared JavaScript engine and the Native service from the repository root:

```sh
git clone https://github.com/Delthin/moon-a2ui.git
cd moon-a2ui
moon update
```

```sh
moon build examples/browser --target js --release
moon build examples/native --target native --release
```

Start the Native service in one terminal:

```sh
./_build/native/release/build/examples/native/native.exe
```

In another terminal, run these commands from `examples/browser`:

```sh
npm ci
npm run build
npm run preview
```

Open `http://127.0.0.1:4178` and select **JavaScript** or **Native**. JavaScript executes the compiled MoonBit module inside the browser. Native sends requests through the local proxy to the MoonBit HTTP service at `127.0.0.1:4180`. Open `http://127.0.0.1:4178/?backend=native` to start directly on Native without downloading the MoonBit JavaScript engine. The Native service runs without Node.js; Node.js is used to build and serve the browser interface. No model service or API key is required.

## Protocol behavior

- `AgentMessage` and `RendererMessage` decode all six agent and four renderer message families. `Message` provides constructors for surface lifecycle and state updates; `Action` provides owned access to user-action context.
- `SurfaceStore` validates the selected catalog before applying component changes. Updates replace definitions and data values; failed updates leave existing state intact. `validate_complete` checks that progressive references have resolved and that the root exists.
- `Runtime` evaluates absolute and scoped bindings, template indices, Basic functions and validation rules. Property observers receive changed resolved values; metadata remains separate. Host functions enforce caller and user-activation boundaries.
- `CatalogRegistry` supports registered and consented inline catalogs, cross-catalog components and calls, Unicode identifiers, composition constraints and format validation. Catalog identifiers never trigger network fetches.
- `renderer_data_model` returns opted-in surface data for a transport metadata channel. It is not inserted into `action.context`.

JSON text parsing rejects duplicate keys, limits nesting to 64, and preserves number representations. Pointer paths support `~0` and `~1`; null removes an object field, leaves an array slot null, or resets the root to `{}`. Array expansion is bounded at index 10,000. Basic formatting uses `en-US`; regular expressions use the bounded A2UI safe subset. See [runtime behavior](docs/runtime.md) for integration details.

## Browser dependency security

The pinned official renderer uses Zod 3, which is affected by [GHSA-mrhx-c7xc-m3w5](https://github.com/advisories/GHSA-mrhx-c7xc-m3w5). The example only serves its fixed scenarios, bounds Native request bodies at 64 KiB, and checks response size, collection size, nesting and node count before the renderer validates a packet. Keep the Native service on loopback. The hosted demo runs only the included scenarios inside the browser; accepting arbitrary remote catalogs or messages requires resolving this upstream dependency issue first. The MoonBit library has no npm dependency.

## Source and license

The wire contract follows [A2UI 1.0](https://github.com/a2ui-project/a2ui/tree/780bb6f0803d90a237d47e9bf733d3389680968f/specification/v1_0), with the official Basic Catalog. JSON Schema evaluation reuses vendored `colmugx/json-schema`; regex, expression parsing and formatting follow the fixed A2UI reference. See [NOTICE](NOTICE) and the dependency-local license files for attribution. Moon A2UI is distributed under [Apache-2.0](LICENSE).
