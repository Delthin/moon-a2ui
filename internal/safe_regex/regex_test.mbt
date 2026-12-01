///|
fn rejected(pattern : String) -> Bool {
  try @safe_regex.matches(pattern, "test") catch {
    _ => true
  } noraise {
    _ => false
  }
}

///|
test "dialect matching and safety" {
  assert_true(@safe_regex.matches("^[a-z]+@[a-z]+\\.com$", "x@y.com"))
  assert_true(@safe_regex.matches("^(?=.*\\d).{8,}$", "hello123"))
  assert_true(@safe_regex.matches("\\w+\\s+\\w+", "a b"))
  for pattern in ["(a+)+$", "(a|ab)*c", "\\d+\\s*\\d+", "(\\w)\\1"] {
    assert_true(rejected(pattern))
  }
  assert_false(@safe_regex.matches("a$", "a\n"))
  assert_true(@safe_regex.matches("^\\u{1F600}+$", "😀😀"))
  assert_true(@safe_regex.matches("^(?!.*\\s).+$", "abc"))
  assert_false(@safe_regex.matches("^(?!.*\\s).+$", "a b"))
  assert_true(@safe_regex.matches("\\babc\\B", "abcd"))
  assert_false(@safe_regex.matches("^.$", "\n"))
  assert_false(@safe_regex.matches(".", "😀".repeat(4097)))
  assert_true(rejected("😀".repeat(257)))
  assert_true(@safe_regex.matches("^😀{2}$", "😀😀"))
  assert_true(@safe_regex.matches("^[^a-c]+$", "xyz"))
  assert_true(rejected("(?<=a)b"))
  assert_true(rejected("[z-a]"))
}
