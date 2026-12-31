# HTTP workflows · HTTP 工作流

A workflow can show a short explanation in the result panel and insert a different field into your document. The offline sample lets you check both fields without an AI provider, API key or permission to read other apps. Live workflows use their own URL and headers. Running one on text in another app requires Accessibility.

工作流可以在浮窗里显示摘要，写回另一段正文。用本地示例就能检查这两个字段，无需 AI 供应商、密钥或系统授权。实际请求会使用工作流自己的 URL 和请求头。处理其他应用里的选区时需要辅助功能权限。

**[Action palette](ACTIONS.md)** — Open **Actions → New Action → HTTP workflow** to map a sample response. Click a saved workflow to edit its headers and test it. You can also use the built-in offline example below.

**[动作面板](ACTIONS.md)**　打开**动作库 → 新建动作 → HTTP 工作流**，即可使用样例响应选择字段。点已保存的工作流编辑请求头和测试请求。也可以按下方步骤使用内置的离线示例。

## Try it offline · 先在本机试用

1. Open **Actions**. If you have no saved workflows, **Try a workflow offline** runs a local preview automatically. Change the sample response or a field, then click **Offline preview** again. Only **Use template** creates a workflow. It saves the template and field paths with an empty URL. The test input and response stay out of settings.
2. If you already have workflows, choose **Actions → New Action → Blank Workflow → Test workflow** and keep **Offline preview** selected. Leave the URL empty. Enter `The design review is on Friday.` in **Test input** and choose **Insert sample response**. Select `summary`, `text` and `error` for the three fields. Click **Offline preview**. Field choices in a saved workflow update its configuration.
3. Check the rendered request, display value and write-back value. Clear the sample response to preview just the request body. The screenshots show **Test workflow** on a saved workflow. Only saved workflows offer **Live request**.

1. 打开**动作库**。还没有保存过工作流时，**试用离线示例**会自动运行一次本地预览。修改示例响应或字段后，点**本地预览**重试。点**从模板创建**才会把示例存为工作流，只保存模板和字段路径，地址留空，不保存测试文本或响应。
2. 已有工作流时，点**动作库 → 新建动作 → 空白工作流 → 测试工作流**，保持选中**本地预览**，地址留空。在**测试文本**中输入「本周五进行设计评审。」，点**填入示例响应**。依次选择 `summary`、`text` 和 `error`，再点**本地预览**。已保存的工作流会记住你选的字段路径。
3. 核对渲染后的请求体、显示字段和写回字段。清空示例响应即可只检查请求体。下图展示已保存工作流的**测试工作流**页。保存工作流后才会出现**实际请求**选项。

<p align="center">
  <img src="images/mapping.png" width="620" alt="Offline preview maps summary to Design review and text to Friday at 3 pm. No request was sent.">
</p>

<details>
<summary>简体中文界面</summary>
<img src="images/zh/mapping.png" width="620" alt="本地映射通过，显示设计评审，写回周五下午三点">
</details>

The example uses this JSON body template. Since v1.9.0, a new blank workflow uses `text` with `selection.rawText`. The v1.8.0 default was `selection.processed.text`. Saved templates keep their current variables. **Insert a variable** replaces a selection, swaps the placeholder containing the caret, or inserts at the caret. In the original starter template, inserting at the very start replaces its example variable. In JSON mode the renderer adds the quotes and escaping.

```text
{"note":{{selection.rawText}}}
```

```json
{"summary":"Design review","text":"Friday at 3 pm","error":null}
```

| Mapping · 映射 | Path | Result |
| --- | --- | --- |
| Display · 显示 | `summary` | The result panel shows “Design review”. |
| Write-back · 写回 | `text` | Replace or append uses “Friday at 3 pm”. |
| Error · 错误 | `error` | A missing or null value allows the other fields to be checked. |

示例请求体使用 `note` 和 `selection.rawText`，从 v1.9.0 起，新建的默认模板使用 `text` 和 `selection.rawText`。v1.8.0 的默认值为 `selection.processed.text`。已有模板保留原有变量。**一键插入变量**可以替换选区或光标所在的变量，也可以在光标处插入。在默认模板最开头操作会替换示例变量。JSON 模式会自动处理引号与转义。

## Map a nested response · 嵌套字段

```json
{
  "rows": [
    {"title":"Draft ready","text":"Please review the draft."}
  ],
  "error": null
}
```

Try `rows[0].title` for display, `rows[0].text` for write-back and `error` for the error path. Arrays start at zero. An empty display path shows the whole JSON. An empty write-back path uses the displayed result. Change `error` to `"blocked"` and the check should fail.

Field suggestions are optional and local. They examine JSON samples up to 256 KiB, showing up to 48 paths, 12 levels and the first three elements of each array. Keys with literal dots, brackets, control characters or surrounding spaces cannot be offered reliably. You can enter supported paths directly in **Configuration → Response mapping**, including array positions outside the suggestion set.

试用 `rows[0].title` 和 `rows[0].text`，数组下标从零开始。显示字段留空会显示全部 JSON，写回字段留空则沿用显示结果。将 `error` 改成 `"blocked"` 可验证错误拦截。字段建议在本地分析最多 256 KiB 的样例，最多展示 48 条路径、12 层、每个数组的前三项。包含点号、方括号、控制字符或首尾空格的键不提供建议。可在**基础配置 → 响应映射**里手动填写支持的其他路径。

The app looks up the exact key first. The menu omits keys with conflicting Unicode spellings such as `é` and `e\u0301` in the same object. You can type an exact path. Older spellings match when only one canonically equivalent key exists. Avoid a leading `U+FEFF` in a key. The system JSON decoder can remove it before lookup.

字段按实际拼写优先匹配。同一对象含有 `é` 和 `e\u0301` 这类规范等价的键时，建议菜单会略过这两个键，可手动输入精确路径。旧拼写只有一个规范等价的候选键时仍可匹配。键名开头的 `U+FEFF` 可能被系统 JSON 解码器移除。

Invalid paths, missing required fields, empty output, HTTP failure and nonempty mapped errors other than `false` or `0` prevent write-back. An optional error field may be absent. Empty or whitespace-only display and write-back values are rejected. Check the field content itself before applying.

必填路径无效、字段缺失、输出为空或仅含空白、HTTP 请求失败都会阻止写回。错误字段可以缺省，有非空内容且值不是 `false` 或 `0` 时会阻止写回。

## Check what will be inserted · 核对实际写回内容

When a completed workflow returns two different values in the floating panel, switch between **Display** and **Write-back**. **Copy** follows the visible tab. **Replace** and **Append** use the write-back value on both tabs. In this example, they insert `Friday at 3 pm`.

<p align="center">
  <img src="images/workflow-display.png" width="48%" alt="Display shows the summary Design review. Edits use Write-back.">
  <img src="images/workflow-write.png" width="48%" alt="Write-back shows Friday at 3 pm. Replace or Append uses this field.">
</p>

工作流完成后，如果两个值不同，浮窗会提供**展示内容**和**写回内容**。**复制**取当前可见字段，**回填替换**和**增添**始终使用写回值，本例中是“周五下午三点”。

<details>
<summary>简体中文界面</summary>
<img src="images/zh/workflow-display.png" width="48%" alt="展示内容为设计评审，替换与增添使用写回内容">
<img src="images/zh/workflow-write.png" width="48%" alt="写回内容为周五下午三点">
</details>

With the panel focused, hold **⌘** to see the current shortcuts. By default, **⇧⌘C** copies the visible field, **⌥⌘↩** replaces the selection and **⇧⌘↩** appends the write-back text.

浮窗聚焦后，按住 **⌘** 可查看当前快捷键。默认情况下，**⇧⌘C** 复制可见字段，**⌥⌘↩** 用写回内容替换选区，**⇧⌘↩** 把写回内容增添到原文后。

Choose the floating panel as the completion action to review before writing. Automatic replace and append can update the editor before you see a result. If you see **Last edit unconfirmed**, check the editor before trying again. Switching fields only changes the preview and what you copy.

需要先核对再写回时，请将完成动作设为浮窗显示。自动替换和自动增添可能在你看到结果之前就更新编辑器。看到**上次写回未确认**时，请先在原应用中核对再重试。切换字段只会改变预览和复制的内容。

## Live requests · 实际请求

- Enter an endpoint you control in **Configuration**. A URL like `https://example.invalid/review` is a placeholder. Use HTTPS with certificate verification enabled. Save the full value of each custom header, including any prefix, through the Keychain control.
- **Test workflow → Live request** shows the method and destination. Only the send button issues a request. It can incur charges or modify data. DELETE asks for confirmation. Cancelling cannot undo an action the server already received.
- **Reuse response offline** copies a successful response into the sample editor when it can be decoded, even if the mapping failed. JSON strings retain their quotes and escapes so you can try different paths without another request. Failed HTTP response bodies stay hidden.
- Test input stands in for the selection and full text. The example source app is fictional. During a menu or shortcut action the selection and application are real. Review the [privacy guide](../PRIVACY.md) before using full-text placeholders.

在**基础配置**中填写自己控制的 HTTPS 地址，按需在钥匙串中保存完整请求头值。**测试工作流 → 实际请求**会显示方法和目标，按发送按钮才会请求。可能计费或修改数据，DELETE 会再次确认。取消不能撤回服务器已收到的操作。HTTP 成功但字段映射失败时，点**用此响应离线调试**，修改字段后可以反复本地试验。测试使用虚构应用身份，选区和全文均由测试文本代替。菜单和快捷键调用会读取真实选区。

## Template variables · 模板变量

| Expression | Meaning |
| --- | --- |
| `{{selection.rawText}}` | Original selection · 原始选区 |
| `{{selection.processed.text}}` | Prepared text, including possible identifier splitting · 预处理后的文本 |
| `{{selection.processed.detectedLanguage}}` | Language estimate · 语言识别 |
| `{{selection.processed.segments}}` | Prepared segments · 分段 |
| `{{selection.rawJSON.title}}` | A field from selected JSON · 选区 JSON 字段 |
| `{{application.displayName}}` and `{{application.bundleIdentifier}}` | Source app · 来源应用 |
| `{{workflow.name}}` and `{{workflow.url}}` | Workflow metadata · 工作流信息 |
| `{{selection.fullText}}` and `{{selection.fullJSON.title}}` | Entire focused field or a value from it · 会尝试读取整个输入框 |

GET requires an empty request body. JSON mode expects an object or array and serializes it again. Use raw text if the exact spelling of numbers or whitespace matters. In form mode, `q={{selection.rawText}}` applies form escaping to the substituted value.

GET 需清空请求体。JSON 请求体必须是对象或数组，会重新序列化。如需保留原始数字和空白写法，请使用纯文本模式。表单模式会自动对 `q={{selection.rawText}}` 中的变量值编码。

## HTML and text · HTML 和文本

For `<div id="answer"><b class="value">示例 42</b></div>`, all three selectors below return `示例 42`.

| Mode | Expression |
| --- | --- |
| Regular expression · 正则 | `<b [^>]*>(.*?)</b>` |
| CSS subset · CSS 子集 | `div#answer > b.value` |
| XPath | `//div/b/text()` |

Regex takes the first capture group when present. CSS supports common tags, IDs, classes, simple attributes and descendant or child relations. Multiple XPath nodes are joined with line breaks. Full-text mode uses the entire response. Prefer UTF-8 for JSON. Plain text must be valid UTF-8. The response body and offline sample each have an 8 MiB limit.

CSS and XPath see the document after Foundation parses and repairs its HTML. Some containers such as `section` or `article` may disappear. Prefer a specific class or ID such as `.error` on a retained node. Try samples with and without the error. An optional selector that matches nothing cannot stop a write-back.

正则有捕获组时取第一组。CSS 支持常用标签、ID、类、简单属性、后代和子元素。XPath 多个命中项用换行连接。全文模式保留整个响应。JSON 建议使用 UTF-8，纯文本必须是有效的 UTF-8。响应正文与离线样例分别限制为 8 MiB。

CSS 和 XPath 读取的是 Foundation 解析并整理后的 HTML。部分 `section` 或 `article` 容器可能被移除。建议优先使用保留节点上的类或 ID，例如 `.error`，分别用含错误和不含错误的样例验证。可选的错误选择器未命中时不会阻止写回。

[Offline tests](../Tests/OneclickAITests/WorkflowTestModelTests.swift) · [Field suggestions](../Tests/OneclickAITests/WorkflowSampleFieldsTests.swift) · [Local HTTP integration](../Scripts/check_loopback.py)
