<p align="center"><img src="docs/images/app-icon.png" width="92" alt="OneclickAI icon"></p>
<h1 align="center">OneclickAI</h1>
<p align="center"><strong>Clean up pasted text, compare AI rewrites and keep only the edits you want.</strong></p>
<p align="center">Native macOS menu bar app · Offline CLI and Swift library for macOS and Linux</p>
<p align="center">
  <a href="https://github.com/linw-dev/OneclickAI/actions/workflows/verify.yml"><img src="https://github.com/linw-dev/OneclickAI/actions/workflows/verify.yml/badge.svg?branch=main" alt="macOS and Linux verification"></a>
</p>
<p align="center">
  <strong>English</strong> · <a href="README_ZH.md">简体中文</a> ·
  <a href="https://github.com/linw-dev/OneclickAI/releases/tag/v1.2.0">v1.2.0 source preview</a> ·
  <a href="docs/CLI.md">CLI &amp; Swift</a> · <a href="docs/WORKFLOWS.md">Workflows</a> ·
  <a href="docs/PERFORMANCE.md">Benchmarks</a> · <a href="PRIVACY.md">Privacy</a>
</p>

<picture>
  <source media="(prefers-color-scheme: dark)" srcset="docs/images/workbench-dark.png">
  <img src="docs/images/workbench.png" width="100%" alt="Join lines repairs a PDF paste in English and Chinese. Six lines become three and the paragraph break stays intact.">
</picture>

Paste a paragraph from a PDF. OneclickAI repairs the wrapping as you type. Press **⇧⌘D** to keep a particular line break, or chain **Clean spaces → Deduplicate** to turn messy notes into a list. The workbench starts offline with an editable example. **No account, key, model or Accessibility permission is needed.**

## Start here

### Mac app

Use Swift 6 and Make from recent Apple Command Line Tools or Xcode. The app targets macOS 13+. [KeyboardShortcuts](Vendor/KeyboardShortcuts/README.md) is bundled, so building from the source tree needs no dependency downloads.

```sh
git clone --depth 1 --branch v1.2.0 https://github.com/linw-dev/OneclickAI.git
cd OneclickAI
make run
```

Alternatively, unpack [the source ZIP](https://github.com/linw-dev/OneclickAI/releases/tag/v1.2.0) and run `make run` beside `Package.swift`. This builds and opens `Build/OneclickAI.app` with a local ad-hoc signature. This preview ships source only. A notarized installer is not included.

Upgrading? Read the [Keychain migration notes](PRIVACY.md). To try separate preferences, run `./script/build_and_run.sh --preview`. Choose English or Simplified Chinese in **General → Interface language**, then relaunch.

### Terminal or Swift

Use the same offline tools on macOS and Linux. From the source directory, run the following to get two lines, `green tea` and `茶`.

```sh
make cli
printf ' green   tea\ngreen tea\n茶\n' | Build/bin/oneclick clean-spacing unique-lines
```

`oneclick --check` reports whether a change is needed without writing output. In Swift, import `OneclickCore` and call `try TextPipeline([.cleanSpacing, .uniqueLines]).apply(to: text)`. [Installation, exit codes and SwiftPM setup](docs/CLI.md) · [Runnable Swift example](Examples/OfflineDemo.swift)

## Review the edits

A rewrite can improve the wording and change a fact. In the example below, **uncheck the last edit** to keep the meeting at 3 pm. The right pane shows exactly what **Copy result** will put on the clipboard. **Use as input** brings the reviewed text back to the workbench. **Undo** restores the previous input.

<picture>
  <source media="(prefers-color-scheme: dark)" srcset="docs/images/review-dark.png">
  <img src="docs/images/review.png" width="100%" alt="Review offers three edits. Keep the two wording changes and uncheck the time change to preserve 3 pm.">
</picture>

Review runs locally on completed drafts up to 128 KiB per side. Large changes may be grouped. You can still work with longer local documents outside Review. Workbench drafts stay in memory until you close the window.

<details>
<summary><strong>Build a reusable cleanup or jump straight to a JSON error</strong></summary>

**Combine** starts a sequence. Change the order from each step's menu, save a favorite or copy the equivalent shell command. Every preview starts from the original input.

<img src="docs/images/pipeline.png" width="100%" alt="Cleaning spaces before deduplication turns five lines into three">

**Format JSON** runs separately. It preserves key order, duplicate keys, escape spelling and numbers such as `1e9000`. **Go to error** selects the offending text. Remove the comma from `{"items":[1,2,]}` to see a valid preview.

<img src="docs/images/json-error.png" width="100%" alt="JSON syntax feedback offers to select a trailing comma at line 2, column 17">
</details>

## Choose where text goes

| Mode | How to use it | Destination |
| --- | --- | --- |
| Tools | Type, paste or use **Services → Open in OneclickAI** in a participating Mac app | On this Mac. The Service imports a copy without submitting or replacing it. |
| On-device AI | Choose an Agent and press **⌘↩** | Apple's on-device Foundation Models session. If unavailable, generation stays disabled. No provider fallback. |
| Provider AI | Choose a provider in the workbench and press **⌘↩** | Only that configuration receives the prepared input, prompt and parameters. |
| HTTP workflow | Try the [offline example](docs/WORKFLOWS.md), then configure your own request and response fields | Preview stays local. A live action sends the configured headers and rendered body to the specified URL. |

On-device AI needs an eligible Apple Silicon Mac, macOS 26+, a build with the Foundation Models SDK and an available Apple Intelligence model. Both AI modes have a 12,000-character input limit. A model may have a smaller context. The workbench never adds history.

### Stay in your editor

Select text in another app and choose a menu bar action. Cross-app reading and write-back use Accessibility. Local tools show a preview. New installations default to review for Agents and workflows too. Copy, append or replace after checking the result. If your target or selection changes, write-back may be blocked.

<p align="center"><img src="docs/images/comparison.png" width="566" alt="Two sample translations in a floating panel, with controls to switch the chosen result, revise, copy, append or replace"></p>

**Sequential mode** tries eligible providers by priority. **Parallel comparison** queues distinct eligible configurations with 2–4 requests in flight and shows the first success initially. It applies only to floating review. Multiple providers can receive the same input. A follow-up includes the original input, current result and new instruction.

<details>
<summary><strong>Configure a provider, restrict an Agent or set up shortcuts</strong></summary>

<img src="docs/images/provider.png" width="100%" alt="Provider settings show the URL, model search, Keychain control, connection test and HTTP warning">

1. In **Providers**, check the Base URL and model ID. For authenticated services use **Save to Keychain**. All 22 editable presets start disabled.
2. **Find models** sends one GET to the same origin using any saved credentials, without your draft. You can enter an ID manually. **Test connection** sends a fixed `ping` once and may be billable.
3. Turn on **Enable this provider**. Agents include all enabled providers by default. **Only this provider** keeps newly enabled providers out until you add them. Check the routing before using a shortcut.

The client speaks OpenAI-compatible Chat Completions. Presets include Ollama, vLLM, CLIProxyAPI, OpenAI, Azure OpenAI, DeepSeek, OpenRouter, Groq, Qwen and others. Check the actual URL, model, protocol and capabilities of your service. Some require a gateway. Transient errors can trigger up to two retries per provider. Compatibility attempts after HTTP 400 can send the input again.

Edit prompts, provider overrides, shortcuts and per-app completion actions. Single-Fn rules may require Input Monitoring. The menu works without any global shortcuts.
</details>

## Keyboard and privacy

<img align="right" src="docs/images/menu.png" width="196" alt="Menu bar actions with optional history enabled and sample activity">

| Shortcut while OneclickAI is active | Action |
| --- | --- |
| **⌘1** / **⌘,** | Workbench / Settings |
| **⇧⌘D** | Review a completed result |
| **⇧⌘C** | Copy the result or reviewed text |
| **⌘↩** | Run the chosen AI mode |
| **⌘F** | Search a supported settings list |

History is off on new installs. When enabled, it retains up to 100 successful cross-app Agent or workflow runs, including source and output. Search or reopen a result in the workbench. Pausing preserves earlier entries.

Saved provider keys and workflow header values use Keychain. URLs, prompts, templates and enabled history live in preferences. Keep secrets out of them. Full-text variables can send more than your selection. Clipboard managers may retain temporary copies. [Data flow and permissions](PRIVACY.md) · [Report a vulnerability privately](SECURITY.md)

<br clear="right">

## Measured on Apple Silicon

| Local operation | v1.1.0 | v1.2.0 | Speedup |
| --- | ---: | ---: | ---: |
| Decode a 50 KiB structured stream, 2,048 previews | 985.63 ms | 6.88 ms | **143.2×** |
| Same reply, plain text | 5.06 ms | 5.02 ms | 1.01× |
| Format 305,001 bytes of JSON | 5.99 ms | 0.86 ms | 6.95× |
| Clean spacing in 10,000 lines | 13.67 ms | 2.25 ms | 6.08× |

Three runs on one Mac. Every stream preview and each text fixture was checked for identical output. These numbers exclude model generation, network latency and rendering. [Raw data, limitations and reproduction commands](docs/PERFORMANCE.md)

## Build and contribute

```sh
make test check-cli check-package    # macOS and Linux
make verify integration              # macOS app and loopback HTTP
make universal                       # arm64 + x86_64 with a supported Mac SDK
```

Use macOS 14+ with Swift Testing for app tests. Images show real views rendered with fictional data and illustrative model replies. [Contributing](CONTRIBUTING.md) · [Report a bug or propose a feature](https://github.com/linw-dev/OneclickAI/issues/new/choose) · [Changes](CHANGELOG.md) · [Release checks](docs/RELEASE_CHECKLIST.md) · [Acknowledgements](ACKNOWLEDGEMENTS.md) · [Third-party licenses](Sources/OneclickAI/Resources/ThirdPartyNotices.txt) · [MIT](LICENSE)
