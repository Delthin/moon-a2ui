///|
pub struct AgentCapabilities {
  priv supported_catalog_ids : Array[String]
  accepts_inline_catalogs : Bool
  priv wire : Json
}

///|
pub fn AgentCapabilities::from_json(
  value : Json,
) -> AgentCapabilities raise ProtocolError {
  let validator = compile_schema(
    { "$ref": Json::string(schema_base + "agent_capabilities.json") },
    schemas().resources,
  )
  check_schema(validator, value)
  guard value is { "1.0": Object(body), .. } else {
    abort("validated capabilities")
  }
  let ids = if body.get("supportedCatalogIds") is Some(Array(ids)) {
    ids.map(id => {
      match id {
        String(id) => id
        _ => abort("validated catalog ID")
      }
    })
  } else {
    []
  }
  {
    supported_catalog_ids: ids,
    accepts_inline_catalogs: body.get("acceptsInlineCatalogs") ==
    Some(Json::boolean(true)),
    wire: copy_json(value),
  }
}

///|
pub fn AgentCapabilities::new(
  supported_catalog_ids : Array[String],
  accepts_inline_catalogs~ : Bool = false,
) -> AgentCapabilities raise ProtocolError {
  AgentCapabilities::from_json({
    "1.0": {
      "supportedCatalogIds": Json::array(
        supported_catalog_ids.map(Json::string),
      ),
      "acceptsInlineCatalogs": Json::boolean(accepts_inline_catalogs),
    },
  })
}

///|
pub fn AgentCapabilities::supported_catalog_ids(
  self : AgentCapabilities,
) -> Array[String] {
  self.supported_catalog_ids.copy()
}

///|
pub fn AgentCapabilities::to_json(self : AgentCapabilities) -> Json {
  copy_json(self.wire)
}

///|
/// Accepts only explicitly advertised inline catalogs when the agent opted in.
pub fn CatalogRegistry::negotiate(
  self : CatalogRegistry,
  agent : AgentCapabilities,
  renderer : Json,
) -> Array[String] raise ProtocolError {
  let validator = compile_schema(
    { "$ref": Json::string(schema_base + "renderer_capabilities.json") },
    schemas().resources,
  )
  check_schema(validator, renderer)
  guard renderer
    is { "1.0": { "supportedCatalogIds": Array(ids), .. } as body, .. } else {
    abort("validated renderer capabilities")
  }
  let advertised = ids.map(id => {
    match id {
      String(id) => id
      _ => abort("validated catalog ID")
    }
  })
  let inline_ids : Array[String] = []
  if body is { "inlineCatalogs": Array(definitions), .. } {
    guard agent.accepts_inline_catalogs else {
      raise StateError("agent did not accept inline catalogs")
    }
    let pending = []
    let seen : Map[String, Bool] = Map([])
    for definition in definitions {
      let catalog = Catalog::from_json(definition)
      inline_ids.push(catalog.id)
      if !advertised.contains(catalog.id) {
        advertised.push(catalog.id)
      }
      guard !seen.contains(catalog.id) else {
        raise StateError("duplicate inline catalog: " + catalog.id)
      }
      seen[catalog.id] = true
      if self.catalogs.get(catalog.id) is Some(existing) {
        guard existing.definition == catalog.definition else {
          raise StateError(
            "inline catalog conflicts with registered definition: " + catalog.id,
          )
        }
      } else {
        pending.push(catalog)
      }
    }
    for catalog in pending {
      self.add(catalog)
    }
  }
  let no_catalog_list = match agent.wire {
    { "1.0": Object(fields), .. } => !fields.contains("supportedCatalogIds")
    _ => false
  }
  advertised.filter(id => {
    self.catalogs.contains(id) &&
    (
      no_catalog_list ||
      agent.supported_catalog_ids.contains(id) ||
      inline_ids.contains(id)
    )
  })
}
