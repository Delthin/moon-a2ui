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
