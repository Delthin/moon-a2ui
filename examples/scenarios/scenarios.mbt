///|
pub struct ScenarioSession {
  priv catalog : @a2ui.CatalogRegistry
  priv store : @a2ui.SurfaceStore
  priv mut form : @form.FormSession
  priv mut active : String?
  priv mut task_index : Int32
  priv results : Array[Json]
}

///|
pub fn ScenarioSession::new() -> ScenarioSession raise {
  let catalog = @a2ui.CatalogRegistry::basic()
  {
    catalog,
    store: @a2ui.SurfaceStore::new(catalogs=catalog),
    form: @form.FormSession::new(),
    active: None,
    task_index: 0,
    results: [],
  }
}

///|
fn text(id : String, value : Json) -> @a2ui.Component raise {
  @a2ui.Component::new(id, "Text", properties={ "text": value })
}

///|
fn ScenarioSession::packet(
  self : ScenarioSession,
  messages : Array[@a2ui.Message],
) -> Json {
  let scenario = self.active.unwrap_or("form")
  let state = if scenario == "form" {
    self.form.snapshot()
  } else {
    self.store
    .snapshot(
      if scenario == "plans" {
        "plan_selector"
      } else {
        "validation_job"
      },
    )
    .unwrap_or(Json::null())
  }
  {
    "scenario": Json::string(scenario),
    "messages": Json::array(messages.map(m => m.to_json())),
    "state": state,
  }
}

///|
pub fn ScenarioSession::request(
  self : ScenarioSession,
  request : Json,
) -> Json raise {
  match request {
    { "operation": String("open"), "scenario": String(scenario), .. } => {
      guard ["form", "plans", "tasks"].contains(scenario) else {
        raise Failure::Failure("未知场景")
      }
      let messages = if scenario == "form" {
        self.form = @form.FormSession::new()
        self.form.start()
      } else if scenario == "plans" {
        self.open_plans()
      } else {
        self.open_tasks()
      }
      self.active = Some(scenario)
      self.packet(messages)
    }
    { "operation": String("action"), "action": wire, .. } => {
      let action = @a2ui.Action::from_json(wire)
      let messages = match self.active {
        Some("form") => self.form.submit(action)
        Some("plans") => self.choose_plan(action)
        Some("tasks") => self.check_next(action)
        _ => raise Failure::Failure("请先打开场景")
      }
      self.packet(messages)
    }
    _ => raise Failure::Failure("请求必须指定 open 或 action")
  }
}

///|
fn ScenarioSession::install(
  self : ScenarioSession,
  id : String,
  components : Array[@a2ui.Component],
  data : Json,
) -> Array[@a2ui.Message] raise {
  if self.store.snapshot(id) is Some(_) {
    self.store.apply(@a2ui.Message::delete_surface(id))
  }
  let message = @a2ui.Message::create_surface(
    id,
    catalog_id=@a2ui.basic_catalog_id,
    components~,
    data_model=data,
  )
  self.store.apply(message)
  self.store.validate_complete(id)
  [message]
}

///|
fn ScenarioSession::open_plans(
  self : ScenarioSession,
) -> Array[@a2ui.Message] raise {
  let components = [
    @a2ui.Component::new("root", "Column", properties={
      "children": [
        "heading", "description", "plan", "instances", "choose", "summary",
      ],
    }),
    text("heading", "选择部署方案"),
    text(
      "description", "调整方案与实例数，由 MoonBit 计算月预算。价格是用于演示的估算值。",
    ),
    @a2ui.Component::new("plan", "ChoicePicker", properties={
      "label": "部署方案",
      "variant": "mutuallyExclusive",
      "displayStyle": "chips",
      "value": { "@path": "/selected" },
      "options": [
        { "label": "本地开发 · ¥0 / 实例", "value": "local" },
        { "label": "团队部署 · ¥89 / 实例", "value": "team" },
        { "label": "托管部署 · ¥199 / 实例", "value": "managed" },
      ],
    }),
    @a2ui.Component::new("instances", "Slider", properties={
      "label": "实例数量",
      "min": 1,
      "max": 8,
      "steps": 7,
      "value": { "@path": "/instances" },
    }),
    @a2ui.Component::new("choose", "Button", properties={
      "child": "choose_label",
      "variant": "primary",
      "action": {
        "event": {
          "name": "choose_plan",
          "context": {
            "selected": { "@path": "/selected" },
            "instances": { "@path": "/instances" },
          },
        },
      },
    }),
    text("choose_label", "计算预算"),
    text("summary", { "@path": "/summary" }),
  ]
  self.install("plan_selector", components, {
    "selected": ["team"],
    "instances": 2,
    "summary": "选择方案后计算预算。",
    "total": 0,
  })
}

///|
fn ScenarioSession::choose_plan(
  self : ScenarioSession,
  action : @a2ui.Action,
) -> Array[@a2ui.Message] raise {
  guard action.surface_id == "plan_selector" &&
    action.source_component_id == "choose" &&
    action.name == "choose_plan" else {
    raise Failure::Failure("操作不属于当前方案表单")
  }
  guard action.context()
    is { "selected": Array(selected), "instances": Number(instances, ..), .. } &&
    selected.length() == 1 &&
    instances >= 1 &&
    instances <= 8 &&
    instances == instances.to_int().to_double() else {
    raise Failure::Failure("请选择一个方案及 1 至 8 个实例")
  }
  guard selected[0] is String(plan) else {
    raise Failure::Failure("无效方案")
  }
  let (name, price) = match plan {
    "local" => ("本地开发", 0)
    "team" => ("团队部署", 89)
    "managed" => ("托管部署", 199)
    _ => raise Failure::Failure("未知方案")
  }
  let total = price * instances.to_int()
  let data : Json = {
    "selected": Json::array(selected),
    "instances": Json::number(instances),
    "total": Json::number(total.to_double()),
    "summary": Json::string(
      name +
      " · " +
      instances.to_int().to_string() +
      " 个实例，月预算 ¥" +
      total.to_string(),
    ),
  }
  let message = @a2ui.Message::update_data("plan_selector", data)
  self.store.apply(message)
  [message]
}

///|
fn ScenarioSession::open_tasks(
  self : ScenarioSession,
) -> Array[@a2ui.Message] raise {
  self.task_index = 0
  self.results.clear()
  let components = [
    @a2ui.Component::new("root", "Column", properties={
      "children": ["heading", "description", "progress", "results", "next"],
    }),
    text("heading", "检查 A2UI 界面包"),
    text(
      "description", "逐项执行真实的消息往返、目录约束和循环引用检查。每次操作都会更新同一任务界面。",
    ),
    text("progress", { "@path": "/progress" }),
    @a2ui.Component::new("results", "Column", properties={
      "children": { "componentId": "result_item", "path": "/results" },
    }),
    text("result_item", { "@path": "message" }),
    @a2ui.Component::new("next", "Button", properties={
      "child": "next_label",
      "variant": "primary",
      "@checks": [{ "condition": { "@path": "/canRun" } }],
      "action": { "event": { "name": "next_check" } },
    }),
    text("next_label", { "@path": "/buttonLabel" }),
  ]
  self.install("validation_job", components, {
    "progress": "等待开始 · 0 / 3",
    "results": [],
    "canRun": true,
    "buttonLabel": "开始检查",
  })
}

///|
fn ScenarioSession::check_next(
  self : ScenarioSession,
  action : @a2ui.Action,
) -> Array[@a2ui.Message] raise {
  guard action.surface_id == "validation_job" &&
    action.source_component_id == "next" &&
    action.name == "next_check" &&
    self.task_index < 3 else {
    raise Failure::Failure("当前任务没有可执行步骤")
  }
  let result = match self.task_index {
    0 => {
      let input = @a2ui.Message::update_data("probe", {
        "name": "完整往返",
        "values": [1, 2, 3],
      })
      let decoded = @a2ui.Message::parse(input.to_json().stringify())
      guard decoded.to_json() == input.to_json() else {
        fail("消息往返检查失败")
      }
      "消息往返：通过，字段和值保持一致。"
    }
    1 => {
      try
        self.catalog.validate_component(
          @a2ui.Component::new("probe", "Text", properties={
            "text": "x",
            "variant": "not_a_variant",
          }),
          catalog_id=@a2ui.basic_catalog_id,
        )
      catch {
        @a2ui.Invalid(path="/variant", ..) => ()
        error => raise error
      } noraise {
        _ => fail("目录校验未拦截无效变体")
      }
      "目录约束：通过，无效组件属性已拦截。"
    }
    _ => {
      let probe = @a2ui.SurfaceStore::new(catalogs=self.catalog)
      try
        probe.apply(
          @a2ui.Message::create_surface(
            "probe",
            catalog_id=@a2ui.basic_catalog_id,
            components=[
              @a2ui.Component::new("root", "Column", properties={
                "children": ["root"],
              }),
            ],
            data_model={},
          ),
        )
      catch {
        @a2ui.StateError(reason) if reason.has_prefix(
            "component reference cycle",
          ) => ()
        error => raise error
      } noraise {
        _ => fail("引用图校验未拦截循环")
      }
      "引用完整性：通过，循环引用已拦截。"
    }
  }
  self.task_index += 1
  self.results.push({ "message": Json::string(result) })
  let complete = self.task_index == 3
  let message = @a2ui.Message::update_data("validation_job", {
    "progress": Json::string(
      (if complete { "检查完成" } else { "检查进行中" }) +
      " · " +
      self.task_index.to_string() +
      " / 3",
    ),
    "results": Json::array(self.results.copy()),
    "canRun": Json::boolean(!complete),
    "buttonLabel": Json::string(
      if complete {
        "检查完成"
      } else {
        "检查下一项"
      },
    ),
  })
  self.store.apply(message)
  [message]
}
