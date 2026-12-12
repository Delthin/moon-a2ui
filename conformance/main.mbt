///|
fn validate(
  schema : String,
  value : Json,
  registry : @a2ui.CatalogRegistry,
  catalog_id : String,
) -> Unit raise {
  match schema {
    "agent_to_renderer.json" => {
      ignore(@a2ui.AgentMessage::from_json(value))
      if value is { "callRendererFunction": { "callFunction": call, .. }, .. } {
        registry.validate_call(call, catalog_id~, caller=@a2ui.Agent)
      }
      let components = match value {
        { "updateComponents": { "components": Array(items), .. }, .. } => items
        { "createSurface": { "components": Array(items), .. }, .. } => items
        _ => []
      }
      for item in components {
        let component = @a2ui.Component::from_json(item)
        registry.validate_component(component, catalog_id~)
      }
    }
    "renderer_to_agent.json" => {
      ignore(@a2ui.RendererMessage::from_json(value))
      if value is { "callAgentFunction": { "callFunction": call, .. }, .. } {
        registry.validate_call(call, catalog_id~, caller=@a2ui.Renderer)
      }
    }
    "catalog_definition.json" => ignore(@a2ui.Catalog::from_json(value))
    "agent_capabilities.json" =>
      ignore(@a2ui.AgentCapabilities::from_json(value))
    _ => fail("unsupported schema: " + schema)
  }
}

///|
async fn main {
  let args = @env.args()
  guard args.length() == 3 else { fail("expected CASES_DIR RESULTS_JSON") }
  let registry = @a2ui.CatalogRegistry::basic()
  let custom_definition = @json.parse(
    @fs.read_text(args[1] + "/../testing_catalog.json"),
  )
  guard custom_definition is Object(fields) else {
    fail("testing catalog must be an object")
  }
  fields["catalogId"] = Json::string(@a2ui.basic_catalog_id)
  let custom = @a2ui.Catalog::from_json(custom_definition)
  let custom_registry = @a2ui.CatalogRegistry::new([custom])
  let files = @fs.readdir(args[1], sort=true)
  let groups : Array[Json] = []
  let mut total = 0
  let mut passed = 0
  let mut failed = 0
  let mut unsupported = 0
  for file in files {
    if !file.has_suffix(".json") {
      continue
    }
    let suite = @json.parse(@fs.read_text(args[1] + "/" + file))
    guard suite is { "tests": Array(tests), .. } else {
      fail("missing tests in " + file)
    }
    let schema = if suite is { "schema": String(name), .. } {
      name
    } else {
      "agent_to_renderer.json"
    }
    let custom_catalog = suite is { "catalog": String(_), .. }
    let supported = [
      "agent_to_renderer.json", "renderer_to_agent.json", "catalog_definition.json",
      "agent_capabilities.json",
    ].contains(schema)
    let selected_registry = if custom_catalog {
      custom_registry
    } else {
      registry
    }
    let catalog_id = if custom_catalog {
      custom.id
    } else {
      @a2ui.basic_catalog_id
    }
    let mut group_passed = 0
    let mut group_failed = 0
    let mut group_unsupported = 0
    let results : Array[Json] = []
    for i, case_data in tests {
      guard case_data is { "data": data, .. } else {
        fail("missing data in " + file)
      }
      let description = if case_data is { "description": String(text), .. } {
        text
      } else {
        "Test #{i + 1}"
      }
      let expected = if case_data is { "valid": False, .. } {
        false
      } else {
        true
      }
      total += 1
      if !supported {
        unsupported += 1
        group_unsupported += 1
        results.push({
          "index": Json::number((i + 1).to_double()),
          "description": Json::string(description),
          "expected": Json::boolean(expected),
          "actual": Json::null(),
          "reason": Json::string("No matching public API for schema " + schema),
        })
        continue
      }
      let error = try {
        validate(schema, data, selected_registry, catalog_id)
        None
      } catch {
        err => Some(err.to_string())
      }
      let actual = error is None
      if expected == actual {
        passed += 1
        group_passed += 1
      } else {
        failed += 1
        group_failed += 1
        results.push({
          "index": Json::number((i + 1).to_double()),
          "description": Json::string(description),
          "expected": Json::boolean(expected),
          "actual": Json::boolean(actual),
          "reason": Json::string(
            error.unwrap_or("SDK accepted data expected invalid"),
          ),
        })
      }
    }
    groups.push({
      "file": Json::string(file),
      "schema": Json::string(schema),
      "total": Json::number(tests.length().to_double()),
      "passed": Json::number(group_passed.to_double()),
      "failed": Json::number(group_failed.to_double()),
      "unsupported": Json::number(group_unsupported.to_double()),
      "details": Json::array(results),
    })
    println(
      file +
      ": pass=" +
      group_passed.to_string() +
      " fail=" +
      group_failed.to_string() +
      " unsupported=" +
      group_unsupported.to_string(),
    )
  }
  let lines = @fs.read_text(args[1] + "/contact_form_example.jsonl")
    .split("\n")
    .to_array()
  let example = @a2ui.Runtime::new(catalogs=registry)
  let example_results : Array[Json] = []
  let mut example_total = 0
  let mut example_passed = 0
  let mut example_failed = 0
  for i, line in lines {
    if line.trim().is_empty() {
      continue
    }
    let error = try {
      let update = @a2ui.Message::parse(line.to_owned())
      example.apply(update)
      let surface = update.surface_id()
      match update.kind() {
        "updateComponents" => example.validate_complete(surface)
        "updateDataModel" => {
          guard example.component_properties(surface, "first_name_field")
            is { "value": "John", .. } else {
            fail("the contact form did not bind the supplied first name")
          }
        }
        "deleteSurface" => assert_true(example.snapshot(surface) is None)
        _ => ()
      }
      None
    } catch {
      err => Some(err.to_string())
    }
    example_total += 1
    total += 1
    if error is Some(reason) {
      failed += 1
      example_failed += 1
      example_results.push({
        "index": Json::number((i + 1).to_double()),
        "expected": true,
        "actual": false,
        "reason": Json::string(reason),
      })
    } else {
      passed += 1
      example_passed += 1
    }
  }
  groups.push({
    "file": "contact_form_example.jsonl",
    "schema": "agent_to_renderer.json",
    "total": Json::number(example_total.to_double()),
    "passed": Json::number(example_passed.to_double()),
    "failed": Json::number(example_failed.to_double()),
    "unsupported": 0,
    "details": Json::array(example_results),
  })
  guard groups.length() == 18 && example_total == 4 && total == 182 else {
    fail(
      "Incomplete fixture set: expected 17 JSON suites and the four-message contact form from the pinned A2UI revision",
    )
  }
  let report : Json = {
    "scope": "Official cases/*.json and contact_form_example.jsonl; SDK typed validation, catalog validation and live contact-form lifecycle; testing catalog aliases catalogId to Basic id for official catalog.json replacement; catalog definitions include SDK catalog rules",
    "total": Json::number(total.to_double()),
    "passed": Json::number(passed.to_double()),
    "failed": Json::number(failed.to_double()),
    "unsupported": Json::number(unsupported.to_double()),
    "groups": Json::array(groups),
  }
  @fs.write_text(args[2], report.stringify(indent=2))
  println(
    "total=" +
    total.to_string() +
    " pass=" +
    passed.to_string() +
    " fail=" +
    failed.to_string() +
    " unsupported=" +
    unsupported.to_string(),
  )
  if failed > 0 || unsupported > 0 {
    fail("conformance has failures or unsupported cases; see report")
  }
}
