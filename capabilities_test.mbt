///|
test "inline catalogs extend advertised IDs only with consent" {
  let registry = @a2ui.CatalogRegistry::basic()
  let empty = @a2ui.AgentCapabilities::new([], accepts_inline_catalogs=true)
  assert_true(registry.negotiate(empty, registry.capabilities()).is_empty())
  let catalog : Json = {
    "catalogId": "custom",
    "components": {
      "Note": {
        "type": "object",
        "properties": {
          "component": { "const": "Note" },
          "text": { "type": "string" },
        },
      },
    },
  }
  let offered : Json = {
    "1.0": { "supportedCatalogIds": [], "inlineCatalogs": [catalog] },
  }
  try registry.negotiate(@a2ui.AgentCapabilities::new([]), offered) catch {
    _ => ()
  } noraise {
    _ => fail("inline catalog accepted without consent")
  }
  assert_eq(registry.negotiate(empty, offered), ["custom"])
  registry.validate_component(
    @a2ui.Component::new("root", "Note", properties={ "text": "Accepted" }),
    catalog_id="custom",
  )
}

///|
test "metadata callbacks can dispose a later listener during a component update" {
  let store = @a2ui.SurfaceStore::new()
  store.apply(
    @a2ui.Message::create_surface(
      "s",
      catalog_id=@a2ui.basic_catalog_id,
      components=[
        @a2ui.Component::new("root", "Text", properties={ "text": "Start" }),
      ],
      data_model={},
    ),
  )
  let events = []
  let disposed = Ref(0)
  ignore(
    store.on_metadata_changed(change => {
      events.push(change.component_id.unwrap_or("surface"))
      store.remove_metadata_listener(disposed.val)
    }),
  )
  disposed.val = store.on_metadata_changed(_ => events.push("disposed"))
  let update = @a2ui.Message::update_components("s", [
    @a2ui.Component::new("root", "Text", properties={
      "text": "New",
      "@metadata": { "extensions": { "label": "A" } },
    }),
  ])
  store.apply(update)
  store.apply(update)
  store.set_extension("s", "label", "B")
  assert_eq(events, ["root", "surface"])
}

///|
test "renderer metadata includes only the opted-in surface" {
  let store = @a2ui.SurfaceStore::new()
  store.apply(
    @a2ui.Message::from_json({
      "version": "1.0",
      "createSurface": {
        "surfaceId": "private",
        "catalogId": Json::string(@a2ui.basic_catalog_id),
        "dataModel": { "name": "hidden" },
      },
    }),
  )
  store.apply(
    @a2ui.Message::from_json({
      "version": "1.0",
      "createSurface": {
        "surfaceId": "shared",
        "catalogId": Json::string(@a2ui.basic_catalog_id),
        "sendDataModel": true,
        "dataModel": { "name": "visible" },
      },
    }),
  )
  assert_true(store.renderer_data_model("private") is None)
  assert_true(
    store.renderer_data_model("shared") ==
    Some({ "version": "1.0", "surfaces": { "shared": { "name": "visible" } } }),
  )
}

///|
test "component metadata is isolated, removable and notified only after valid changes" {
  let store = @a2ui.SurfaceStore::new()
  store.apply(
    @a2ui.Message::create_surface(
      "s",
      catalog_id=@a2ui.basic_catalog_id,
      components=[
        @a2ui.Component::new("root", "Text", properties={ "text": "Hi" }),
      ],
      data_model={},
    ),
  )
  let events = []
  ignore(
    store.on_metadata_changed(change => {
      events.push((change.component_id, change.previous, change.current))
    }),
  )
  store.set_extension("s", "label", "surface")
  store.set_extension("s", "label", "child", component_id="root")
  let isolated = store.metadata("s", component_id="root")
  guard isolated is { "extensions": Object(fields), .. } else {
    fail("missing extension")
  }
  fields["label"] = "external edit"
  store.set_extension("s", "label", "child", component_id="root")
  store.remove_extension("s", "missing", component_id="root")
  let before = store.snapshot("s")
  try
    store.set_extension("s", "not an identifier", 1, component_id="root")
  catch {
    @a2ui.Invalid(path~, ..) =>
      assert_eq(path, "/metadata/extensions/not an identifier")
    e => raise e
  } noraise {
    _ => fail("invalid key accepted")
  }
  assert_true(store.snapshot("s") == before)
  store.remove_extension("s", "label", component_id="root")
  assert_eq(store.metadata("s", component_id="root"), {})
  assert_eq(store.metadata("s"), { "extensions": { "label": "surface" } })
  assert_eq(events.length(), 3)
  assert_eq(
    events[2],
    (Some("root"), { "extensions": { "label": "child" } }, {}),
  )
}

///|
test "failed negotiation does not install an earlier inline catalog" {
  let registry = @a2ui.CatalogRegistry::basic()
  let agent = @a2ui.AgentCapabilities::new(
    [@a2ui.basic_catalog_id],
    accepts_inline_catalogs=true,
  )
  let restored = @a2ui.AgentCapabilities::from_json(agent.to_json())
  let ids = restored.supported_catalog_ids()
  ids.clear()
  assert_eq(registry.negotiate(restored, registry.capabilities()), [
    @a2ui.basic_catalog_id,
  ])
  let note : Json = {
    "catalogId": "note",
    "components": {
      "Note": {
        "type": "object",
        "properties": { "component": { "const": "Note" } },
      },
    },
  }
  let conflict : Json = {
    "catalogId": Json(@a2ui.basic_catalog_id),
    "components": {
      "Note": {
        "type": "object",
        "properties": { "component": { "const": "Note" } },
      },
    },
  }
  let before = registry.capabilities(inline_catalogs=true)
  for other in [note, conflict] {
    try
      registry.negotiate(agent, {
        "1.0": { "supportedCatalogIds": [], "inlineCatalogs": [note, other] },
      })
    catch {
      _ => ()
    } noraise {
      _ => fail("accepted conflicting catalog definitions")
    }
    assert_eq(registry.capabilities(inline_catalogs=true), before)
  }
}
