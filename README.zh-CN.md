# Moon A2UI

用同一份 MoonBit 代码构建交互界面、处理用户操作，并编译到 Native 或 JavaScript。Moon A2UI 实现 A2UI 1.0 的消息、状态、目录校验与表达式运行时；界面可以交给官方渲染器，模型供应商和网络传输由应用选择。

[在线体验](https://delthin.github.io/moon-a2ui/) · [Mooncakes API](https://mooncakes.io/docs/Delthin/moon_a2ui@0.1.0) · [English](README.md)

## 安装到 MoonBit 项目

使用 MoonBit `0.1.20261117` / moonc `v0.10.21+06da1ed44`，在应用目录执行：

```sh
moon add Delthin/moon_a2ui@0.1.0
```

在应用的 `moon.pkg` 中导入根包：

```moonbit
import { "Delthin/moon_a2ui" @a2ui }
```

通过 `Component::new` 和 `Message::create_surface` 构建界面，将 `message.to_json().stringify()` 发送给渲染器。收到用户动作后，用 `Action::parse` 读取上下文，校验业务输入，再返回状态更新。[英文首页的完整示例](README.md#create-and-update-an-interface)展示了文本绑定和数据更新。

## 亲自完成三个场景

[在线演示](https://delthin.github.io/moon-a2ui/)直接在浏览器运行，提供以下操作：

- 信息填写：输入项目名称并确认，原界面显示对应结果。适合信息采集、工单创建和引导式配置。
- 方案选择：选择部署方案和实例数量，计算月预算。适合配置器、报价选择和资源申请。
- 任务跟踪：逐次执行三项协议检查，显示每项结果及完成进度。适合诊断助手、操作向导和长任务反馈。

![Native 模式计算部署预算](docs/images/native-plans.png)

[场景操作指南](docs/scenarios.md)列出输入、操作与预期结果。在线版执行 JavaScript；本机版还可以切换到 Native，让同一份业务逻辑由原生程序处理。两种模式都使用官方 Lit renderer 显示界面。

## 在本机运行 Native 与 JavaScript

```sh
git clone https://github.com/Delthin/moon-a2ui.git
cd moon-a2ui
moon update
moon build examples/browser --target js --release
moon build examples/native --target native --release
```

在一个终端启动 Native 服务：

```sh
./_build/native/release/build/examples/native/native.exe
```

在另一个终端进入 `examples/browser`，安装并启动界面：

```sh
npm ci
npm run build
npm run preview
```

打开 `http://127.0.0.1:4178`，通过运行端下拉框切换。访问 `http://127.0.0.1:4178/?backend=native` 可直接使用 Native，此时浏览器只加载渲染器，切换到 JavaScript 后才下载 MoonBit JS 引擎。Native 服务监听本机 4180 端口，业务处理不依赖 Node.js；Node.js 用于构建和提供浏览器页面。

## 接入自己的应用

`AgentMessage` 与 `RendererMessage` 处理双方的完整消息类型。`SurfaceStore` 按界面维护状态并校验更新，`Runtime` 负责绑定求值、属性观察、函数调用和动作恢复。目录可定义组件属性及函数参数，宿主回调负责打开 URL 等平台操作，并受调用方和用户激活条件约束。详细流程见[运行时指南](docs/runtime.md)。

数据更新采用替换语义，失败更新保留原状态。空值会删除对象字段、将数组位置置空，或把根数据重置为空对象。JSON Pointer 支持 `~0`、`~1`；数组扩展限制为索引 10,000。字符串解析拒绝重复键，限制 64 层嵌套，并保留数字字面量。Basic 格式化使用 `en-US`，正则采用 A2UI 安全子集。

## 安全与许可

官方渲染器依赖的 Zod 3 受 [GHSA-mrhx-c7xc-m3w5](https://github.com/advisories/GHSA-mrhx-c7xc-m3w5)影响。示例只运行固定场景，并限制请求、响应和消息树大小。Native 服务应保持仅监听本机；接入任意远端消息或目录前，应先处理该上游依赖问题。MoonBit 核心没有 npm 依赖。

项目采用 [Apache-2.0](LICENSE)。协议和部分算法参考 A2UI，JSON Schema 校验复用 colmugx/json-schema，货币符号来自 Unicode CLDR。来源和许可见 [NOTICE](NOTICE)。
