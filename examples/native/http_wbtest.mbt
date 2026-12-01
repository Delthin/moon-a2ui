///|
test "HTTP framing rejects ambiguous and oversized requests" {
  let request = parse_head("POST /api HTTP/1.1\r\nContent-Length: 65536")
  assert_eq(body_length(request), 65536)
  try
    body_length(parse_head("POST /api HTTP/1.1\r\nContent-Length: 65537"))
  catch {
    TooLarge => ()
    _ => fail("expected body size rejection")
  } noraise {
    _ => fail("expected body size rejection")
  }
  try
    parse_head("POST /api HTTP/1.1\r\nContent-Length: 2\r\ncontent-length: 2")
  catch {
    BadRequest => ()
    _ => fail("expected duplicate header rejection")
  } noraise {
    _ => fail("expected duplicate header rejection")
  }
  try
    body_length(
      parse_head(
        "POST /api HTTP/1.1\r\nTransfer-Encoding: chunked\r\nContent-Length: 2",
      ),
    )
  catch {
    BadRequest => ()
    _ => fail("expected transfer encoding rejection")
  } noraise {
    _ => fail("expected transfer encoding rejection")
  }
}
