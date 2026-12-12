// HTTP framing adapted from Delthin/moon-license-scan, Apache-2.0.

///|
const HEADER_LIMIT : Int32 = 16 * 1024

///|
const BODY_LIMIT : Int32 = 64 * 1024

///|
priv struct Request {
  verb : String
  target : String
  headers : Map[String, String]
}

///|
priv suberror RequestError {
  BadRequest
  Forbidden
  NotFound
  MethodNotAllowed
  TooLarge
  HeadersTooLarge
  LengthRequired
}

///|
fn http_token(value : StringView) -> Bool {
  if value.is_empty() {
    return false
  }
  for c in value {
    if !(c
      is ('a'..<='z'
      | 'A'..<='Z'
      | '0'..<='9'
      | '!'
      | '#'
      | '$'
      | '%'
      | '&'
      | '\''
      | '*'
      | '+'
      | '-'
      | '.'
      | '^'
      | '_'
      | '`'
      | '|'
      | '~')) {
      return false
    }
  }
  true
}

///|
fn parse_head(head : String) -> Request raise RequestError {
  let lines = head.split("\r\n").collect()
  guard lines.get(0) is Some(start) &&
    start.split(" ").collect() is [verb, target, "HTTP/1.1"] &&
    http_token(verb) &&
    target.has_prefix("/") else {
    raise BadRequest
  }
  for c in target {
    if !(c is ('!'..<='~')) {
      raise BadRequest
    }
  }
  let headers : Map[String, String] = Map([])
  for i in 1..<lines.length() {
    let line = lines[i]
    guard line.find(":") is Some(colon) else { raise BadRequest }
    let name = line[:colon]
    let value = line[colon + 1:]
    guard http_token(name) else { raise BadRequest }
    for c in value {
      if !(c is ('\t' | ' '..<='~')) {
        raise BadRequest
      }
    }
    let name = name.to_owned().to_lower()
    guard !headers.contains(name) else { raise BadRequest }
    headers[name] = value.trim(chars=" \t").to_owned()
  }
  { verb: verb.to_owned(), target: target.to_owned(), headers, }
}

///|
async fn read_head(conn : @socket.Tcp) -> (Request, Bytes) {
  let buf = FixedArray::make(HEADER_LIMIT, b'\x00')
  for used = 0, next = 0; used < HEADER_LIMIT; {
    let n = conn.read(buf, offset=used, max_len=HEADER_LIMIT - used)
    guard n > 0 else { raise BadRequest }
    let end = used + n
    for i in next..<(end - 3) {
      if buf[i] == b'\r' &&
        buf[i + 1] == b'\n' &&
        buf[i + 2] == b'\r' &&
        buf[i + 3] == b'\n' {
        let bytes = Bytes::from_array(buf[:end])
        let head = @utf8.decode(bytes[:i]) catch { _ => raise BadRequest }
        return (parse_head(head), bytes[i + 4:].to_owned())
      }
    }
    continue end, (end - 3).max(0)
  }
  raise HeadersTooLarge
}

///|
fn body_length(req : Request) -> Int32 raise RequestError {
  guard !req.headers.contains("transfer-encoding") &&
    !req.headers.contains("content-encoding") &&
    !req.headers.contains("expect") else {
    raise BadRequest
  }
  let raw = match req.headers.get("content-length") {
    Some(raw) => raw
    None if req.verb == "GET" => "0"
    None => raise LengthRequired
  }
  guard !raw.is_empty() else { raise BadRequest }
  let mut length = 0
  for c in raw {
    guard c is ('0'..<='9') else { raise BadRequest }
    length = length * 10 + c.to_int() - '0'.to_int()
    if length > BODY_LIMIT {
      raise TooLarge
    }
  }
  if req.verb == "GET" && length != 0 {
    raise BadRequest
  }
  length
}

///|
async fn read_json(conn : @socket.Tcp, prefix : Bytes, length : Int32) -> Json {
  guard prefix.length() <= length else { raise BadRequest }
  let bytes = if prefix.length() == length {
    prefix
  } else {
    prefix + conn.read_exactly(length - prefix.length())
  }
  let text = @utf8.decode(bytes[:]) catch { _ => raise BadRequest }
  @a2ui.parse_wire_json(text) catch {
    _ => raise BadRequest
  }
}

///|
priv struct Response {
  status : String
  body : String
}

///|
fn json_reply(status : String, data : Json) -> Response {
  { status, body: data.stringify(), }
}

///|
fn error_reply(status : String, message : String) -> Response {
  json_reply(status, { "error": Json(message) })
}

///|
async fn send_response(conn : @socket.Tcp, response : Response) -> Unit {
  let body = @utf8.encode(response.body[:])
  let head = "HTTP/1.1 \{response.status}\r\nContent-Type: application/json; charset=utf-8\r\nContent-Length: \{body.length()}\r\nConnection: close\r\nCache-Control: no-store\r\nX-Content-Type-Options: nosniff\r\n\r\n"
  conn.write(@utf8.encode(head[:]))
  conn.write(body)
}
