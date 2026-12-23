<p align="center">
  <img src="docs/images/app-icon.png" width="100" alt="OneclickAI icon">
</p>
<h1 align="center">OneclickAI</h1>
<p align="center"><strong>Clean up a PDF paste, compare two translations, or run an HTTP workflow on selected text.</strong></p>
<p align="center">Native macOS menu bar app · SwiftUI + AppKit · MIT</p>
<p align="center">
  <strong>English</strong> · <a href="README_ZH.md">简体中文</a> ·
  <a href="docs/WORKFLOWS.md">Workflow examples</a> ·
  <a href="docs/PERFORMANCE.md">Benchmarks</a> ·
  <a href="PRIVACY.md">Privacy</a>
</p>

<picture>
  <source media="(prefers-color-scheme: dark)" srcset="docs/images/workbench-dark.png">
  <img src="docs/images/workbench.png" alt="The local workbench joins six broken lines into three while preserving the paragraph break." width="100%">
</picture>

**Try it offline.** The first launch opens a two-pane workbench with editable examples. No account, API key, Accessibility access or running model is needed for the four local tools. The interface is primarily Simplified Chinese. Key labels are translated below.

## Start here

**[v1.1.0 is a source preview](https://github.com/linw-dev/OneclickAI/releases/tag/v1.1.0).** Build it on a Mac with Swift 6 and `make` using recent Apple Command Line Tools or Xcode. The app targets macOS 13 or later. [KeyboardShortcuts](Vendor/KeyboardShortcuts/README.md) is bundled, so the build needs no dependency downloads.

```sh
git clone --depth 1 --branch v1.1.0 https://github.com/linw-dev/OneclickAI.git
cd OneclickAI
make run
```

If you downloaded `OneclickAI-1.1.0-source.zip`, unzip it and run `make run` in the folder containing `Package.swift`. The command builds and opens `Build/OneclickAI.app` with a local ad-hoc signature. This preview does not include a notarized installer.

Upgrading from an earlier build? [Review the Keychain migration notes](PRIVACY.md) before launching. To try the app with separate preferences, use `./script/build_and_run.sh --preview` instead of `make run`.

### Try the workbench

1. **工作台 · Workbench** opens on **修复断行 · Join lines**. Compare the original and the live result. Try **逐行去重 · Deduplicate lines**, **整理空格 · Normalize spacing** or **格式化 JSON · Format JSON**. The formatter retains key order, duplicate keys and the original number literals.
2. **粘贴 · Paste** replaces the input. Use **用作原文 · Use as input** to chain a second tool. **撤销 · Undo** restores the previous input after a replacement. **⇧⌘C** copies the result.
3. Close the window to discard the draft. Open it again from the menu bar's sparkle icon, or press **⌘1** when OneclickAI is active. **⌘,** opens settings.

Large results use a selectable native text view. Local tools keep the full text. Agent input is limited to 12,000 characters, including spaces and line breaks.

## Three ways to work

| Where | What to do | What leaves the Mac |
| --- | --- | --- |
| Local tools | Paste into the workbench or run a tool on a selection from the menu | Nothing from OneclickAI |
| AI Agent | Select one provider in the workbench and press **⌘↩**, or run an Agent from another app | Processed input, the Agent's instructions and model parameters go to the chosen service or services |
| HTTP workflow | Configure a URL, method, optional headers and template, then map the response | Configured headers and rendered request go to the workflow URL |

### Stay in the editor

Select text in a supported app, click the sparkle icon and choose an action. Grant **Accessibility** only for cross-app operations. Local tools always open a review panel. Agent and workflow results default to review on new installations. Replace, append or copy when ready. A changed target or selection can prevent write-back so you can copy the result yourself.

<p align="center">
  <img src="docs/images/comparison.png" width="570" alt="Two example translations in the floating result panel with controls to adopt another result, revise, copy, append or replace">
</p>

For Agent results, expand a provider group, adopt another response, change Agent or send a follow-up. Follow-ups include the original input, the current result and the new instruction. Closing the panel during generation cancels the request. Stopping via the panel's stop control keeps available partial text. Pin the window, change its maximum height and position, or move its action controls to the side. HTTP workflows show a single mapped result.

### Bring your own provider

In **供应商 · Providers**, check the Base URL and model ID. If the endpoint requires a key, enter it and click **保存到钥匙串 · Save to Keychain**. **测试连接 · Test connection** sends a single fixed `ping` request using saved credentials and may incur a charge. Turn on **启用此供应商 · Enable** to use the configuration. All 22 presets start disabled.

<details>
<summary>Provider settings, presets and routing</summary>

<img src="docs/images/provider.png" alt="Provider settings with separate Keychain save and connection test actions" width="100%">

| Group | Editable starting points |
| --- | --- |
| Local servers and proxies | CLIProxyAPI, Ollama, vLLM |
| API services | OpenAI, Azure OpenAI, DeepSeek, Gemini Compatible, Claude Compatible, Grok Compatible |
| Routing and inference | Groq, OpenRouter, Together, Fireworks, Perplexity, Mistral |
| More providers | Moonshot, SiliconFlow, Zhipu, Volcengine, MiniMax, Baichuan, DashScope/Qwen |

The client speaks OpenAI-style Chat Completions. Presets are editable examples. Verify the URL, model, headers, streaming and structured-output support of your actual endpoint. Some providers need a compatible gateway or a custom workflow.

- **Workbench** runs one selected provider only. It does not add a history entry.
- **Cross-app sequential mode** tries included providers by priority until one succeeds. Transient errors can trigger retries. A 400 response can trigger another attempt without structured output or streaming. Multiple endpoints may receive the same input.
- **Parallel comparison** applies only to floating-window completion. All distinct configurations can receive the text, with 2–4 requests in flight. The first successful response is initially selected. Replace and append automations remain sequential.
- Identity checks use the endpoint, credential reference, header configuration and effective request body, including Agent-specific parameters. Separately saved credentials are treated as distinct.

</details>

### Personalize shortcuts and app rules

The four initial Agents translate to Simplified Chinese, polish text, summarize and explain code. Edit their prompts, text/emoji/PNG icons, provider exclusions and model overrides. Newly enabled providers participate by default unless excluded. In **应用 · Apps** set a preferred Agent, a shortcut, an optional line/paragraph selection rule or a completion action per app. Global shortcuts can be disabled selectively.

Menus work without shortcuts. Agent and workflow shortcuts share one global single-**Fn** slot and up to one per-app Fn rule. Disable the conflicting global rule in that app first. Fn handling can require Input Monitoring. Ordinary combinations use [KeyboardShortcuts](Vendor/KeyboardShortcuts/README.md).

### Connect an HTTP workflow

A workflow can use GET, POST, PUT, PATCH or DELETE with JSON, text or form encoding. GET needs an empty body. JSON paths such as `choices[0].message.content` can map display, write-back and error fields separately. Plain-text/HTML extraction supports full text, regex, a CSS subset and XPath. See [a complete request, sample response and mappings](docs/WORKFLOWS.md).

## Privacy and history

<img align="right" src="docs/images/menu.png" width="215" alt="Menu bar with example history enabled, local actions and seven-day chart">

- New installations start with history off. **历史记录 · History** can retain the last 100 successful cross-app Agent or workflow runs, including source and output. Search, delete or pause recording at any time. Pausing keeps existing records.
- Provider keys and workflow header values use the local macOS Keychain. URLs, prompts, templates, model parameters and enabled history remain in app preferences. Keep secrets out of these fields.
- A workflow using `selection.fullText` or `selection.fullJSON` may send the entire focused text or a field from it. The clipboard fallback can temporarily expose text to clipboard managers.
- Prefer HTTPS. Plain HTTP and the optional insecure TLS setting expose data to interception. Review [privacy and migration details](PRIVACY.md) and [security guidance](SECURITY.md).

## Performance you can reproduce

On one Apple Silicon Mac with 100 example records, **building fresh history chart data** was **189.7× faster for 7 days** and **160.3× faster for 30 days** across three runs. That saved about 1.02 ms and 2.62 ms per calculation. Preparing an 11,200-character Chinese input took 1.08 ms before and 0.042 ms with history off. These measurements exclude the network, model and UI rendering.

A separate synthetic burst test reduced 10,000 intermediate UI updates to 31 and verified the final text.

[Raw timing data, limitations and methodology](docs/PERFORMANCE.md) · [Tests](Tests/OneclickAITests)

<br clear="right">

## Build and contribute

| Command | Purpose |
| --- | --- |
| `make build` / `make run` | Package / open the locally signed app |
| `make universal` | Build and verify arm64 and x86_64 slices in `Build/Universal/OneclickAI.app` with a supported SDK |
| `make test` | Offline Swift Testing suite using mock HTTP responses and an in-memory credential store |
| `make verify` | Test, build and check bundle metadata, resources, licenses and signing |
| `make benchmark` | Compare history and selection processing in Release mode |
| `make screenshots` | Render real app views with sample data into `.build/screenshots` |
| `make source-archive` | Create a checked source ZIP and SHA-256 file in `Build` using Python 3 |
| `make install` | Copy to `/Applications` only if no existing app is present |

The app targets macOS 13+. For tests, use a recent Swift 6 toolchain with Swift Testing on macOS 14 or later. The Intel slice has been cross-compiled, with runtime checks still pending on Intel hardware. The documentation images use sample data and illustrative model outputs. No live provider is required to generate them.

[Contributing and project layout](CONTRIBUTING.md) · [Release checklist](docs/RELEASE_CHECKLIST.md) · [Changes](CHANGELOG.md) · [Acknowledgements](ACKNOWLEDGEMENTS.md) · [Third-party notices](Sources/OneclickAI/Resources/ThirdPartyNotices.txt) · [MIT license](LICENSE)
