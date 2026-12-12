# Moon A2UI

[A2UI](https://github.com/a2ui-project/a2ui) 是一种面向智能体交互界面的 JSON 协议：Agent 输出声明式组件树与数据模型，客户端渲染器将其呈现为界面，用户的结构化操作再回传给应用并原地更新界面。

**Moon A2UI** 使用纯 MoonBit 实现 **A2UI 1.0** 协议核心与双向运行时。同一套代码可编译为 **Native** 与 **JavaScript**（`native` 与 `js` 目标），在不绑定特定 UI 框架、模型供应商或 npm 运行时的前提下，完成消息编解码、组件目录校验、界面状态管理、动态绑定求值与双向函数调用。

[English](README.md) · [在线体验](https://delthin.github.io/moon-a2ui/) · [Mooncakes API](https://mooncakes.io/docs/Delthin/moon_a2ui@0.2.0) · [运行时指南 (EN)](docs/runtime.md) · [场景指南 (EN)](docs/scenarios.md) · [开发维护 (EN)](docs/development.md)

## 工作方式与边界

```text
  应用 / Agent 逻辑（MoonBit Native 或 JS）
    │  构造 Message / 处理 Action
    ▼
  Moon A2UI 核心（消息 · 目录校验 · SurfaceStore · Runtime）
    │  A2UI 1.0 JSON 消息（"version": "1.0"）
    ▼
  应用传输层（HTTP · WebSocket · JS Bridge）
    ▼
  A2UI 1.0 渲染器（如 @a2ui/lit） ──► 回传 Action / RPC JSON 至 MoonBit
```

| 层级 | 职责划分 |
| --- | --- |
| **Moon A2UI** | 协议 Schema 与目录校验、原子化界面状态、JSON Pointer 更新、动态绑定、Basic 函数求值与双向 RPC 关联 |
| **宿主应用** | 传输协议、身份认证、业务授权校验、模型调用及平台副作用（如实现 `openUrl`） |
| **A2UI 渲染器** | 按 A2UI 1.0 目录渲染可视化组件，并将用户动作与渲染端函数响应发回应用 |

> **版本与目标说明：** 协议消息中的 `"version"` 固定为 `"1.0"`，与本仓库 SDK 版本 `0.2.0` 分开编号。已验证的编译目标为 `native` 与 `js`。

## 安装

请使用 `moonc` 1.0.0-rc1 或更高版本。运行 `moon version --all` 可以查看编译器版本。

在 MoonBit 应用目录运行以下命令，从 Mooncakes 安装 SDK：

```sh
moon add Delthin/moon_a2ui@0.2.0
```

在应用包的 `moon.pkg` 中导入根包：

```text
import { "Delthin/moon_a2ui" @a2ui }
```

安装后即可使用 `parse_wire_json` 和可恢复动作。如果还要修改 SDK 源码，可将本仓库放在应用目录旁，在两者共同父目录执行 `moon work init app moon-a2ui`。

## 快速上手

下载并解压 [0.2.0 源码包](https://github.com/Delthin/moon-a2ui/releases/tag/v0.2.0)，在模块根目录运行以下命令，即可在终端体验三个场景。Native 需要 C 工具链，JavaScript 需要 Node.js。

```sh
moon update
moon run examples/roundtrip --target native
moon run examples/roundtrip --target js
```

两个运行端都会确认项目名“智能客服助手”，算出托管部署 3 个实例的月预算 ¥597，并显示“检查完成 · 3 / 3”。[示例](examples/roundtrip/main.mbt)从组件读取输入绑定，触发按钮动作，再逐次核对应用与界面的状态。

要在自己的应用中试用 SDK，请把下面的测试保存为 `greeting_test.mbt`，放在上面导入 SDK 的 `moon.pkg` 旁，运行 `moon test --target native`。应用收到按钮动作后，会把按钮文字改为 `Hello, Ada`：

```moonbit
///|
test {
  let ui = @a2ui.Runtime::new()
  let create = @a2ui.Message::create_surface(
    "welcome",
    catalog_id=@a2ui.basic_catalog_id,
    components=[
      @a2ui.Component::new("root", "Button", properties={
        "child": "label",
        "action": {
          "event": {
            "name": "greet",
            "context": { "name": { "@path": "/name" } },
          },
        },
      }),
      @a2ui.Component::new("label", "Text", properties={
        "text": { "@path": "/label" },
      }),
    ],
    data_model={ "name": "Ada", "label": "Hello" },
  )
  ui.apply(@a2ui.Message::parse(create.to_json().stringify()))
  ui.validate_complete("welcome")
  guard ui.activate("welcome", "root", "2026-12-01T12:00:00Z")
    is Some(@a2ui.UserAction(event)) else {
    fail("expected button action")
  }
  let action = @a2ui.Action::parse(event.to_json().stringify())
  guard action.name == "greet" &&
    action.context() is { "name": String(name), .. } else {
    fail("unexpected action")
  }
  ui.apply(
    @a2ui.Message::update_data(
      action.surface_id,
      Json::string("Hello, " + name),
      path="/label",
    ),
  )
  assert_true(
    ui.component_properties("welcome", "label") is { "text": "Hello, Ada", .. },
  )
}
```

单条消息可直接交给 `Action::parse` 或 `RendererMessage::parse`。如果传输层在消息外包了一层 JSON，先用 `parse_wire_json` 解析整个请求，再取出消息交给相应的 `from_json` 校验。关于动态求值、属性观察、Basic 函数与双向 RPC，请参阅[运行时指南 (EN)](docs/runtime.md)。

## 核心能力与 API 速览

| 模块领域 | 核心类型与入口 | 负责内容 |
| --- | --- | --- |
| **协议消息** | `AgentMessage`、`RendererMessage`、`Message`、`Action`、`FunctionCall`、`FunctionResponse`、`RendererError` | 编解码并校验全部 6 种 Agent→Renderer 与 4 种 Renderer→Agent 的 A2UI 1.0 消息类型 |
| **界面状态** | `SurfaceStore` | 多 Surface 隔离、校验失败原子回滚、JSON Pointer 更新、渐进式组件引用与 `validate_complete`、元数据扩展及 `renderer_data_model` |
| **目录与能力协商** | `Catalog`、`CatalogRegistry`、`AgentCapabilities` | 内置 18 种 Basic 组件目录、已注册与经同意的内联目录、跨目录引用、Unicode UAX #31 标识符校验（绝不按 Catalog ID 发起网络拉取） |
| **运行时与双向 RPC** | `Runtime`、`EvaluationContext`、`Evaluation` | 绝对/相对 `@path` 绑定、模板 `@index`、Basic 函数、属性监听、双向 `callAgentFunction`/`callRendererFunction`、可恢复动作与调用方/用户激活边界 |

若应用只需构造协议消息、校验目录并维护界面状态快照，可直接使用 `Message` + `Action` + `SurfaceStore`；若需要求值动态绑定、执行组件校验、监听属性变化或驱动双向函数调用，请使用 `Runtime` + `AgentMessage` / `RendererMessage`。

关键协议语义与默认边界：
- JSON 解析拒绝重复键、限制最大嵌套深度为 64 层，并在往返编码中保留原始数字字面量（数值类 Basic 函数计算使用 `Double`）。
- 数据更新采用路径替换而非对象深合并；显式 `null` 会删除对象字段、保留数组 `null` 槽位或将根节点重置为 `{}`。JSON Pointer 支持 `~0` / `~1` 转义，数组扩展索引上限为 10,000。
- Basic 格式化规则采用 `en-US`，正则表达式采用有界的 A2UI 安全子集。

## 交互演示（Native 与 JavaScript）

打开[在线体验](https://delthin.github.io/moon-a2ui/)即可在浏览器中使用官方 `@a2ui/lit` 渲染器体验三个共享 MoonBit 场景（无需模型服务或 API Key）：

| 场景 | 页面标签 | 演示交互与能力 |
| --- | --- | --- |
| **信息填写** | `信息填写` | 表单输入双向绑定、空名称业务拦截校验与原地结果更新 |
| **方案选择** | `方案选择` | `ChoicePicker` 与 `Slider` 组合上下文，提交后计算示例月预算 |
| **任务跟踪** | `任务跟踪` | 列表模板与 `@checks` 约束，逐项执行消息往返、目录拦截与循环引用检查 |

![Native 模式计算部署预算](docs/images/native-plans.png)

### 在本机运行 Native 与 JavaScript

克隆仓库并在根目录编译两个运行端：

```sh
git clone --branch v0.2.0 https://github.com/Delthin/moon-a2ui.git
cd moon-a2ui
moon update
moon build examples/browser --target js --release
moon build examples/native --target native --release
```

在一个终端启动 Native HTTP 服务（监听 `127.0.0.1:4180`，运行时不依赖 Node.js）：

```sh
./_build/native/release/build/examples/native/native.exe
```

在另一个终端进入 `examples/browser` 构建并启动浏览器界面（需要 Node.js 和 npm）：

```sh
cd examples/browser
npm ci
npm run build
npm run preview
```

打开 `http://127.0.0.1:4178`，可在右上角切换 **JavaScript**（在浏览器内直接执行编译后的 MoonBit JS 模块）与 **Native**（将请求代理到本地 `127.0.0.1:4180` 服务）。访问 `http://127.0.0.1:4178/?backend=native` 可默认连接 Native，此时无需下载 MoonBit JS 引擎。完整输入与预期输出见[场景指南 (EN)](docs/scenarios.md)。

## 仓库目录结构

| 路径 | 用途 |
| --- | --- |
| `/` (`*.mbt`) | A2UI 1.0 协议编解码、目录校验、`SurfaceStore` 与 `Runtime` 核心库 |
| `examples/roundtrip` | 在终端用 Native 或 JavaScript 运行三个交互场景 |
| `examples/form` | 表单会话共享示例（被场景引擎直接复用） |
| `examples/scenarios` | 三个场景的共享 MoonBit 逻辑，同时编译为 Native 与 JS |
| `examples/native` | 独立 MoonBit Native HTTP 演示服务（`127.0.0.1:4180`） |
| `examples/browser` | Vite + `@a2ui/lit` 浏览器前端及 JS ESM 桥接包 |
| `bench` | MoonBit Native、MoonBit JS 与 `@a2ui/web_core` 的微基准测试 |
| `conformance` | 校验固定上游 A2UI 1.0 测试用例集的运行器 |
| `internal/*` | 随包携带的 `jsonschema`、安全正则 `safe_regex`、插值解析 `interpolation` 与格式化 `formatting` |
| `docs/` | [运行时指南 (EN)](docs/runtime.md)、[场景指南 (EN)](docs/scenarios.md) 与 [开发维护 (EN)](docs/development.md) |

## 安全说明

- 浏览器示例固定依赖 `@a2ui/lit 0.16.0` 与 `@a2ui/web_core 0.16.1`，其传递依赖 Zod 3 受 [GHSA-mrhx-c7xc-m3w5](https://github.com/advisories/GHSA-mrhx-c7xc-m3w5) 影响。
- 为控制风险，Native 示例仅绑定本机回环地址（`127.0.0.1:4180`）、校验请求 `Origin` 并将请求体限制在 64 KiB 以内；浏览器示例仅提供固定场景，并在交付渲染器前校验响应体积、嵌套深度、集合长度与节点数量。
- 在向不可信远端消息或动态目录开放浏览器渲染前，应先解决上述上游 Zod 3 依赖问题。MoonBit 核心库本身没有任何 npm 依赖。

## 来源与许可证

- 协议格式与 Basic 目录遵循 [A2UI 1.0](https://github.com/a2ui-project/a2ui/tree/780bb6f0803d90a237d47e9bf733d3389680968f/specification/v1_0)（`Apache-2.0`）。
- JSON Schema 校验复用并适配 `colmugx/json-schema 0.2.0`（`Apache-2.0`，详见 [internal/jsonschema/README.md](internal/jsonschema/README.md)）。
- 安全正则、表达式插值与 `en-US` 格式化对照固定上游实现；货币符号数据源自 Unicode CLDR 48.0（`Unicode-3.0`）。
- 完整归属声明见 [NOTICE](NOTICE)，本项目采用 [Apache-2.0](LICENSE) 许可证分发。
