# Interactive Scenarios Walkthrough

The [Live Demo](https://delthin.github.io/moon-a2ui/) executes the shared MoonBit scenarios in your browser via JavaScript. To compare **JavaScript** and **Native** side by side, follow the [local setup instructions](../README.md#interactive-demo) and switch runtimes from the header selector.

Both runtimes execute the same `examples/scenarios` and `examples/form` MoonBit code to construct A2UI 1.0 messages, validate incoming actions, and emit updates; `@a2ui/lit` handles browser rendering. The interactive UI uses Simplified Chinese labels (glossed below), and no LLM endpoint or API key is needed.

From the repository root, `moon run examples/roundtrip --target native` or `moon run examples/roundtrip --target js` plays the same three scenarios without a browser. Each button action returns to the application and the renderer applies the resulting messages before displaying the next result.

## Scenarios at a Glance

| Tab (English Gloss) | Surface ID | Key A2UI Features | Sample Input | Expected Result |
| --- | --- | --- | --- | --- |
| **信息填写** (Project Form) | `project-form` | `TextField` two-way `@path`, `Action` context, business validation error & recovery | `智能客服助手` | `已确认项目：智能客服助手` |
| **方案选择** (Deployment Budget) | `plan_selector` | `ChoicePicker` + `Slider` bindings, full data-model update | `托管部署 · ¥199 / 实例`, `3` instances | `托管部署 · 3 个实例，月预算 ¥597` |
| **任务跟踪** (Protocol Checks) | `validation_job` | Template `children` list, `@checks` button disabling, step-by-step updates | Click action button 3 times | `检查完成 · 3 / 3` |

## 1. Project Name Form (`信息填写`)

1. Open the **信息填写** tab.
2. Replace the project name (`项目名称`) with `智能客服助手` and click **确认项目**.
3. The same surface updates `/result` in place to display `已确认项目：智能客服助手`.
4. Submit an empty or whitespace-only string to observe business-error handling: MoonBit rejects the empty input (`请输入项目名称`) while keeping the surface intact, and recovers cleanly once a valid name is submitted.

This pattern fits structured intake flows (support tickets, workspace onboarding, guided setup) where structured action context replaces ad-hoc text extraction.

## 2. Deployment Budget (`方案选择`)

1. Open the **方案选择** tab.
2. Select **托管部署 · ¥199 / 实例** (`managed`), move **实例数量** to `3`, and click **计算预算**.
3. Both Native and JavaScript return `托管部署 · 3 个实例，月预算 ¥597` (`total: 597`).

![Native deployment calculation](images/native-plans.png)

Displayed unit prices (`¥0` / `¥89` / `¥199`) are example estimates illustrating structured configuration and quotation assistants.

## 3. Protocol Checks (`任务跟踪`)

1. Open the **任务跟踪** tab and click **开始检查** / **检查下一项** three times.
2. Each click executes a real Moon A2UI core check and appends the outcome to the template list:
   - Step 1: Message serialization and parsing round-trip (`消息往返：通过，字段和值保持一致。`).
   - Step 2: Basic catalog validation rejecting an invalid `Text` variant (`目录约束：通过，无效组件属性已拦截。`).
   - Step 3: `SurfaceStore` graph validation rejecting a cyclic `Column` parent/child reference (`引用完整性：通过，循环引用已拦截。`).
3. After the third check, progress reaches `检查完成 · 3 / 3` and `/canRun` flips to `false`.

![JavaScript task results](images/js-tasks.png)

## Inspecting Wire Messages & Local Endpoints

- Expand **查看 A2UI 消息与状态** at the bottom of the page to inspect every request, returned A2UI 1.0 message array, and final surface snapshot. The sidebar shows the active runtime and recent round-trip latency (which includes browser or HTTP overhead; use the [benchmark command](development.md#reproduce-the-performance-comparison) for isolated core timing).
- In local preview (`http://127.0.0.1:4178`), appending `?backend=native` starts on the Native backend immediately, avoiding downloading the compiled MoonBit JS module until you switch to JavaScript.
- The Native service (`examples/native`) listens on `127.0.0.1:4180` (`GET /health`, `POST /api`), allows only `127.0.0.1:4178` / `localhost:4178` origins, and bounds request bodies at 64 KiB and headers at 16 KiB.
- Switching tabs resets the active scenario; inputs are ephemeral demonstration state and are not persisted.
