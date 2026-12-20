///|
test "bindings scoped index checks and bidirectional text update" {
  let runtime = @a2ui.Runtime::new()
  runtime.apply(
    @a2ui.Message::create_surface(
      "s",
      catalog_id=@a2ui.basic_catalog_id,
      components=[
        @a2ui.Component::new("root", "Text", properties={
          "text": { "@path": "/name" },
        }),
      ],
      data_model={
        "name": "Moon",
        "items": [{ "name": "first" }, { "name": "second" }],
      },
    ),
  )
  let context = @a2ui.EvaluationContext::root("s")
  runtime.write_binding(context, { "@path": "/name" }, "Moon A2UI")
  assert_true(
    runtime.evaluate({ "@path": "/name" }, context) == ("Moon A2UI" : Json),
  )
  let items = runtime.template_contexts(context, "/items")
  assert_true(
    runtime.evaluate({ "@call": "@index", "args": { "offset": 1 } }, items[1]) ==
    (2 : Json),
  )
  assert_true(
    runtime.evaluate({ "@path": "name" }, items[1]) == ("second" : Json),
  )
  assert_true(
    runtime.evaluate({ "@@path": "literal" }, context) ==
    ({ "@path": "literal" } : Json),
  )
  let checks = runtime.check(
    [
      {
        "condition": { "@call": "not", "args": { "value": true } },
        "message": "Please confirm",
      },
    ],
    context,
  )
  assert_true(
    checks[0] ==
    ({ "valid": false, "message": "Please confirm", "severity": "error" } : Json),
  )
}

///|
test "catalog checks and graph validation reject changes atomically" {
  let runtime = @a2ui.Runtime::new()
  runtime.apply(
    @a2ui.Message::create_surface(
      "s",
      catalog_id=@a2ui.basic_catalog_id,
      components=[
        @a2ui.Component::new("root", "Column", properties={
          "children": ["child"],
        }),
      ],
      data_model={},
    ),
  )
  try runtime.validate_complete("s") catch {
    _ => ()
  } noraise {
    _ => fail("missing child accepted")
  }
  runtime.apply(
    @a2ui.Message::update_components("s", [
      @a2ui.Component::new("child", "Text", properties={ "text": "Ready" }),
    ]),
  )
  runtime.validate_complete("s")
  let before = runtime.snapshot("s")
  try
    runtime.apply(
      @a2ui.Message::update_components("s", [
        @a2ui.Component::new("child", "Column", properties={
          "children": ["root"],
        }),
      ]),
    )
  catch {
    _ => ()
  } noraise {
    _ => fail("cycle accepted")
  }
  assert_true(runtime.snapshot("s") == before)
}

///|
test "undeclared agent functions route with resolved opaque args and expire with surface" {
  let renderer = @a2ui.Runtime::new()
  renderer.apply(
    @a2ui.Message::create_surface(
      "s",
      catalog_id=@a2ui.basic_catalog_id,
      components=[
        @a2ui.Component::new("root", "Text", properties={ "text": "ready" }),
      ],
      data_model={},
    ),
  )
  let context = @a2ui.EvaluationContext::root("s")
  let expression : Json = {
    "@call": "remote_echo",
    "args": { "value": { "@@path": "literal data" } },
  }
  guard renderer.resolve(expression, context) is @a2ui.Pending(id) else {
    fail("expected remote request")
  }
  let requests = renderer.drain_messages()
  assert_eq(requests.length(), 1)
  let agent = @a2ui.Runtime::new()
  agent.register_function(@a2ui.basic_catalog_id, "remote_echo", (args, _) => {
    guard args is { "value": value, .. } else { fail("missing value") }
    value
  })
  let response = agent.handle_agent_call(requests[0])
  ignore(renderer.receive_agent(response))
  guard renderer.resolve(expression, context) is @a2ui.Ready(value) else {
    fail("RPC did not settle")
  }
  assert_true(value == ({ "@path": "literal data" } : Json))
  assert_true(renderer.drain_messages().is_empty())
  try renderer.receive_agent(response) catch {
    _ => ()
  } noraise {
    _ => fail("duplicate response accepted")
  }
  renderer.apply(@a2ui.Message::delete_surface("s"))
  assert_true(renderer.response(id) is None)
}

///|
test "action context resumes remote calls once and remains fresh per activation" {
  let renderer = @a2ui.Runtime::new()
  renderer.apply(
    @a2ui.Message::create_surface(
      "s",
      catalog_id=@a2ui.basic_catalog_id,
      components=[
        @a2ui.Component::new("root", "Button", properties={
          "child": "label",
          "action": {
            "event": {
              "name": "save",
              "context": { "answer": { "@call": "remote_value" } },
            },
          },
        }),
        @a2ui.Component::new("label", "Text", properties={ "text": "Save" }),
      ],
      data_model={},
    ),
  )
  let agent = @a2ui.Runtime::new()
  let calls = Ref(0)
  agent.register_function(@a2ui.basic_catalog_id, "remote_value", (_, _) => {
    calls.val += 1
    Json::number(calls.val.to_double())
  })
  for expected in 1..<=2 {
    guard renderer.activate("s", "root", "2026-12-01T12:00:00Z")
      is Some(request) else {
      fail("missing remote request")
    }
    let reply = renderer.receive_agent(agent.handle_agent_call(request))
    guard reply is [@a2ui.UserAction(action)] else {
      fail("action did not resume")
    }
    assert_true(
      action.context() ==
      ({ "answer": Json::number(expected.to_double()) } : Json),
    )
  }
  assert_eq(calls.val, 2)
}

///|
test "concurrent actions sharing a remote check both resume" {
  let runtime = @a2ui.Runtime::new()
  runtime.apply(
    @a2ui.Message::create_surface(
      "shared",
      catalog_id=@a2ui.basic_catalog_id,
      components=[
        @a2ui.Component::new("root", "Button", properties={
          "child": "label",
          "@checks": [{ "condition": { "@call": "approve" } }],
          "action": { "event": { "name": "save" } },
        }),
        @a2ui.Component::new("label", "Text", properties={ "text": "Save" }),
      ],
      data_model={},
    ),
  )
  guard runtime.activate("shared", "root", "2026-12-01T12:00:00Z")
    is Some(request) else {
    fail("missing check request")
  }
  assert_true(
    runtime.activate("shared", "root", "2026-12-01T12:00:01Z") is None,
  )
  let agent = @a2ui.Runtime::new()
  agent.register_function(@a2ui.basic_catalog_id, "approve", (_, _) => {
    Json::boolean(true)
  })
  let results = runtime.receive_agent(agent.handle_agent_call(request))
  assert_eq(results.length(), 2)
  for result in results {
    guard result is @a2ui.UserAction(_) else { fail("expected resumed action") }
  }
}

///|
test "one resumed action failure does not discard other waiting actions" {
  let runtime = @a2ui.Runtime::new()
  runtime.apply(
    @a2ui.Message::create_surface(
      "shared",
      catalog_id=@a2ui.basic_catalog_id,
      components=[
        @a2ui.Component::new("root", "Column", properties={
          "children": ["failing", "good"],
        }),
        @a2ui.Component::new("failing", "Button", properties={
          "child": "label",
          "@checks": [{ "condition": { "@call": "approve" } }],
          "action": { "functionCall": { "@call": "explode" } },
        }),
        @a2ui.Component::new("good", "Button", properties={
          "child": "label",
          "@checks": [{ "condition": { "@call": "approve" } }],
          "action": { "event": { "name": "saved" } },
        }),
        @a2ui.Component::new("label", "Text", properties={ "text": "Go" }),
      ],
      data_model={},
    ),
  )
  runtime.register_function(@a2ui.basic_catalog_id, "explode", (_, _) => {
    fail("host failed")
  })
  guard runtime.activate("shared", "failing", "2026-12-04T09:00:00Z")
    is Some(@a2ui.CallAgent(request)) else {
    fail("missing shared check")
  }
  assert_true(
    runtime.activate("shared", "good", "2026-12-04T09:00:00Z") is None,
  )
  let results = runtime.receive_agent(
    @a2ui.AgentFunctionResponse(
      @a2ui.FunctionResponse::success(request.id, true),
    ),
  )
  guard results is [@a2ui.Error(error), @a2ui.UserAction(action)] else {
    fail("both waiting actions must settle independently")
  }
  assert_eq(error.code, "EXECUTION_ERROR")
  assert_true(
    @a2ui.RendererMessage::Error(error).to_json()
    is { "error": { "surfaceId": "shared", .. }, .. },
  )
  assert_eq(action.name, "saved")
  assert_true(runtime.snapshot("shared") is Some(_))
}

///|
test "subscribing resolves only the new watch and unwatch takes effect during dispatch" {
  let runtime = @a2ui.Runtime::new()
  let calls = Ref(0)
  runtime.register_function(@a2ui.basic_catalog_id, "title", (_, _) => {
    calls.val += 1
    Json::string("Title")
  })
  runtime.apply(
    @a2ui.Message::create_surface(
      "s",
      catalog_id=@a2ui.basic_catalog_id,
      components=[
        @a2ui.Component::new("root", "Text", properties={
          "text": { "@path": "/title" },
        }),
        @a2ui.Component::new("other", "Text", properties={
          "text": { "@call": "title" },
        }),
      ],
      data_model={ "title": "Initial" },
    ),
  )
  let other = Ref(0)
  ignore(
    runtime.watch_component("s", "root", props => {
      if props is Some({ "text": "Hidden", .. }) {
        runtime.unwatch(other.val)
      }
    }),
  )
  other.val = runtime.watch_component("s", "other", _ => ())
  ignore(runtime.watch_component("s", "root", _ => ()))
  assert_eq(calls.val, 1)
  runtime.write_binding(
    @a2ui.EvaluationContext::root("s"),
    { "@path": "/title" },
    "Hidden",
  )
  assert_eq(calls.val, 1)
}

///|
test "recreating a surface in a deletion callback does not revive its watchers" {
  let runtime = @a2ui.Runtime::new()
  let create = @a2ui.Message::create_surface(
    "s",
    catalog_id=@a2ui.basic_catalog_id,
    components=[
      @a2ui.Component::new("root", "Text", properties={ "text": "Hello" }),
    ],
    data_model={},
  )
  runtime.apply(create)
  let events = []
  ignore(
    runtime.watch_component("s", "root", props => {
      if props is None {
        try! runtime.apply(create)
        ignore(
          try! runtime.watch_component("s", "root", _ => events.push("new")),
        )
      }
    }),
  )
  ignore(
    runtime.watch_component("s", "root", props => {
      events.push(if props is None { "deleted" } else { "old" })
    }),
  )
  runtime.apply(@a2ui.Message::delete_surface("s"))
  assert_eq(events, ["old", "new", "deleted"])
}

///|
test "property observers ignore metadata and receive data updates and deletion" {
  let runtime = @a2ui.Runtime::new()
  runtime.apply(
    @a2ui.Message::create_surface(
      "s",
      catalog_id=@a2ui.basic_catalog_id,
      components=[
        @a2ui.Component::new("root", "CheckBox", properties={
          "label": "Ready",
          "value": { "@path": "/ready" },
        }),
      ],
      data_model={ "ready": "true" },
    ),
  )
  let values = []
  ignore(runtime.watch_component("s", "root", value => values.push(value)))
  guard values[0] is Some({ "value": True, .. }) else {
    fail("Boolean binding was not coerced")
  }
  runtime.apply(
    @a2ui.Message::update_components("s", [
      @a2ui.Component::new("root", "CheckBox", properties={
        "label": "Ready",
        "value": { "@path": "/ready" },
        "@metadata": { "extensions": { "test": true } },
      }),
    ]),
  )
  assert_eq(values.length(), 1)
  runtime.write_binding(
    @a2ui.EvaluationContext::root("s"),
    { "@path": "/ready" },
    false,
  )
  assert_eq(values.length(), 2)
  runtime.apply(@a2ui.Message::delete_surface("s"))
  assert_true(values[2] is None)
}

///|
test "user activation is scoped to actions and checked before invoking a host handler" {
  let runtime = @a2ui.Runtime::new()
  let invoked = Ref(0)
  runtime.register_function(@a2ui.basic_catalog_id, "openUrl", (_, _) => {
    invoked.val += 1
    Json::null()
  })
  let call : Json = {
    "@call": "openUrl",
    "args": { "url": "https://example.com" },
  }
  let ordinary = @a2ui.EvaluationContext::root("s")
  try runtime.evaluate(call, ordinary) catch {
    _ => ()
  } noraise {
    _ => fail("activation boundary bypassed")
  }
  let activated = @a2ui.EvaluationContext::root("s", user_activation=true)
  ignore(runtime.check([{ "condition": call }], activated))
  assert_eq(invoked.val, 0)
  assert_true(runtime.evaluate(call, activated) == Json::null())
  assert_eq(invoked.val, 1)
  try runtime.evaluate(call, { ..activated, caller: @a2ui.Agent, }) catch {
    _ => ()
  } noraise {
    _ => fail("agent called renderer-only function")
  }
}

///|
test "root object and array templates preserve escaped paths and input writes" {
  let runtime = @a2ui.Runtime::new()
  runtime.apply(
    @a2ui.Message::create_surface(
      "s",
      catalog_id=@a2ui.basic_catalog_id,
      components=[
        @a2ui.Component::new("root", "Text", properties={ "text": "probe" }),
      ],
      data_model={ "a/b": { "name": "Alice" }, "~key": { "name": "Bob" } },
    ),
  )
  let root = @a2ui.EvaluationContext::root("s")
  let contexts = runtime.template_contexts(root, "/")
  assert_eq(contexts.length(), 2)
  for context in contexts {
    let expected = if context.scope == "/a~1b" {
      "Alice"
    } else {
      assert_eq(context.scope, "/~0key")
      "Bob"
    }
    assert_true(
      runtime.evaluate({ "@path": "name" }, context) == Json::string(expected),
    )
    runtime.write_binding(
      context,
      { "@path": "name" },
      Json::string(expected + " updated"),
    )
    assert_true(
      runtime.evaluate({ "@path": "name" }, context) ==
      Json::string(expected + " updated"),
    )
  }
  runtime.apply(@a2ui.Message::update_data("s", [{ "name": "first" }]))
  let items = runtime.template_contexts(root, "/")
  assert_eq(items[0].scope, "/0")
  assert_true(
    runtime.evaluate({ "@path": "name" }, items[0]) == ("first" : Json),
  )
}

///|
test "function responses retain IDs and enforce exclusive payload" {
  let response = @a2ui.FunctionResponse::success("call-1", { "ok": true })
  let message = @a2ui.AgentMessage::AgentFunctionResponse(response)
  assert_true(
    @a2ui.AgentMessage::from_json(message.to_json()).to_json() ==
    message.to_json(),
  )
  try
    @a2ui.RendererMessage::from_json({
      "version": "1.0",
      "rendererFunctionResponse": {
        "functionCallId": "call-1",
        "value": true,
        "error": { "code": "X", "message": "bad" },
      },
    })
  catch {
    _ => ()
  } noraise {
    _ => fail("ambiguous response accepted")
  }
}
