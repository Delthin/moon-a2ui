///|
let create : String =
  #|{"version":"1.0","createSurface":{"surfaceId":"s","catalogId":"https://a2ui.org/specification/v1_0/catalogs/basic/catalog.json"}}

///|
let data : String =
  #|{"version":"1.0","updateDataModel":{"surfaceId":"s","path":"/name","value":"Moon"}}

///|
let data_alt : String =
  #|{"version":"1.0","updateDataModel":{"surfaceId":"s","path":"/name","value":"Luna"}}

///|
let initial_components : String =
  #|{"version":"1.0","updateComponents":{"surfaceId":"s","components":[{"id":"root","component":"Column","children":["child"]},{"id":"child","component":"Text","text":"Hello"}]}}

///|
let component : String =
  #|{"version":"1.0","updateComponents":{"surfaceId":"s","components":[{"id":"child","component":"Text","text":"Hello"}]}}

///|
let component_alt : String =
  #|{"version":"1.0","updateComponents":{"surfaceId":"s","components":[{"id":"child","component":"Text","text":"World"}]}}

///|
let invalid : String =
  #|{"version":"1.0","updateComponents":{"surfaceId":"s","components":[{"id":"child","component":"Text","text":"Hello","variant":"not-a-variant"}]}}

///|
fn apply(store : @a2ui.SurfaceStore, text : String) -> Unit raise {
  store.apply(@a2ui.Message::parse(text))
}

///|
fn main raise {
  let args = @env.args()
  guard args.length() == 4 || args.length() == 5 else {
    fail("usage: bench ITERATIONS WARMUP SAMPLES")
  }
  let offset = args.length() - 3
  let iterations = @string.parse_int(args[offset])
  let warmup = @string.parse_int(args[offset + 1])
  let samples = @string.parse_int(args[offset + 2])
  guard iterations > 0 && warmup > 0 && samples > 0 else {
    fail("counts must be positive")
  }
  let store = @a2ui.SurfaceStore::new(catalogs=@a2ui.CatalogRegistry::basic())
  apply(store, create)
  apply(store, data)
  apply(store, initial_components)
  try apply(store, invalid) catch {
    _ => ()
  } noraise {
    _ => fail("invalid component accepted")
  }
  for
    (name, first, second) in [
      ("data", data, data_alt),
      ("component", component, component_alt),
    ] {
    let mut n = 0
    for _ in 0..<warmup {
      apply(store, if n % 2 == 0 { second } else { first })
      n += 1
    }
    for i in 0..<samples {
      let start = @env.now()
      for _ in 0..<iterations {
        apply(store, if n % 2 == 0 { second } else { first })
        n += 1
      }
      let elapsed = @env.now() - start
      println("sample \{name} \{i + 1} \{elapsed} ms")
    }
    guard store.snapshot("s") is Some(observed) else { fail("missing surface") }
    if name == "data" {
      let expected = if n % 2 == 0 { "Moon" } else { "Luna" }
      guard observed is { "dataModel": { "name": String(actual), .. }, .. } &&
        actual == expected else {
        fail("data update did not commit")
      }
    } else {
      let expected = if n % 2 == 0 { "Hello" } else { "World" }
      guard observed
        is { "components": [_, { "text": String(actual), .. }], .. } &&
        actual == expected else {
        fail("component update did not commit")
      }
    }
  }
  apply(store, data)
  apply(store, component)
  guard store.snapshot("s") is Some(snapshot) else { fail("missing surface") }
  guard snapshot
    is {
      "dataModel": { "name": "Moon", .. },
      "components": [
        { "id": "root", "component": "Column", "children": ["child"], .. },
        { "id": "child", "component": "Text", "text": "Hello", .. },
      ],
      ..
    } else {
    fail("unexpected final state")
  }
  println("verified final state and invalid component rejection")
}
