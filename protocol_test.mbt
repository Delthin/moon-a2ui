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
