# HTTP workflow example · HTTP 工作流示例

Use a workflow when the server accepts your own request schema. A workflow sends a real HTTP request to the URL you enter. **Use a test endpoint you control.** The example URL below uses the reserved `.invalid` suffix and cannot return a live result. To exercise the same mapping without a server, run `make test` and inspect [TransportTests.swift](../Tests/OneclickAITests/TransportTests.swift).

自定义工作流直接请求你填写的地址。测试按钮也会发送真实请求，可能修改服务器数据，请使用自己控制的测试服务。下方 `.invalid` 地址仅作占位。运行 `make test` 可用模拟响应离线验证同一种映射。

## A review label and a clean replacement · 显示说明与写回正文

Open **工作流 → 新增工作流**. Configure a POST request for `https://example.invalid/review`. Set both the request and response types to JSON. If authorization is needed, add the header name in the header editor and save its **entire value**, including any prefix, to Keychain.

在**工作流 → 新增工作流**里设置 POST，填写自己控制的目标地址，请求与响应均选择 JSON。需要鉴权时新增请求头，完整输入包含前缀的值并保存到钥匙串。

Use this body template. Placeholders in JSON mode produce JSON values, including their own quotes and escaping.

JSON 模式会处理变量的引号和转义，请勿在占位符外再包一层引号。

```text
{
  "value": {{selection.rawText}}
}
```

For input `Review draft`, the rendered request body is equivalent to the following JSON.

```json
{"value":"Review draft"}
```

Suppose your server returns this response.

```json
{
  "rows": [
    {
      "title": "The draft is ready for review.",
      "text": "Please review the draft."
    }
  ],
  "error": null
}
```

| Setting · 设置 | Path · 路径 | Effect · 效果 |
| --- | --- | --- |
| Display · 显示字段 | `rows[0].title` | The panel displays “The draft is ready for review.” |
| Apply · 写回字段 | `rows[0].text` | Replace or append uses “Please review the draft.” |
| Error · 错误字段 | `error` | A nonempty error other than `false` or `0` prevents applying the response. |

空显示路径会显示整包响应。空写回路径会沿用显示结果。找不到指定的显示或写回字段、写回内容为空、HTTP 失败，或已映射的错误字段含有效错误时，程序不会自动写回。请求测试页可查看渲染后的请求、原始响应及映射预览。

## Template variables · 模板变量

| Expression | Meaning |
| --- | --- |
| `{{selection.rawText}}` | Exact selection · 原始选区 |
| `{{selection.processed.text}}` | Processed input · 可能拆分单独出现的驼峰或下划线标识符 |
| `{{selection.processed.detectedLanguage}}` | Detected language · 识别语言 |
| `{{selection.rawJSON.title}}` | Field in a selected JSON value · 选区 JSON 字段 |
| `{{application.displayName}}` and `{{application.bundleIdentifier}}` | Source app · 来源应用信息 |
| `{{workflow.name}}` | Current workflow · 工作流名称 |
| `{{selection.fullText}}` and `{{selection.fullJSON.title}}` | Explicitly request the entire focused value or a field from it · 会尝试读取焦点输入框全文 |

Templates can expose more than the selection. Review the rendered body with synthetic input before using a real document. For GET, clear the request body. For form encoding, `q={{selection.rawText}}` sends the value with URL form escaping.

工作流可能发送选区以外的内容。先用虚构输入在受控服务验证请求体。GET 需要清空模板，表单模式会对 `q={{selection.rawText}}` 中的变量做表单编码。

## HTML and text · HTML 和文本

Given `<div id="answer"><b class="value">示例 42</b></div>`, the following expressions all return `示例 42`.

| Mode | Expression |
| --- | --- |
| Regex · 正则表达式 | `<b [^>]*>(.*?)</b>` |
| CSS subset · CSS 子集 | `div#answer > b.value` |
| XPath | `//div/b/text()` |

Regex uses the first capture group if present. CSS supports common tags, IDs, classes, simple attribute selectors and descendant/child relationships. XPath can select multiple nodes. Full-text mode keeps the entire response.

正则表达式有捕获组时取第一组。CSS 支持常用标签、ID、类、简单属性选择器、后代和子元素。XPath 可提取多个节点，全文模式保留完整响应。
