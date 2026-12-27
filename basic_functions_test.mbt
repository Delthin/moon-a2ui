///|
test "checkout validation uses current bindings and recovers on correction" {
  let ui = @a2ui.Runtime::new()
  let ctx = @a2ui.EvaluationContext::root("order")
  ui.apply(
    @a2ui.Message::create_surface(
      "order",
      catalog_id=@a2ui.basic_catalog_id,
      components=[
        @a2ui.Component::new("root", "Text", properties={ "text": "Order" }),
      ],
      data_model={ "name": "", "quantity": 0, "email": "ada@x" },
    ),
  )
  let rules : Array[Json] = [
    {
      "condition": {
        "@call": "required",
        "args": { "value": { "@path": "/name" } },
      },
    },
    {
      "condition": {
        "@call": "length",
        "args": { "value": { "@path": "/name" }, "min": 3, "max": 8 },
      },
    },
    {
      "condition": {
        "@call": "regex",
        "args": { "value": { "@path": "/name" }, "pattern": "^[A-Z][a-z]+$" },
      },
    },
    {
      "condition": {
        "@call": "email",
        "args": { "value": { "@path": "/email" } },
      },
    },
    {
      "condition": {
        "@call": "numeric",
        "args": { "value": { "@path": "/quantity" }, "min": 1, "max": 3 },
      },
    },
  ]
  let failures = ui.check(rules, ctx)
  assert_eq(failures.length(), 5)
  assert_true(failures.all(r => r is { "valid": false, .. }))
  assert_true(failures[3] is { "code": "INVALID_EMAIL", .. })
  ui.write_binding(ctx, { "@path": "/name" }, "Ada")
  ui.write_binding(ctx, { "@path": "/email" }, "a.b+team@example.org")
  ui.write_binding(ctx, { "@path": "/quantity" }, 3)
  assert_true(ui.check(rules, ctx).all(r => r is { "valid": true, .. }))
  ui.write_binding(ctx, { "@path": "/quantity" }, 4)
  ui.write_binding(ctx, { "@path": "/name" }, "Alexander")
  let upper = ui.check(rules, ctx)
  assert_eq(upper.map(@a2ui.coerce_boolean), [true, false, true, true, false])
}

///|
test "formatString resolves nested calls and never sends an unresolved template remotely" {
  let ui = @a2ui.Runtime::new()
  let ctx = @a2ui.EvaluationContext::root("order")
  ui.apply(
    @a2ui.Message::create_surface(
      "order",
      catalog_id=@a2ui.basic_catalog_id,
      components=[
        @a2ui.Component::new("root", "Text", properties={
          "text": {
            "@call": "formatString",
            "args": {
              "value": "Hi ${/name}: ${formatNumber(value:${/amount}, decimals:1)}",
            },
          },
        }),
      ],
      data_model={ "name": "Ada", "amount": 1234.56 },
    ),
  )
  assert_true(
    ui.component_properties("order", "root")
    is { "text": "Hi Ada: 1,234.6", .. },
  )
  ui.write_binding(ctx, { "@path": "/amount" }, 8)
  assert_true(
    ui.component_properties("order", "root") is { "text": "Hi Ada: 8.0", .. },
  )
  let cases : Array[(Json, Json)] = [
    (
      {
        "@call": "formatCurrency",
        "args": { "value": { "@path": "/amount" }, "currency": "USD" },
      },
      "$8.00",
    ),
    (
      {
        "@call": "formatDate",
        "args": { "value": "2025-01-01T12:00:00+02:00", "format": "ISO" },
      },
      "2025-01-01T10:00:00.000Z",
    ),
    (
      {
        "@call": "pluralize",
        "args": { "value": 2, "one": "item", "other": "items" },
      },
      "items",
    ),
    (
      {
        "@call": "and",
        "args": {
          "values": [true, { "@call": "not", "args": { "value": false } }],
        },
      },
      true,
    ),
    ({ "@call": "or", "args": { "values": [false, false] } }, false),
  ]
  for (expr, expected) in cases {
    assert_eq(ui.evaluate(expr, ctx), expected)
  }
  for template in ["${x", "${remotePrice()}"] {
    try
      ui.evaluate(
        { "@call": "formatString", "args": { "value": Json(template) } },
        ctx,
      )
    catch {
      _ => ()
    } noraise {
      _ => fail("bad template evaluated: " + template)
    }
    assert_true(ui.drain_messages().is_empty())
  }
}
