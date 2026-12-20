///|
fn CatalogRegistry::validate_resolved(
  self : CatalogRegistry,
  fields : Map[String, Json],
  args : Json,
  catalog_id : String,
  caller : Caller,
) -> Unit raise ProtocolError {
  let call = fields.copy()
  if fields.contains("args") || args != Json::empty_object() {
    call["args"] = literal_wire(args)
  }
  self.validate_call(Json::object(call), catalog_id~, caller~)
}

///|
fn literal_wire(value : Json) -> Json {
  match value {
    Object(fields) => {
      let escaped = Map([])
      for key, item in fields {
        escaped[if key.has_prefix("@") { "@" + key } else { key }] = literal_wire(
          item,
        )
      }
      Json::object(escaped)
    }
    Array(items) => Json::array(items.map(literal_wire))
    _ => copy_json(value)
  }
}

///|
fn coerce_dynamic(
  value : Json,
  schema : Json,
  catalog : Json,
  depth : Int32,
) -> Json raise ProtocolError {
  guard depth < 100 else {
    raise RuntimeError(
      code="EXPRESSION_ERROR",
      reason="argument schema depth exceeded",
    )
  }
  if schema is { "$ref": String(reference), .. } {
    if reference.has_suffix("#/$defs/DynamicBoolean") {
      return Json::boolean(coerce_boolean(value))
    }
    if schema_pointer(catalog, reference) is Some(target) {
      return coerce_dynamic(value, target, catalog, depth + 1)
    }
  }
  if value is Object(fields) &&
    schema is { "properties": Object(properties), .. } {
    let result = fields.copy()
    for name, child in fields {
      if properties.get(name) is Some(child_schema) {
        result[name] = coerce_dynamic(child, child_schema, catalog, depth + 1)
      }
    }
    return Json::object(result)
  }
  if value is Array(items) && schema is { "items": child_schema, .. } {
    return Json::array(
      items.map(item => coerce_dynamic(item, child_schema, catalog, depth + 1)),
    )
  }
  value
}

///|
pub fn Runtime::component_properties(
  self : Runtime,
  surface_id : String,
  component_id : String,
  scope~ : String = "/",
  index? : Int32,
) -> Json raise ProtocolError {
  guard self.store.surfaces.get(surface_id) is Some(surface) &&
    surface.components.get(component_id) is Some(component) else {
    raise StateError("unknown component")
  }
  let (catalog, definition) = self.catalogs.component_definition(
    component,
    surface.catalog_id,
  )
  let (properties, _) = component_shape(definition, "/component")
  let context = {
    ..EvaluationContext::root(surface_id, catalog_id=catalog.id),
    scope,
    index,
  }
  let resolved = Map([])
  let mut pending = None
  for key, value in object(component, "/component") {
    if ["id", "component", "@catalogId", "@metadata", "@checks", "action"].contains(
        key,
      ) {
      continue
    }
    let result = self.evaluate(value, context) catch {
      RuntimeError(code="PENDING", reason~) => {
        if pending is None {
          pending = Some(reason)
        }
        continue
      }
      error => {
        self.binding_error(error, surface_id)
        resolved[key] = Json::null()
        continue
      }
    }
    resolved[key] = if properties.get(key) is Some(schema) {
      coerce_dynamic(result, schema, catalog.definition, 0)
    } else {
      result
    }
  }
  if pending is Some(id) {
    raise RuntimeError(code="PENDING", reason=id)
  }
  Json::object(resolved)
}

///|
fn Runtime::binding_error(
  self : Runtime,
  error : ProtocolError,
  surface_id : String,
) -> Unit {
  let (text, surface_id, function_call_id) = match error {
    CallFailed(id~, message~, ..) => (message, None, Some(id))
    _ => ((error : Error).to_string(), Some(surface_id), None)
  }
  let report = RendererError::new(
    "EXPRESSION_ERROR",
    text,
    surface_id?,
    function_call_id?,
  ) catch {
    _ => abort("valid expression error")
  }
  self.outgoing.push(Error(report))
}

///|
priv struct ComponentWatch {
  surface_id : String
  component_id : String
  scope : String
  index : Int32?
  callback : (Json?) -> Unit
  mut previous : Json?
}

///|
/// Calls the observer only when resolved properties change; None means deletion.
pub fn Runtime::watch_component(
  self : Runtime,
  surface_id : String,
  component_id : String,
  callback : (Json?) -> Unit,
  scope~ : String = "/",
  index? : Int32,
) -> Int32 raise ProtocolError {
  guard self.store.surfaces.get(surface_id) is Some(surface) &&
    surface.components.contains(component_id) else {
    raise StateError("unknown component")
  }
  self.next_watch += 1
  let id = self.next_watch
  self.watches[id] = {
    surface_id,
    component_id,
    scope,
    index,
    callback,
    previous: None,
  }
  self.watch_ids.get_or_init(surface_id, () => Map([]))[id] = ()
  self.update_watch(id)
  id
}

///|
pub fn Runtime::unwatch(self : Runtime, id : Int32) -> Unit {
  guard self.watches.get(id) is Some(watch) else { return }
  self.watches.remove(id)
  if self.watch_ids.get(watch.surface_id) is Some(ids) {
    ids.remove(id)
    if ids.is_empty() {
      self.watch_ids.remove(watch.surface_id)
    }
  }
}

///|
fn Runtime::update_watches(self : Runtime, surface_id : String) -> Unit {
  guard self.watch_ids.get(surface_id) is Some(ids) else { return }
  // Detach the old generation before a callback can recreate this surface.
  let deleted = !self.store.surfaces.contains(surface_id)
  if deleted {
    self.watch_ids.remove(surface_id)
  }
  for id in ids.keys().collect() {
    if deleted {
      if self.watches.get(id) is Some(watch) {
        self.watches.remove(id)
        (watch.callback)(None)
      }
    } else {
      self.update_watch(id)
    }
  }
}

///|
fn Runtime::update_watch(self : Runtime, id : Int32) -> Unit {
  // A previous callback in this dispatch may have disposed the view.
  guard self.watches.get(id) is Some(watch) else { return }
  let index = watch.index
  let next = self.component_properties(
    watch.surface_id,
    watch.component_id,
    scope=watch.scope,
    index?,
  ) catch {
    RuntimeError(code="PENDING", ..) => return
    error => return self.binding_error(error, watch.surface_id)
  }
  if self.watches.contains(id) && watch.previous != Some(next) {
    watch.previous = Some(copy_json(next))
    (watch.callback)(Some(copy_json(next)))
  }
}
