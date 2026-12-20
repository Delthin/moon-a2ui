# Runtime Integration Guide

Moon A2UI owns A2UI 1.0 protocol validation, surface state, expression evaluation, and bidirectional RPC correlation. Your application owns transport, authentication, business authorization, model integration, and platform side effects.

For a quick overview and installation instructions, see the [README](../README.md).

## Choose an Entry Point

| Use Case | Primary Types | What You Manage |
| --- | --- | --- |
| **Agent / state-only** | `Message`, `Action`, `SurfaceStore`, `CatalogRegistry` | Constructing surface updates, validating components/actions, and storing surface snapshots |
| **Full reactive & RPC runtime** | `Runtime`, `AgentMessage`, `RendererMessage`, `EvaluationContext` | All of the above, plus `@path` bindings, property watchers, Basic/host functions, and bidirectional RPC |

## Wire Message Families

Pass one JSON envelope at a time to `AgentMessage::parse` or `RendererMessage::parse`. Both require `"version": "1.0"`. For a JSONL stream, pass each nonempty line separately.

| Direction | Wire Variant | MoonBit Representation |
| --- | --- | --- |
| **Agent → Renderer** | `createSurface`, `updateComponents`, `updateDataModel`, `deleteSurface` | `AgentMessage::SurfaceUpdate(Message)` |
| **Agent → Renderer** | `callRendererFunction` | `AgentMessage::CallRenderer(FunctionCall)` |
| **Agent → Renderer** | `agentFunctionResponse` | `AgentMessage::AgentFunctionResponse(FunctionResponse)` |
| **Renderer → Agent** | `action` | `RendererMessage::UserAction(Action)` |
| **Renderer → Agent** | `callAgentFunction` | `RendererMessage::CallAgent(FunctionCall)` |
| **Renderer → Agent** | `rendererFunctionResponse` | `RendererMessage::RendererFunctionResponse(FunctionResponse)` |
| **Renderer → Agent** | `error` | `RendererMessage::Error(RendererError)` |

Process an incoming agent payload and forward any resulting messages (such as function responses or resumed actions):

```moonbit
let incoming = @a2ui.AgentMessage::parse(text)
let outgoing = runtime.receive_agent(incoming)
for message in outgoing {
  send(message.to_json().stringify())
}
```

- When your transport wraps messages, parse the entire frame with `parse_wire_json` before extracting a message and passing it to `from_json`. This catches duplicate keys before a generic decoder can discard the first value.
- Evaluations triggered directly via `resolve` can enqueue `callAgentFunction` messages; flush them with `runtime.drain_messages()`.
- An agent host can register local handlers and pass an incoming `RendererMessage::CallAgent` to `runtime.handle_agent_call(msg)`, which returns an `AgentMessage` response.

## Surface State, JSON Pointer & Graph Validation

- **Atomic updates:** Both `SurfaceStore::apply` and `Runtime::apply` validate schema, catalog rules, and graph constraints before committing. Any failed update leaves existing state unchanged.
- **Data replacement:** `updateDataModel` replaces the value at `path` rather than deep-merging objects. An explicit `Json::null()` deletes an object field, keeps an array slot `null`, or resets the root to `{}`.
- **JSON Pointer paths:** Escapes `~0` (`~`) and `~1` (`/`) are supported; invalid escapes and prototype-related keys are rejected, and array growth stops at index `10,000`.
- **Component replacement:** `updateComponents` replaces each named component definition completely, including clearing omitted metadata. An ID can be updated by a later message, but must occur only once in each message.
- **Progressive streams:** Intermediate `updateComponents` messages may reference component IDs that arrive later. Call `validate_complete(surface_id)` once the stream converges to verify that the root exists and all referenced children have arrived. Cycles and disallowed parent/child compositions are rejected during updates.

## Dynamic Bindings, Scopes & Watchers

- `{ "@path": "/name" }` reads from the surface root; a relative `{ "@path": "name" }` reads from the current template scope.
- `runtime.template_contexts(context, path)` creates a scope per array or object entry. In that scope, `{ "@call": "@index" }` gives the zero-based index. Use `{ "@call": "@index", "args": { "offset": 1 } }` for a list numbered from 1.
- Keys prefixed with `@@` escape literal keys starting with `@`. Unrecognized single-`@` directives are rejected.
- `component_properties` resolves component properties and applies schema-directed Boolean coercion (`coerce_boolean`). A failed binding becomes `null`; other properties still resolve. Drain the `EXPRESSION_ERROR` message to get the failed call ID or the surface ID. A failed check prefers the rule’s own message.
- `watch_component` runs its callback whenever resolved properties change and passes `None` when the surface is deleted. Metadata-only changes do not trigger property watchers. Registering a listener resolves only that listener’s properties. Keep the returned ID and call `unwatch(id)` when the view is disposed. If an earlier callback removes a listener during an update, the removed listener skips that update.

```moonbit
let context = @a2ui.EvaluationContext::root("form")
let value = runtime.evaluate({ "@path": "/name" }, context)
runtime.write_binding(context, { "@path": "/name" }, "Ada")
```

Returned snapshots and metadata values are owned copies rather than mutable references into the store.

## Basic Functions & Host Handlers

| Category | Functions | Notes |
| --- | --- | --- |
| **Validation** | `required`, `length`, `numeric`, `email`, `regex` | Return `{ "valid": Bool, ... }`; `regex` enforces the bounded A2UI safe subset |
| **Logic** | `and`, `or`, `not` | Apply `coerce_boolean` rules |
| **Formatting (`en-US`)** | `formatString`, `formatNumber`, `formatCurrency`, `formatDate`, `pluralize` | Follow pinned A2UI formatting and written-date rules |
| **Platform** | `openUrl` | Requires a host-registered handler and `user_activation` |

Register host or application functions per catalog ID and function name:

```moonbit
runtime.register_function(catalog_id, "lookupAccount", (args, context) => {
  lookup_account(args, context)
})
```

Catalog function declarations enforce argument schemas, return types, allowed callers (`Caller::Renderer` / `Caller::Agent`), and user-activation rules. Checks and reactive data bindings do not acquire `user_activation` merely because surrounding code ran inside a user event. Your host handler should still enforce platform-specific permission policies (such as URL allowlists for `openUrl`).

## Bidirectional RPC & Resumable Actions

- **Renderer → Agent (`callAgentFunction`):**
  - Calling `runtime.resolve(expr, context)` returns `Evaluation::Ready(Json)`, `Evaluation::Pending(call_id)`, or `Evaluation::Failed(code~, message~)`.
  - Any renderer-side expression without a local implementation (including an undeclared function) routes to the agent as a `callAgentFunction` queued for `drain_messages()`. Feed replies back through `receive_agent`.
  - A renderer-to-agent call may omit `catalogId` when the receiving runtime already knows the surface and its default catalog; otherwise specify `catalogId` explicitly.
  - `runtime.activate(surface_id, component_id, timestamp, metadata?, scope?, index?)` starts an action, suspends on pending remote calls, and resumes every waiting action when a shared remote call settles—without repeating a successful local handler or re-reading an already resolved input. Two identical calls at different positions in an action are separate invocations.
  - `cancel_call(call_id, reason)` settles an outstanding call with a cancellation error and removes its unsent request. Deleting a surface discards its queued requests. Use `response(call_id)` and `take_response(call_id)` to inspect or consume settled replies.
  - A local action execution failure returns `RendererMessage::Error` with `EXECUTION_ERROR` and its `surfaceId`; other actions waiting on the same RPC continue.

For example, a Save button may first request a remote check. Send the message returned by `activate`, then pass the reply to `receive_agent` and forward **every** message it returns. A second click can share the pending check, so one reply can resume two actions. Do not call `activate` again to resume them.

- **Agent → Renderer (`callRendererFunction`):**
  - `begin_renderer_call` validates and constructs an outgoing `AgentMessage::CallRenderer`; `receive_renderer_response` records the renderer reply.
  - Agent-originated calls must name a function declared in the renderer catalog. Static nested calls are checked for catalog schemas, caller permissions, and activation requirements before any argument executes. Invalid calls return `INVALID_FUNCTION_CALL`; host execution failures and excessive argument nesting return `EXECUTION_ERROR`.
- **Correlation:** `functionCallId` correlates replies; duplicate replies and replies targeting deleted surfaces are rejected. Reactive evaluations can reuse already-settled results.

## Catalog Negotiation, Metadata & `sendDataModel`

- Build `AgentCapabilities::new(catalog_ids, accepts_inline_catalogs?)`, advertise renderer capabilities via `CatalogRegistry::capabilities`, and run `CatalogRegistry::negotiate` to select supported catalogs while rejecting conflicting or unconsented inline catalogs before registration.
- Catalog IDs are identifiers only and never trigger network fetches.
- `SurfaceStore::metadata`, `set_metadata`, `set_extension`, `remove_extension`, `on_metadata_changed`, and `remove_metadata_listener` manage surface and component extensions (extension keys follow Unicode UAX #31 identifier rules; callbacks receive owned before/after values). Removing a listener during dispatch skips its pending callback. Component updates notify listeners only for changed metadata, in message order.
- For surfaces created with `sendDataModel`, `renderer_data_model(surface_id)` returns the A2UI transport metadata payload; other surfaces return `None`. Attach this payload on your transport metadata channel—never insert it into `action.context()`.

## Error Handling & Protocol Bounds

Decode untrusted JSON before mutating state. Malformed JSON and duplicate keys raise a JSON parse error. Once decoded, a message can fail one of the following protocol checks:

| Variant | Meaning |
| --- | --- |
| `Invalid(path~, reason~)` | Schema, field, pointer, or nesting failure with the offending JSON pointer `path` |
| `UnsupportedMessage(String)` | Unrecognized or unsupported message envelope kind |
| `StateError(String)` | Invalid surface lifecycle, catalog state, or composition constraint |
| `RuntimeError(code~, reason~)` | Expression evaluation, permission, or host-function runtime error |
| `CallFailed(id~, code~, message~)` | Remote or cancelled function call failure correlated by `id` |

Summary of hard bounds and defaults:
- **JSON decoding:** Rejects duplicate keys, limits nesting depth to `64`, and preserves numeric literals in wire round-trips (`Double` is used for numeric Basic evaluation).
- **Pointer & graph:** Array growth stops at index `10,000`; composition checks reject cycles and disallowed parent/child relationships.
- **Safe regex:** Enforces A2UI syntax and 4 static safety checks, capping patterns at `256` code points, input strings at `4,096` code points, and counted repetitions at `65,535`.
- **Out of scope:** Network request rate/size limits, authentication, and business authorization (prices, IDs, permissions) remain the host application's responsibility.
