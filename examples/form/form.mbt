///|
pub struct FormSession {
  priv store : @a2ui.SurfaceStore
}

///|
pub fn FormSession::new() -> FormSession {
  { store: @a2ui.SurfaceStore::new(), }
}

///|
pub fn FormSession::start(self : FormSession) -> Array[@a2ui.Message] raise {
  let components = [
    @a2ui.Component::new("root", "Column", properties={
      "children": ["heading", "name", "submit", "result"],
    }),
    @a2ui.Component::new("heading", "Text", properties={
      "text": "创建你的项目",
    }),
    @a2ui.Component::new("name", "TextField", properties={
      "label": "项目名称",
      "value": { "@path": "/name" },
      "variant": "shortText",
    }),
    @a2ui.Component::new("submit", "Button", properties={
      "child": "submit_label",
      "action": {
        "event": {
          "name": "submit_project",
          "context": { "name": { "@path": "/name" } },
        },
      },
    }),
    @a2ui.Component::new("submit_label", "Text", properties={
      "text": "确认项目",
    }),
    @a2ui.Component::new("result", "Text", properties={
      "text": { "@path": "/result" },
      "@accessibility": { "live": "polite" },
    }),
  ]
  let message = @a2ui.Message::create_surface(
    "project-form",
    catalog_id="https://a2ui.org/specification/v1_0/catalogs/basic/catalog.json",
    components~,
    data_model={
      "name": "Moon A2UI",
      "result": "填写名称后提交，结果由 MoonBit 生成。",
    },
  )
  self.store.apply(message)
  [message]
}

///|
pub fn FormSession::submit(
  self : FormSession,
  action : @a2ui.Action,
) -> Array[@a2ui.Message] raise {
  guard action.surface_id == "project-form" &&
    action.source_component_id == "submit" &&
    action.name == "submit_project" else {
    raise Failure::Failure("Action does not belong to this form")
  }
  guard action.context() is { "name": String(name), .. } &&
    !name.trim().is_empty() else {
    raise Failure::Failure("请输入项目名称")
  }
  let messages = [
    @a2ui.Message::update_data("project-form", Json::string(name), path="/name"),
    @a2ui.Message::update_data(
      "project-form",
      Json::string("已确认项目：" + name),
      path="/result",
    ),
  ]
  for message in messages {
    self.store.apply(message)
  }
  messages
}

///|
pub fn FormSession::snapshot(self : FormSession) -> Json {
  self.store.snapshot("project-form").unwrap_or(Json::null())
}
