///|
pub struct MetadataChange {
  surface_id : String
  component_id : String?
  previous : Json
  current : Json
}

///|
fn component_metadata(component : Json) -> Json {
  match component {
    { "@metadata": metadata, .. } => metadata
    _ => Json::empty_object()
  }
}

///|
pub fn SurfaceStore::on_metadata_changed(
  self : SurfaceStore,
  listener : (MetadataChange) -> Unit,
) -> Int32 {
  self.next_listener += 1
  self.metadata_listeners[self.next_listener] = listener
  self.next_listener
}

///|
pub fn SurfaceStore::remove_metadata_listener(
  self : SurfaceStore,
  id : Int32,
) -> Unit {
  self.metadata_listeners.remove(id)
}

///|
fn SurfaceStore::metadata_changed(
  self : SurfaceStore,
  surface_id : String,
  component_id : String?,
  previous : Json,
  current : Json,
) -> Unit {
  if previous == current {
    return
  }
  let ids = self.metadata_listeners.keys().collect()
  for id in ids {
    guard self.metadata_listeners.get(id) is Some(listener) else { continue }
    listener({
      surface_id,
      component_id,
      previous: copy_json(previous),
      current: copy_json(current),
    })
  }
}

///|
pub fn SurfaceStore::metadata(
  self : SurfaceStore,
  surface_id : String,
  component_id? : String,
) -> Json raise ProtocolError {
  guard self.surfaces.get(surface_id) is Some(surface) else {
    raise StateError("unknown surface: " + surface_id)
  }
  if component_id is Some(id) {
    guard surface.components.get(id) is Some(component) else {
      raise StateError("unknown component: " + id)
    }
    copy_json(component_metadata(component))
  } else {
    copy_json(surface.metadata)
  }
}

///|
pub fn SurfaceStore::set_metadata(
  self : SurfaceStore,
  surface_id : String,
  metadata : Json,
  component_id? : String,
) -> Unit raise ProtocolError {
  let fields = object(metadata, "/metadata")
  allowed_fields(fields, ["extensions"], "/metadata")
  if fields.get("extensions") is Some(extensions) {
    for name, _ in object(extensions, "/metadata/extensions") {
      guard identifier(name) else {
        raise Invalid(
          path="/metadata/extensions/" + name,
          reason="invalid extension identifier",
        )
      }
    }
  }
  let previous = self.metadata(surface_id, component_id?)
  if previous == metadata {
    return
  }
  let surface = self.surfaces[surface_id]
  if component_id is Some(id) {
    let fields = object(copy_json(surface.components[id]), "")
    if object(metadata, "").is_empty() {
      fields.remove("@metadata")
    } else {
      fields["@metadata"] = copy_json(metadata)
    }
    surface.components[id] = Json::object(fields)
  } else {
    surface.metadata = copy_json(metadata)
  }
  self.metadata_changed(surface_id, component_id, previous, metadata)
}

///|
pub fn SurfaceStore::set_extension(
  self : SurfaceStore,
  surface_id : String,
  key : String,
  value : Json,
  component_id? : String,
) -> Unit raise ProtocolError {
  let metadata = object(self.metadata(surface_id, component_id?), "")
  let extensions = object(
    metadata.get("extensions").unwrap_or(Json::empty_object()),
    "",
  )
  extensions[key] = copy_json(value)
  self.set_metadata(
    surface_id,
    { "extensions": Json::object(extensions) },
    component_id?,
  )
}

///|
pub fn SurfaceStore::remove_extension(
  self : SurfaceStore,
  surface_id : String,
  key : String,
  component_id? : String,
) -> Unit raise ProtocolError {
  let metadata = object(self.metadata(surface_id, component_id?), "")
  let extensions = object(
    metadata.get("extensions").unwrap_or(Json::empty_object()),
    "",
  )
  extensions.remove(key)
  self.set_metadata(
    surface_id,
    if extensions.is_empty() {
      Json::empty_object()
    } else {
      { "extensions": Json::object(extensions) }
    },
    component_id?,
  )
}
