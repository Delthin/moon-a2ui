///|
test "form action changes the original surface through protocol updates" {
  let session = @form.FormSession::new()
  assert_eq(session.start().length(), 1)
  let action = @a2ui.Action::from_json({
    "version": "1.0",
    "action": {
      "name": "submit_project",
      "surfaceId": "project-form",
      "sourceComponentId": "submit",
      "timestamp": "2026-12-01T12:00:00Z",
      "context": { "name": "Release plan" },
    },
  })
  let before = session.snapshot()
  let wire = action.to_json()
  guard wire is { "action": Object(body), .. } else { fail("missing action") }
  body["context"] = { "name": " \t " }
  try session.submit(@a2ui.Action::from_json(wire)) catch {
    Failure::Failure("请输入项目名称") => ()
    error => raise error
  } noraise {
    _ => fail("blank project accepted")
  }
  assert_true(before == session.snapshot())
  assert_eq(session.submit(action).length(), 2)
  guard session.snapshot()
    is {
      "dataModel": { "name": String(name), "result": String(result), .. },
      ..
    } else {
    fail("missing form state")
  }
  assert_eq(name, "Release plan")
  assert_eq(result, "已确认项目：Release plan")
}
