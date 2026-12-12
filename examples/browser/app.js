import "@a2ui/lit";
import { MessageProcessor } from "@a2ui/web_core";
import { basicCatalog } from "@a2ui/web_core/catalogs/basic/v1";

const view = document.querySelector("#surface");
const status = document.querySelector("#status");
const backend = document.querySelector("#backend");
const runtimeLabel = document.querySelector("#runtime-label");
const trace = document.querySelector("#trace");
const history = document.querySelector("#history");
const timing = document.querySelector("#timing");
const tabs = [...document.querySelectorAll("[data-scenario]")];
const names = { form: "信息填写", plans: "方案选择", tasks: "任务跟踪" };
let scenario = "form";
let processor;
let jsRequest;
const localHost = ["127.0.0.1", "localhost", "[::1]"].includes(location.hostname);
const nativeOption = backend.querySelector('option[value="native"]');
if (!localHost) {
  nativeOption.disabled = true;
  nativeOption.textContent = "Native（在本机运行）";
  const intro = document.querySelector(".intro");
  intro.textContent = "在浏览器中完成信息填写、方案选择与任务跟踪，体验 MoonBit 如何处理输入并通过 A2UI 更新界面。Native 版本可在本机运行。";
  const guide = document.createElement("a");
  guide.href = "https://github.com/Delthin/moon-a2ui/blob/main/README.zh-CN.md";
  guide.textContent = "查看源码与本机运行说明";
  intro.append(" ", guide);
}
if (localHost && new URLSearchParams(location.search).get("backend") === "native") backend.value = "native";
let busy = false;
let exchanges = [];

function showError(error) {
  status.classList.add("error");
  status.textContent = error?.error?.message ?? error?.message ?? String(error);
}

function checkPacket(packet) {
  if (packet.error) throw new Error(packet.error);
  if (!Array.isArray(packet.messages) || !packet.state) throw new Error("执行端返回了无效消息");
  // Validate the renderer trust boundary before Zod can traverse any collections.
  const stack = [{ value: packet.messages, depth: 0 }];
  let nodes = 0;
  while (stack.length) {
    const { value, depth } = stack.pop();
    if (++nodes > 4096 || depth > 50) throw new Error("消息超过示例的安全资源预算");
    if (value && typeof value === "object") {
      if (Array.isArray(value) && value.length > 100) throw new Error("消息集合过大");
      for (const item of Object.values(value)) stack.push({ value: item, depth: depth + 1 });
    }
  }
  return packet;
}

async function exchange(input) {
  const start = performance.now();
  let text;
  let httpError;
  if (backend.value === "native") {
    const response = await fetch("/api/native", {
      method: "POST", headers: { "Content-Type": "application/json" },
      body: JSON.stringify(input),
    });
    if (!response.ok) {
      httpError = response.status === 502
        ? "Native 服务尚未就绪，请启动本机 4180 服务后重新选择场景。"
        : `Native 请求失败：HTTP ${response.status}`;
      if (!response.headers.get("content-type")?.includes("application/json")) throw new Error(httpError);
    }
    text = await response.text();
  } else {
    if (!jsRequest) jsRequest = (await import("../../_build/js/release/build/examples/browser/browser.js")).request;
    text = jsRequest(JSON.stringify(input));
  }
  if (text.length > 262144) throw new Error("响应文本超过 262,144 个 UTF-16 单元");
  const decoded = JSON.parse(text);
  if (httpError) throw new Error(typeof decoded.error === "string" ? decoded.error : httpError);
  const packet = checkPacket(decoded);
  timing.textContent = `最近交互 ${(performance.now() - start).toFixed(1)} ms`;
  exchanges.push({ backend: backend.value, input, messages: packet.messages });
  trace.textContent = JSON.stringify({ exchanges, state: packet.state }, null, 2);
  const item = document.createElement("li");
  item.textContent = `${input.operation === "open" ? "打开" : "提交"} ${names[scenario]} · ${packet.messages.length} 条协议消息`;
  history.prepend(item);
  while (history.children.length > 6) history.lastElementChild.remove();
  return packet;
}

function setBusy(value) {
  busy = value;
  backend.disabled = value;
  for (const tab of tabs) tab.disabled = value;
  view.inert = value;
  view.setAttribute("aria-busy", String(value));
}

async function openScenario(next) {
  if (busy) return;
  scenario = next;
  setBusy(true);
  view.surface = undefined;
  processor?.dispose();
  exchanges = [];
  history.replaceChildren();
  for (const tab of tabs) tab.setAttribute("aria-selected", String(tab.dataset.scenario === next));
  status.classList.remove("error");
  status.textContent = "正在打开场景…";
  runtimeLabel.textContent = backend.value === "native" ? "Native · 本机编译程序处理" : "JavaScript · 当前浏览器内处理";
  processor = new MessageProcessor([basicCatalog], undefined, {
    version: "v1.0", unifiedOutbound: true,
    outboundListener: async (message) => {
      if (!("action" in message)) { showError(new Error(JSON.stringify(message))); return; }
      if (busy) return;
      setBusy(true);
      try {
        const packet = await exchange({ operation: "action", action: message });
        processor.processMessages(packet.messages);
        status.classList.remove("error");
        status.textContent = "操作已处理，原界面已更新。";
      } catch (error) { showError(error); } finally { setBusy(false); }
    },
    errorHandler: showError,
  });
  processor.onSurfaceCreated((surface) => { view.surface = surface; });
  try {
    const packet = await exchange({ operation: "open", scenario: next });
    processor.processMessages(packet.messages);
    status.textContent = "场景已就绪。";
  } catch (error) { showError(error); } finally { setBusy(false); }
}

backend.addEventListener("change", () => openScenario(scenario));
for (const tab of tabs) tab.addEventListener("click", () => openScenario(tab.dataset.scenario));
await openScenario("form");
