///|
// Treat the application and renderer as separate peers. Only protocol messages
// may change the renderer; the returned state is an independent cross-check.
fn main raise {
  let app = @scenarios.ScenarioSession::new()
  let ui = @a2ui.Runtime::new()
  fn exchange(input : Json, id : String) -> Unit raise {
    guard app.request(input)
      is { "messages": Array(messages), "state": expected, .. } else {
      fail("missing scenario response")
    }
    for wire in messages {
      ui.apply(@a2ui.Message::parse(wire.stringify()))
    }
    ui.validate_complete(id)
    assert_true(ui.snapshot(id) == Some(expected))
  }
  fn open(scenario : String, id : String) -> Unit raise {
    exchange({ "operation": "open", "scenario": Json::string(scenario) }, id)
  }
  fn fill(id : String, field : String, input : Json) -> Unit raise {
    guard ui.snapshot(id) is Some({ "components": Array(items), .. }) else {
      fail("missing surface")
    }
    for item in items {
      if item is { "id": String(name), "value": binding, .. } && name == field {
        return ui.write_binding(
          @a2ui.EvaluationContext::root(id),
          binding,
          input,
        )
      }
    }
    fail("missing input: " + field)
  }
  fn click(id : String, button : String) -> @a2ui.RendererMessage? raise {
    ui.activate(id, button, "2026-12-01T12:00:00Z")
  }
  fn submit(id : String, button : String) -> Unit raise {
    guard click(id, button) is Some(@a2ui.UserAction(action)) else {
      fail("expected a user action")
    }
    exchange({ "operation": "action", "action": action.to_json() }, id)
  }
  fn show(id : String, component : String, expected : String) -> Unit raise {
    guard ui.component_properties(id, component) is { "text": String(text), .. } else {
      fail("expected text")
    }
    assert_eq(text, expected)
    println(text)
  }

  let form = "project-form"
  open("form", form)
  fill(form, "name", "智能客服助手")
  submit(form, "submit")
  show(form, "result", "已确认项目：智能客服助手")

  let plans = "plan_selector"
  open("plans", plans)
  fill(plans, "plan", ["managed"])
  fill(plans, "instances", 3)
  submit(plans, "choose")
  show(plans, "summary", "托管部署 · 3 个实例，月预算 ¥597")

  let tasks = "validation_job"
  open("tasks", tasks)
  for _ in 0..<3 {
    submit(tasks, "next")
  }
  let rows = ui.template_contexts(
    @a2ui.EvaluationContext::root(tasks),
    "/results",
  )
  assert_eq(rows.length(), 3)
  for row in rows {
    guard ui.component_properties(tasks, "result_item", scope=row.scope)
      is { "text": String(result), .. } &&
      result.contains("通过") else {
      fail("missing check result")
    }
  }
  assert_true(click(tasks, "next") is None)
  show(tasks, "progress", "检查完成 · 3 / 3")
}
