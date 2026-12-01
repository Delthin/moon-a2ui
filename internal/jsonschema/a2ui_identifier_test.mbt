///|
test "private identifier format applies to property names" {
  let schema = @json-schema.Schema::compile({
    "propertyNames": { "x-a2ui-assert-format": "a2ui-identifier" },
  })
  assert_true(schema.valid({ "_名2": true, "𐐀x": true }))
  assert_false(schema.valid({ "": true }))
  assert_false(schema.valid({ "2name": true }))
  assert_false(schema.valid({ "bad-name": true }))
  assert_false(schema.output({ "bad-name": true }).valid)
  let annotation = @json-schema.Schema::compile({
    "propertyNames": { "format": "a2ui-identifier" },
  })
  assert_true(annotation.valid({ "bad-name": true }))
}
