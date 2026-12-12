///|
fn action_runtime(
  context : Json,
  checks~ : Array[Json] = [],
) -> @a2ui.Runtime raise {
  let runtime = @a2ui.Runtime::new()
  let props : Map[String, Json] = {
    "child": "label",
    "action": { "event": { "name": "save", "context": context } },
  }
  if !checks.is_empty() {
    props["@checks"] = Json::array(checks)
  }
  runtime.apply(
    @a2ui.Message::create_surface(
      "s",
      catalog_id=@a2ui.basic_catalog_id,
      components=[
        @a2ui.Component::new("root", "Button", properties=Json::object(props)),
        @a2ui.Component::new("label", "Text", properties={ "text": "Save" }),
      ],
      data_model={ "input": "original" },
    ),
  )
  runtime
}

///|
test "resuming an action runs each expression once, including identical calls at distinct sites" {
  let runtime = action_runtime({
    "steps": [
      { "@call": "local_effect" },
      { "@call": "reserve", "args": { "value": { "@path": "/input" } } },
      { "@call": "reserve", "args": { "value": "original" } },
    ],
  })
  let effects = Ref(0)
  runtime.register_function(@a2ui.basic_catalog_id, "local_effect", (_, _) => {
    effects.val += 1
    Json::number(effects.val.to_double())
  })
  guard runtime.activate("s", "root", "2026-12-01T12:00:00Z")
    is Some(@a2ui.CallAgent(first)) else {
    fail("missing first request")
  }
  runtime.apply(@a2ui.Message::update_data("s", "edited", path="/input"))
  let second = runtime.receive_agent(
    @a2ui.AgentFunctionResponse(@a2ui.FunctionResponse::success(first.id, "A")),
  )
  assert_eq(effects.val, 1)
  guard second is [@a2ui.CallAgent(next)] &&
    next.id != first.id &&
    next.expression() is { "args": { "value": "original", .. }, .. } else {
    fail("two separate imperative calls must not share a reply")
  }
  guard runtime.receive_agent(
      @a2ui.AgentFunctionResponse(@a2ui.FunctionResponse::success(next.id, "B")),
    )
    is [@a2ui.UserAction(action)] else {
    fail("missing final event")
  }
  assert_eq(action.context(), ({ "steps": [1, "A", "B"] } : Json))
  assert_eq(effects.val, 1)
  assert_true(
    runtime.response(first.id) is None && runtime.response(next.id) is None,
  )
}

///|
test "shared checks never drain unrelated requests and cancelled or deleted requests are not sent" {
  let runtime = action_runtime({}, checks=[
    { "condition": { "@call": "approve" } },
  ])
  guard runtime.activate("s", "root", "2026-12-01T12:00:00Z")
    is Some(@a2ui.CallAgent(check)) else {
    fail("missing approval")
  }
  let ctx = @a2ui.EvaluationContext::root("s")
  guard runtime.resolve({ "@call": "unrelated" }, ctx) is @a2ui.Pending(other) else {
    fail("missing call")
  }
  assert_true(runtime.activate("s", "root", "2026-12-01T12:00:01Z") is None)
  guard runtime.drain_messages() is [@a2ui.CallAgent(queued)] else {
    fail("lost unrelated call")
  }
  assert_eq(queued.id, other)
  assert_eq(
    runtime
    .receive_agent(
      @a2ui.AgentFunctionResponse(
        @a2ui.FunctionResponse::success(check.id, true),
      ),
    )
    .length(),
    2,
  )
  guard runtime.resolve({ "@call": "cancel" }, ctx) is @a2ui.Pending(cancel) else {
    fail("missing call")
  }
  runtime.cancel_call(cancel, "cancelled")
  assert_true(runtime.drain_messages().is_empty())
  guard runtime.resolve({ "@call": "expire" }, ctx) is @a2ui.Pending(_) else {
    fail("missing call")
  }
  runtime.apply(@a2ui.Message::delete_surface("s"))
  assert_true(runtime.drain_messages().is_empty())
  guard runtime.resolve({ "@call": "expire" }, ctx) is @a2ui.Failed(..) else {
    fail("call escaped a deleted surface")
  }
}

///|
test "failed bindings clear only the failed property and preserve the configured check message" {
  let runtime = @a2ui.Runtime::new()
  runtime.apply(
    @a2ui.Message::create_surface(
      "form",
      catalog_id=@a2ui.basic_catalog_id,
      components=[
        @a2ui.Component::new("root", "Text", properties={
          "text": { "@call": "title" },
          "variant": "caption",
        }),
      ],
      data_model={},
    ),
  )
  let values = []
  ignore(runtime.watch_component("form", "root", props => values.push(props)))
  guard runtime.drain_messages() is [@a2ui.CallAgent(call)] else {
    fail("expected pending title")
  }
  let replies = runtime.receive_agent(
    @a2ui.AgentFunctionResponse(
      @a2ui.FunctionResponse::failure(
        call.id,
        "UNAVAILABLE",
        "service unavailable",
      ),
    ),
  )
  guard replies is [@a2ui.Error(error)] &&
    error.code == "EXPRESSION_ERROR" &&
    replies[0].to_json()
    is { "error": { "functionCallId": String(id), .. }, .. } &&
    id == call.id else {
    fail("uncorrelated error")
  }
  assert_true(values is [Some({ "text": Null, "variant": "caption", .. })])
  let results = runtime.check(
    [{ "condition": { "@call": "title" }, "message": "Try again" }],
    @a2ui.EvaluationContext::root("form"),
  )
  assert_true(
    results
    is [{ "valid": False, "message": "Try again", "severity": "error", .. }],
  )
}

///|
test "an invalid input binding cannot change the data model" {
  let runtime = action_runtime({})
  let before = runtime.snapshot("s")
  try
    runtime.write_binding(
      @a2ui.EvaluationContext::root("s"),
      { "@path": "/input", "@call": "other" },
      "corrupt",
    )
  catch {
    @a2ui.Invalid(..) => ()
    error => raise error
  } noraise {
    _ => fail("mixed directives accepted")
  }
  assert_true(runtime.snapshot("s") == before)
}
