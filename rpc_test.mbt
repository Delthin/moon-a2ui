///|
fn rpc_test_catalog() -> @a2ui.Catalog raise {
  @a2ui.Catalog::from_json({
    "catalogId": "audit",
    "functions": {
      "outer": {
        "type": "object",
        "returnType": "string",
        "allowedCallers": "rendererOrAgent",
        "properties": {
          "@call": { "const": "outer" },
          "args": {
            "type": "object",
            "properties": {
              "first": { "$ref": "common_types.json#/$defs/DynamicString" },
              "second": { "$ref": "common_types.json#/$defs/DynamicString" },
            },
            "required": ["first", "second"],
            "additionalProperties": false,
          },
        },
        "required": ["@call", "args"],
      },
      "effect": {
        "type": "object",
        "returnType": "string",
        "allowedCallers": "rendererOrAgent",
        "properties": { "@call": { "const": "effect" } },
        "required": ["@call"],
      },
      "blocked": {
        "type": "object",
        "returnType": "string",
        "allowedCallers": "rendererOnly",
        "properties": { "@call": { "const": "blocked" } },
        "required": ["@call"],
      },
    },
  })
}

///|
test "renderer RPC rejects nested permissions before effects and recovers" {
  let runtime = @a2ui.Runtime::new(
    catalogs=@a2ui.CatalogRegistry::new([
      rpc_test_catalog(),
      @a2ui.Catalog::basic(),
    ]),
  )
  let effects = Ref(0)
  runtime.register_function("audit", "outer", (_, _) => Json::string("done"))
  runtime.register_function("audit", "effect", (_, _) => {
    effects.val += 1
    Json::string("side effect")
  })
  runtime.register_function("audit", "blocked", (_, _) => {
    Json::string("forbidden")
  })
  for
    second in [
      ({ "@call": "blocked" } : Json),
      {
        "@call": "openUrl",
        "catalogId": Json::string(@a2ui.basic_catalog_id),
        "args": { "url": "https://example.com" },
      },
    ] {
    let call = @a2ui.AgentMessage::call_renderer("denied", {
      "@call": "outer",
      "catalogId": "audit",
      "args": { "first": { "@call": "effect" }, "second": second },
    })
    guard runtime.receive_agent(call)
      is [@a2ui.RendererFunctionResponse(response)] else {
      fail("missing response")
    }
    assert_eq(effects.val, 0)
    assert_eq(response.id, "denied")
    guard response.error() is Some({ "code": "INVALID_FUNCTION_CALL", .. }) else {
      fail("permission failure must use the RPC protocol error code")
    }
  }
  let mut nested : Json = "ok"
  for _ in 0..<40 {
    nested = { "@call": "outer", "args": { "first": "ok", "second": nested } }
  }
  let deep = @a2ui.AgentMessage::call_renderer("deep", {
    "@call": "outer",
    "catalogId": "audit",
    "args": { "first": { "@call": "effect" }, "second": nested },
  })
  guard runtime.receive_agent(deep) is [@a2ui.RendererFunctionResponse(failure)] &&
    failure.error() is Some({ "code": "EXECUTION_ERROR", .. }) else {
    fail("excessive nesting must fail closed")
  }
  assert_eq(effects.val, 0)
  let valid = @a2ui.AgentMessage::call_renderer("valid", {
    "@call": "outer",
    "catalogId": "audit",
    "args": { "first": { "@call": "effect" }, "second": "ok" },
  })
  guard runtime.receive_agent(valid)
    is [@a2ui.RendererFunctionResponse(response)] else {
    fail("valid call did not recover")
  }
  assert_true(response.value() == Some(Json::string("done")))
  assert_eq(effects.val, 1)
}

///|
test "outgoing RPC validates declarations arguments permissions before reserving IDs" {
  let runtime = @a2ui.Runtime::new(
    catalogs=@a2ui.CatalogRegistry::new([rpc_test_catalog()]),
  )
  for
    call in [
      ({ "@call": "not_declared", "catalogId": "audit" } : Json),
      { "@call": "blocked", "catalogId": "audit" },
      {
        "@call": "outer",
        "catalogId": "audit",
        "args": { "first": 42, "second": "ok" },
      },
    ] {
    try runtime.begin_renderer_call("retry", call) catch {
      _ => ()
    } noraise {
      _ => fail("invalid outgoing RPC was accepted")
    }
  }
  ignore(
    runtime.begin_renderer_call("retry", {
      "@call": "outer",
      "catalogId": "audit",
      "args": { "first": "ok", "second": "ok" },
    }),
  )
  runtime.receive_renderer_response(
    @a2ui.RendererFunctionResponse(
      @a2ui.FunctionResponse::success("retry", "done"),
    ),
  )
  guard runtime.take_response("retry") is Some(response) else {
    fail("missing correlated reply")
  }
  assert_true(response.value() == Some(Json::string("done")))
}

///|
test "renderer RPC distinguishes invalid calls from execution failures" {
  let runtime = @a2ui.Runtime::new(
    catalogs=@a2ui.CatalogRegistry::new([rpc_test_catalog()]),
  )
  runtime.register_function("audit", "effect", (_, _) => fail("host failed"))
  for
    (call, expected) in [
      (
        ({ "@call": "not_declared", "catalogId": "audit" } : Json),
        "INVALID_FUNCTION_CALL",
      ),
      (
        {
          "@call": "outer",
          "catalogId": "audit",
          "args": { "first": "ok", "second": "ok" },
        },
        "INVALID_FUNCTION_CALL",
      ),
      ({ "@call": "effect", "catalogId": "audit" }, "EXECUTION_ERROR"),
      (
        {
          "@call": "outer",
          "catalogId": "audit",
          "args": { "first": "ok", "second": { "@call": "@index" } },
        },
        "EXECUTION_ERROR",
      ),
    ] {
    guard runtime.receive_agent(
        @a2ui.AgentMessage::call_renderer("failure", call),
      )
      is [@a2ui.RendererFunctionResponse(response)] &&
      response.error() is Some({ "code": String(code), .. }) else {
      fail("missing failure response")
    }
    assert_eq(code, expected)
  }
}

///|
test "agent RPC validates resolved values before effects and preserves omitted args" {
  let catalog = @a2ui.Catalog::from_json({
    "catalogId": "custom",
    "functions": {
      "echo": {
        "type": "object",
        "returnType": "string",
        "properties": {
          "@call": { "const": "echo" },
          "args": {
            "type": "object",
            "properties": {
              "value": { "$ref": "common_types.json#/$defs/DynamicString" },
            },
            "required": ["value"],
            "additionalProperties": false,
          },
        },
        "required": ["@call", "args"],
      },
      "ping": {
        "type": "object",
        "returnType": "string",
        "properties": { "@call": { "const": "ping" } },
        "required": ["@call"],
      },
    },
  })
  let runtime = @a2ui.Runtime::new(
    catalogs=@a2ui.CatalogRegistry::new([catalog]),
  )
  runtime.apply(
    @a2ui.Message::from_json({
      "version": "1.0",
      "createSurface": {
        "surfaceId": "surface",
        "catalogId": "custom",
        "dataModel": {},
      },
    }),
  )
  let effects = Ref(0)
  runtime.register_function("custom", "echo", (args, _) => {
    effects.val += 1
    guard args is { "value": value, .. } else { fail("missing value") }
    value
  })
  runtime.register_function("custom", "ping", (_, _) => Json::string("pong"))
  let invalid = @a2ui.RendererMessage::call_agent("bad", "surface", {
    "@call": "echo",
    "catalogId": "custom",
    "args": { "value": { "@path": "/unresolved" } },
  })
  guard runtime.handle_agent_call(invalid)
    is @a2ui.AgentFunctionResponse(response) else {
    fail("missing response")
  }
  assert_true(response.error() is Some(_))
  assert_eq(effects.val, 0)
  let valid = @a2ui.RendererMessage::call_agent("good", "surface", {
    "@call": "echo",
    "args": { "value": "ok" },
  })
  guard runtime.handle_agent_call(valid) is @a2ui.AgentFunctionResponse(reply) else {
    fail("missing response")
  }
  assert_true(reply.value() == Some(Json::string("ok")))
  assert_eq(effects.val, 1)
  assert_true(
    runtime.evaluate(
      { "@call": "ping" },
      @a2ui.EvaluationContext::root("s", catalog_id="custom"),
    ) ==
    Json::string("pong"),
  )
  let context = { ..@a2ui.EvaluationContext::root("surface"), index: Some(0), }
  try runtime.evaluate({ "@call": "@index", "extra": true }, context) catch {
    _ => ()
  } noraise {
    _ => fail("extra system-function field accepted")
  }
}
