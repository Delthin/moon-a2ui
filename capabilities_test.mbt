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
