///|
let session : Ref[@scenarios.ScenarioSession?] = Ref(None)

///|
#export_name("request")
pub fn request(text : String) -> String {
  try {
    guard text.length() <= 65536 && @utf8.encode(text[:]).length() <= 65536 else {
      fail("请求超过 64 KiB")
    }
    let input = @a2ui.parse_wire_json(text)
    let current = match session.val {
      Some(current) => current
      None => {
        let current = @scenarios.ScenarioSession::new()
        session.val = Some(current)
        current
      }
    }
    current.request(input).stringify()
  } catch {
    error => {
      let message = match error {
        Failure::Failure(message) => message
        _ => error.to_string()
      }
      Json::object({ "error": Json::string(message) }).stringify()
    }
  }
}
