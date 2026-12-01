import {createRequire} from "node:module";
import {pathToFileURL} from "node:url";
import assert from "node:assert/strict";
import {readFileSync} from "node:fs";

const require = createRequire(new URL("../examples/browser/package.json", import.meta.url));
const version = JSON.parse(readFileSync(new URL("../package.json", pathToFileURL(require.resolve("@a2ui/web_core"))), "utf8")).version;
assert.equal(version, "0.16.1", "requires @a2ui/web_core 0.16.1");
const {MessageProcessor, basicCatalog} = await import(pathToFileURL(require.resolve("@a2ui/web_core/v1_0")));
const create = '{"version":"1.0","createSurface":{"surfaceId":"s","catalogId":"https://a2ui.org/specification/v1_0/catalogs/basic/catalog.json"}}';
const data = '{"version":"1.0","updateDataModel":{"surfaceId":"s","path":"/name","value":"Moon"}}';
const dataAlt = '{"version":"1.0","updateDataModel":{"surfaceId":"s","path":"/name","value":"Luna"}}';
const initialComponents = '{"version":"1.0","updateComponents":{"surfaceId":"s","components":[{"id":"root","component":"Column","children":["child"]},{"id":"child","component":"Text","text":"Hello"}]}}';
const component = '{"version":"1.0","updateComponents":{"surfaceId":"s","components":[{"id":"child","component":"Text","text":"Hello"}]}}';
const componentAlt = '{"version":"1.0","updateComponents":{"surfaceId":"s","components":[{"id":"child","component":"Text","text":"World"}]}}';
const invalid = '{"version":"1.0","updateComponents":{"surfaceId":"s","components":[{"id":"child","component":"Text","text":"Hello","variant":"not-a-variant"}]}}';

const [iterations, warmup, samples] = process.argv.slice(2).map(Number);
assert([iterations, warmup, samples].every(n => Number.isSafeInteger(n) && n > 0), "usage: official.mjs ITERATIONS WARMUP SAMPLES");
const processor = new MessageProcessor([basicCatalog]);
const apply = text => processor.processMessages(JSON.parse(text));
apply(create);
apply(data);
apply(initialComponents);
assert.throws(() => apply(invalid), "invalid component accepted");
for (const [name, first, second] of [["data", data, dataAlt], ["component", component, componentAlt]]) {
  let n = 0;
  for (let i = 0; i < warmup; i++) apply(n++ % 2 === 0 ? second : first);
  for (let sample = 1; sample <= samples; sample++) {
    const start = Date.now();
    for (let i = 0; i < iterations; i++) apply(n++ % 2 === 0 ? second : first);
    console.log(`sample ${name} ${sample} ${Date.now() - start} ms`);
  }
  const current = processor.model.getSurface("s");
  if (name === "data") assert.equal(current.dataModel.get("/name"), n % 2 === 0 ? "Moon" : "Luna");
  else assert.equal(current.componentsModel.get("child").properties.text, n % 2 === 0 ? "Hello" : "World");
}
apply(data);
apply(component);
const surface = processor.model.getSurface("s");
assert.deepEqual(surface.dataModel.get("/"), {name: "Moon"});
assert.deepEqual(surface.componentsModel.get("root").componentTree, {id: "root", component: "Column", children: ["child"]});
assert.deepEqual(surface.componentsModel.get("child").componentTree, {id: "child", component: "Text", text: "Hello"});
console.log("verified final state and invalid component rejection");
