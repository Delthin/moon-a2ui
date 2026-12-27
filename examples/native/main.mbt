///|
async fn route(
  session : @scenarios.ScenarioSession,
  conn : @socket.Tcp,
) -> Response {
  let (req, prefix) = @async.with_timeout(5000, () => read_head(conn))
  let origin = req.headers.get("origin")
  guard origin is None ||
    origin == Some("http://127.0.0.1:4178") ||
    origin == Some("http://localhost:4178") else {
    raise Forbidden
  }
  match req.target {
    "/health" => {
      guard req.verb == "GET" else { raise MethodNotAllowed }
      ignore(body_length(req))
      guard prefix.is_empty() else { raise BadRequest }
      json_reply("200 OK", { "backend": "native" })
    }
    "/api" => {
      guard req.verb == "POST" else { raise MethodNotAllowed }
      let length = body_length(req)
      let body = @async.with_timeout(15000, () => {
        read_json(conn, prefix, length)
      })
      let result = session.request(body) catch {
        Failure::Failure(message) =>
          return error_reply("400 Bad Request", message)
        _ => return error_reply("400 Bad Request", "Invalid scenario request.")
      }
      json_reply("200 OK", result)
    }
    _ => raise NotFound
  }
}

///|
fn request_error(error : Error) -> Response {
  match error {
    Forbidden => error_reply("403 Forbidden", "Origin is not allowed.")
    NotFound => error_reply("404 Not Found", "Route not found.")
    MethodNotAllowed =>
      error_reply("405 Method Not Allowed", "Method not allowed.")
    TooLarge =>
      error_reply("413 Content Too Large", "Request body exceeds 64 KiB.")
    HeadersTooLarge =>
      error_reply(
        "431 Request Header Fields Too Large", "Request headers exceed 16 KiB.",
      )
    LengthRequired =>
      error_reply("411 Length Required", "Content-Length is required.")
    @async.TimeoutError =>
      error_reply("408 Request Timeout", "Request timed out.")
    _ => error_reply("400 Bad Request", "Invalid request.")
  }
}

///|
async fn main {
  let session = @scenarios.ScenarioSession::new()
  let port = if @env.args() is [_, "--ephemeral"] { 0 } else { 4180 }
  let addr = @socket.Addr::parse("127.0.0.1:\{port}")
  let listener = @socket.TcpServer(addr, dual_stack=false)
  @stdio.stdout.write("Native demo: http://127.0.0.1:\{listener.addr.port()}\n")
  listener.run_forever(max_connections=4, (conn, _) => {
    let response = route(session, conn) catch { error => request_error(error) }
    @async.with_timeout(15000, () => send_response(conn, response))
  })
}
