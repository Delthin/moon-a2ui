///|
test "interpolations, literals, functions and Unicode" {
  let parts = @interpolation.parse(
    "Hi ${formatDate(value:${/café/𐐷}, format:'y\\'M', n:-1.25e+2, ok:true, none:null)}! \\${x}",
  )
  assert_eq(parts, [
    Json::string("Hi "),
    Json::object({
      "@call": Json::string("formatDate"),
      "args": Json::object({
        "value": Json::object({ "@path": Json::string("/café/𐐷") }),
        "format": Json::string("y'M"),
        "n": Json::number(-125.0),
        "ok": Json::boolean(true),
        "none": Json::string(""),
      }),
    }),
    Json::string("! "),
    Json::string("${"),
    Json::string("x}"),
  ])
  assert_eq(@interpolation.parse("${@index()} ${true𐐷} ${sen\u{303}or}"), [
    Json::object({
      "@call": Json::string("@index"),
      "args": Json::empty_object(),
    }),
    Json::string(" "),
    Json::object({ "@path": Json::string("true𐐷") }),
    Json::string(" "),
    Json::object({ "@path": Json::string("sen\u{303}or") }),
  ])
  assert_eq(@interpolation.parse("${.5} ${5.} ${+2e-2} ${-0}"), [
    Json::number(0.5),
    Json::string(" "),
    Json::number(5.0),
    Json::string(" "),
    Json::number(0.02),
    Json::string(" "),
    Json::number(0.0),
  ])
}

///|
fn expect_invalid(input : String) -> Unit raise {
  try @interpolation.parse(input) catch {
    @interpolation.Invalid(_) => ()
  } noraise {
    _ => fail("expected an expression error for " + input)
  }
}

///|
test "invalid syntax and bounded resources" {
  for
    input in [
      "${@index}", "${@}", "${a@b}", "${f(a: 1e+)}", "${1.2.3}", "${1e999}", "${'unclosed}",
      "${x", "${f(a 1)}",
    ] {
    expect_invalid(input)
  }
  assert_eq(@interpolation.parse(""), [])
  assert_eq(@interpolation.parse("x".repeat(10000)).length(), 1)
  expect_invalid("x".repeat(10001))
  assert_eq(@interpolation.parse("😀".repeat(5000)).length(), 1)
  expect_invalid("😀".repeat(5001))
  assert_eq(@interpolation.parse("${x}".repeat(1000)).length(), 1000)
  expect_invalid("${x}".repeat(1001))
  expect_invalid("${}".repeat(1001))
  assert_eq(
    @interpolation.parse("${".repeat(100) + "x" + "}".repeat(100)).length(),
    1,
  )
  expect_invalid("${".repeat(101) + "x" + "}".repeat(101))
  let nested = StringBuilder()
  nested.write_string("${")
  nested.write_string("f(a:".repeat(100))
  nested.write_string("1")
  nested.write_string(")".repeat(100))
  nested.write_string("}")
  expect_invalid(nested.to_string())
}
