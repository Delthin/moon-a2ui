///|
test "wrapped messages reject ambiguous keys and enforce depth before validation" {
  let duplicate =
    #|{"action":{"context":{"name":"first","n\u0061me":"second"}}}
  let boundary = "[".repeat(64) + "1.00e+0" + "]".repeat(64)
  assert_eq(@a2ui.parse_wire_json(boundary).stringify(), boundary)
  let literal =
    #|"escaped \" quote and [{ brackets ]} \\"
  let quoted = "[".repeat(64) + literal + "]".repeat(64)
  assert_eq(@a2ui.parse_wire_json(quoted).stringify(), quoted)
  for
    text in [
      duplicate,
      "[" + boundary + "]",
      "[".repeat(64) + "{}" + "]".repeat(64),
    ] {
    try @a2ui.parse_wire_json(text) catch {
      _ => ()
    } noraise {
      _ => fail("ambiguous or overly deep JSON accepted")
    }
  }
}

///|
test "wire roundtrip preserves exact numeric data and rejects ambiguous envelopes" {
  let text =
    #|{"version":"1.0","updateDataModel":{"surfaceId":"s","value":9007199254740993}}
  let message = @a2ui.Message::parse(text)
  assert_true(message.to_json().stringify().contains("9007199254740993"))
  let invalid : Array[Json] = [
    { "version": "0.9", "deleteSurface": { "surfaceId": "s" } },
    {
      "version": "1.0",
      "deleteSurface": { "surfaceId": "s" },
      "updateDataModel": { "surfaceId": "s", "value": null },
    },
    {
      "version": "1.0",
      "updateComponents": { "surfaceId": "s", "components": [] },
    },
    { "version": "1.0", "updateDataModel": { "surfaceId": "s" } },
    {
      "version": "1.0",
      "updateComponents": {
        "surfaceId": "s",
        "components": [
          { "id": "root", "component": "Text", "text": "first" },
          { "id": "root", "component": "Text", "text": "second" },
        ],
      },
    },
  ]
  for value in invalid {
    try @a2ui.Message::from_json(value) catch {
      _ => ()
    } noraise {
      _ => fail("accepted invalid envelope")
    }
  }
}

///|
test "surface isolation replacement deletion and failed update atomicity" {
  let store = @a2ui.SurfaceStore::new()
  for id in ["a", "b"] {
    store.apply(
      @a2ui.Message::from_json({
        "version": "1.0",
        "createSurface": { "surfaceId": Json::string(id) },
      }),
    )
  }
  store.apply(@a2ui.Message::update_data("a", { "old": true, "items": [1, 2] }))
  store.apply(
    @a2ui.Message::update_data("a", { "items": [3, 4], "a/b": { "~key": 5 } }),
  )
  store.apply(@a2ui.Message::update_data("a", Json::null(), path="/items/0"))
  store.apply(@a2ui.Message::update_data("a", 6, path="/a~1b/~0key"))
  guard store.snapshot("a") is Some({ "dataModel": data, .. }) else {
    fail("missing surface")
  }
  // A2UI conformance/core/data_deletion.yaml keeps array indices stable.
  json_inspect(data, content={ "items": [null, 4], "a/b": { "~key": 6 } })
  guard store.snapshot("b") is Some({ "dataModel": data, .. }) else {
    fail("missing second surface")
  }
  json_inspect(data, content={})
  let before = store.snapshot("a")
  try
    store.apply(@a2ui.Message::update_data("a", 1, path="/items/10001"))
  catch {
    _ => ()
  } noraise {
    _ => fail("accepted invalid array path")
  }
  assert_true(store.snapshot("a") == before)
  store.apply(
    @a2ui.Message::update_data("a", Json::null(), path="/missing/deep"),
  )
  store.apply(@a2ui.Message::update_data("a", Json::null(), path="/items/99"))
  assert_true(store.snapshot("a") == before)
  store.apply(@a2ui.Message::update_data("a", Json::null()))
  guard store.snapshot("a") is Some({ "dataModel": empty, .. }) else {
    fail("missing reset surface")
  }
  json_inspect(empty, content={})
  store.apply(@a2ui.Message::delete_surface("a"))
  assert_true(store.snapshot("a") is None)
  store.apply(
    @a2ui.Message::from_json({
      "version": "1.0",
      "createSurface": { "surfaceId": "a" },
    }),
  )
}

///|
test "component update replaces properties and returned snapshots are isolated" {
  let store = @a2ui.SurfaceStore::new()
  store.apply(
    @a2ui.Message::create_surface(
      "s",
      catalog_id=@a2ui.basic_catalog_id,
      components=[
        @a2ui.Component::new("root", "Text", properties={
          "text": "before",
          "@metadata": { "extensions": { "vendor": true } },
        }),
      ],
      data_model={},
    ),
  )
  store.apply(
    @a2ui.Message::update_components("s", [
      @a2ui.Component::new("root", "Text", properties={ "text": "after" }),
    ]),
  )
  guard store.snapshot("s") is Some({ "components": Array(items), .. }) else {
    fail("missing components")
  }
  assert_true(
    items[0] == ({ "id": "root", "component": "Text", "text": "after" } : Json),
  )
  if items[0] is Object(fields) {
    fields["text"] = "mutated"
  }
  guard store.snapshot("s") is Some({ "components": Array(next), .. }) else {
    fail("missing components")
  }
  assert_true(next[0] != items[0])
}

///|
test "renderer action retains context and rejects incomplete user input" {
  let wire : Json = {
    "version": "1.0",
    "action": {
      "name": "submit",
      "surfaceId": "s",
      "sourceComponentId": "button",
      "timestamp": "2026-12-01T12:00:00Z",
      "context": { "name": "用户" },
      "catalogId": "test",
    },
  }
  let action = @a2ui.Action::from_json(wire)
  assert_true(action.to_json() == wire)
  json_inspect(action.context(), content={ "name": "用户" })
  try
    @a2ui.Action::from_json({ "version": "1.0", "action": { "name": "submit" } })
  catch {
    _ => ()
  } noraise {
    _ => fail("accepted incomplete action")
  }
}

///|
test "seeded wire updates preserve independent models and reject invalid edits atomically" {
  let store = @a2ui.SurfaceStore::new()
  let ids = ["a", "b"]
  let models : Array[Array[Json]] = [[], []]
  for id in ids {
    store.apply(
      @a2ui.Message::from_json({
        "version": "1.0",
        "createSurface": { "surfaceId": Json(id), "dataModel": { "items": [] } },
      }),
    )
  }
  // The reference model is an array, independent of JSON Pointer traversal.
  let mut seed = 173
  for i in 0..<96 {
    seed = (seed * 25173 + 13849) % 65536
    let side = seed / 32768
    let index = seed % 13
    let value = if i % 5 == 0 { Json::null() } else { Json(seed) }
    let id = ids[side]
    let model = models[side]
    let update = @a2ui.Message::update_data(
      id,
      value,
      path="/items/" + index.to_string(),
    )
    let wire = update.to_json()
    let decoded = @a2ui.AgentMessage::parse(wire.stringify())
    assert_eq(decoded.to_json(), wire)
    guard decoded is @a2ui.SurfaceUpdate(change) else { fail("not an update") }
    store.apply(change)
    if value != Json::null() || index < model.length() {
      while model.length() <= index {
        model.push(Json::null())
      }
      model[index] = value
    }
    for j in 0..<2 {
      assert_true(
        store.data_at(ids[j], "/items") == Some(Json::array(models[j])),
      )
    }
    if i % 8 == 0 {
      let before = store.snapshot(id)
      let path = ["/items/01", "/items/-1", "/items/10001", "/items/bad~2key"][i /
        8 %
        4]
      try store.apply(@a2ui.Message::update_data(id, 1, path~)) catch {
        _ => ()
      } noraise {
        _ => fail("invalid path applied: " + path)
      }
      assert_true(store.snapshot(id) == before)
    }
  }
}

///|
test "wire RPC directions, structured errors and call IDs survive transport" {
  let request : Json = { "@call": "lookup", "args": { "id": "café" } }
  let rejected = @a2ui.FunctionResponse::failure(
    "abc", "EXPRESSION_ERROR", "unavailable",
  )
  let reply = @a2ui.FunctionResponse::success("xyz", "2")
  let diagnostic = @a2ui.RendererError::new(
    "VALIDATION_FAILED",
    "invalid value",
    surface_id="s",
    path="/components/1",
  )
  try
    @a2ui.RendererError::new(
      "EXPRESSION_ERROR",
      "ambiguous",
      surface_id="s",
      function_call_id="abc",
    )
  catch {
    _ => ()
  } noraise {
    _ => fail("ambiguous error scope accepted")
  }
  let outbound : Array[@a2ui.RendererMessage] = [
    @a2ui.RendererMessage::call_agent("abc", "s", request),
    @a2ui.RendererFunctionResponse(reply),
    @a2ui.Error(diagnostic),
    @a2ui.Error(
      @a2ui.RendererError::new(
        "EXPRESSION_ERROR",
        "failed",
        function_call_id="abc",
      ),
    ),
  ]
  for item in outbound {
    let wire = item.to_json()
    assert_eq(@a2ui.RendererMessage::parse(wire.stringify()).to_json(), wire)
  }
  let inbound : Array[@a2ui.AgentMessage] = [
    @a2ui.AgentMessage::call_renderer(
      "xyz",
      {
        "@call": "formatNumber",
        "catalogId": Json(@a2ui.basic_catalog_id),
        "args": { "value": 2 },
      },
      surface_id="s",
    ),
    @a2ui.AgentFunctionResponse(rejected),
  ]
  for item in inbound {
    let wire = item.to_json()
    assert_eq(@a2ui.AgentMessage::parse(wire.stringify()).to_json(), wire)
  }
  assert_true(
    rejected.value() is None &&
    rejected.error() is Some({ "code": "EXPRESSION_ERROR", .. }),
  )
  assert_true(reply.error() is None && reply.value() is Some(String("2")))
}
