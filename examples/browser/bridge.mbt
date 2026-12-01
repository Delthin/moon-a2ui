///|
let session : Ref[@scenarios.ScenarioSession?] = Ref(None)

///|
pub fn request(text : String) -> String {
  try {
    guard text.length() <= 65536 else {
      fail("请求文本超过 65,536 个 UTF-16 单元")
    }
    let input = @json.parse(
      text,
      max_nesting_depth=64,
      reject_duplicate_keys=true,
      preserve_number_repr=true,
    )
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
