///|
test "catalog resources cannot replace protocol schemas" {
  try
    @a2ui.Catalog::from_json({
      "catalogId": "custom",
      "$id": "https://a2ui.org/specification/v1_0/common_types.json",
      "$defs": {
        "Extensions": { "type": "object", "additionalProperties": true },
      },
      "metadata": { "extensions": { "bad-key": true } },
    })
  catch {
    _ => ()
  } noraise {
    _ => fail("catalog replaced a protocol schema")
  }
}

///|
test "official basic catalog checks component properties and Unicode metadata" {
  let catalog = @a2ui.Catalog::basic()
  let registry = @a2ui.CatalogRegistry::new([catalog])
  registry.validate_component(
    @a2ui.Component::new("root", "Text", properties={
      "text": { "@path": "/name" },
      "@metadata": { "extensions": { "中文": true } },
    }),
    catalog_id=@a2ui.basic_catalog_id,
  )
  try
    registry.validate_component(
      @a2ui.Component::new("root", "Text", properties={
        "text": "x",
        "variant": "h2",
      }),
      catalog_id=@a2ui.basic_catalog_id,
    )
  catch {
    @a2ui.Invalid(path~, ..) => assert_eq(path, "/variant")
    _ => fail("expected a field-specific schema error")
  } noraise {
    _ => fail("invalid variant accepted")
  }
  try
    registry.validate_component(
      @a2ui.Component::new("root", "Text", properties={
        "text": "x",
        "@metadata": { "extensions": { "bad-key": true } },
      }),
      catalog_id=@a2ui.basic_catalog_id,
    )
  catch {
    _ => ()
  } noraise {
    _ => fail("invalid extension identifier accepted")
  }
  registry.validate_component(
    @a2ui.Component::new("ordinary", "Text", properties={
      "text": {
        "@call": "lookup",
        "args": {
          "settings": { "metadata": { "extensions": { "business-key": true } } },
        },
      },
    }),
    catalog_id=@a2ui.basic_catalog_id,
  )
}
