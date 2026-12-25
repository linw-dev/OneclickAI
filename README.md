<p align="center"><img src="docs/images/app-icon.png" width="78" alt="OneclickAI icon"></p>
<h1 align="center">OneclickAI</h1>
<p align="center"><strong>Compare two drafts offline. Choose which edits to keep.</strong></p>
<p align="center">Native macOS menu bar app · CLI and Swift libraries for macOS and Linux</p>
<p align="center">
  <a href="https://github.com/linw-dev/OneclickAI/actions/workflows/verify.yml"><img src="https://github.com/linw-dev/OneclickAI/actions/workflows/verify.yml/badge.svg?branch=main" alt="macOS and Linux verification"></a>
</p>
<p align="center">
  <strong>English</strong> · <a href="README_ZH.md">简体中文</a> ·
  <a href="https://github.com/linw-dev/OneclickAI/releases/tag/v1.4.0">v1.4.0 source preview</a> ·
  <a href="docs/CLI.md">CLI &amp; Swift</a> · <a href="docs/WORKFLOWS.md">Workflows</a> ·
  <a href="docs/PERFORMANCE.md">Benchmarks</a> · <a href="PRIVACY.md">Privacy</a>
</p>

A rewrite moves your meeting from **15:00** to **16:00**. Uncheck the time change, keep the new wording and add a reminder to bring sketches. Both drafts stay intact.

**[Try the meeting in your browser](https://linw-dev.github.io/OneclickAI/#en)** · [Spot a change from 20°C to 20°F](https://linw-dev.github.io/OneclickAI/#en/units) · [Compare two files in Terminal](#terminal-and-swift)

The browser demo uses fictional drafts and a preset sentence. You can try it without installing anything.

<picture>
  <source media="(prefers-color-scheme: dark)" srcset="docs/images/review-dark.png">
  <img src="docs/images/review.png" width="100%" alt="Two wording changes accepted. The proposed 16:00 is crossed out and the reviewed text still says 15:00.">
</picture>

Bring your own drafts, clean up a PDF paste or review a reply from a model you choose. **Compare and Tools work without an account, model, API key or Accessibility permission.** Both run locally and leave history untouched.

## Start here

### Mac app

Use Swift 6 and Make from recent Apple Command Line Tools or Xcode. The app targets macOS 13+. [KeyboardShortcuts](Vendor/KeyboardShortcuts/README.md) is bundled, so building from the source tree needs no dependency downloads.

```sh
git clone https://github.com/linw-dev/OneclickAI.git
cd OneclickAI
git switch --detach v1.4.0
make run
```

Or download the [source ZIP](https://github.com/linw-dev/OneclickAI/releases/download/v1.4.0/OneclickAI-1.4.0-source.zip) and [SHA-256 checksum](https://github.com/linw-dev/OneclickAI/releases/download/v1.4.0/OneclickAI-1.4.0-source.zip.sha256). Unpack the ZIP and run `make run` beside `Package.swift`. This opens `Build/OneclickAI.app` with a local ad-hoc signature. This **source preview** ships without a notarized installer.

1. Choose **Compare** in the workbench or press **⌘2**. A fresh workbench opens two versions of the same invitation. If you already entered text, use **Load sample** and confirm before replacing your drafts.
2. Press **⇧⌘D** to review. Uncheck the time change or choose **1 flagged → Keep original for flagged edits**.
3. Press **⇧⌘E** to edit a separate copy. Add “Please bring your latest sketches.” You can switch the reference on the left between Original and Revision while you write.
4. Press **⇧⌘C** to copy the full text or **⌥⌘↩** to use it in Tools. If there’s already text in Tools, the button reads **Replace workbench input**. Press **⌥⌘Z** immediately afterward to restore it.

<details>
<summary><strong>How to keep your review choices while you edit</strong></summary>

<picture>
  <source media="(prefers-color-scheme: dark)" srcset="docs/images/final-dark.png">
  <img src="docs/images/final.png" width="100%" alt="The revision on the left says 16:00. The editable copy on the right keeps 15:00 and adds a sentence about bringing sketches.">
</picture>

While editing, **⌘Z** undoes typing. Press **Esc** to return to the review. If you changed the copy, you can keep editing or discard the manual changes. Copy first if you want to keep them. Back in review, **⌘Z** undoes the last decision.

The two comparison drafts stay in the workbench until you close the window. The app never writes back to the files you opened.
</details>

<details>
<summary><strong>Open two files or review with the keyboard</strong></summary>

<picture>
  <source media="(prefers-color-scheme: dark)" srcset="docs/images/drafts-dark.png">
  <img src="docs/images/drafts.png" width="100%" alt="Original and revision have independent editors, Paste buttons, byte counts and Open file controls.">
</picture>

Paste text or open a nonempty UTF-8 text file on each side. The app reads a copy and leaves the file untouched. A cloud file provider may download the file. Review supports **128 KiB per side** and up to **256 selectable changes**. For longer documents, compare sections.

**What does a flag mean?** Local rules highlight some changes to values, times and HTTP(S) links. The digits can stay the same, as in `9 AM` becoming `9 PM` or `25 kg` becoming `25 lb`. The menu shows the total number of flagged edits. After you keep some originals, the bulk action shows how many are left.

Flags can miss changes. Press **⌘I** to inspect a whole edit. Keeping the original can also restore nearby words or adjacent table cells. To keep only part of a group, press **⇧⌘E** and adjust the copy. If tasks change places in a numbered list or schedule, mixed choices can repeat or drop a task even when the labels stay in place. Read through the right pane before copying.

| In the workbench | Action |
| --- | --- |
| **⌘1** / **⌘2** / **⌘,** | Workbench / Compare drafts / Settings |
| **⌘O** / **⇧⌘O** | Open the original / revision in Compare |
| **⌥⌘←** / **⌥⌘→** | Focus the original / revision |
| **⌥⌘Z** | Restore the previous draft command when Undo is available |
| **⇧⌘D** | Review two drafts or a completed result |
| **⌥⌘↑** / **⌥⌘↓** | Previous / next edit |
| **⌘K** / **⌘I** | Toggle the selected edit / show it in full |
| **⇧⌘E** / **Esc** | Edit final text / return from editing |
| **⌘Z** / **⇧⌘Z** | Undo / redo a review decision or a native edit |
| **⇧⌘C** / **⌥⌘↩** | Copy reviewed text / use it as input |

When you return to an unchanged draft, the editor restores your selection and brings the reading position back into view. Switching in or out of Compare recreates the editors and clears their native undo histories. **⌥⌘Z** still restores the last eligible draft operation.

After repeated whole-document replacements of drafts at least 128 KiB each, the app can limit native undo depth to manage memory. It keeps at least eight groups when the estimate passes 16 MiB. Ordinary typing does not trigger this limit.
</details>

<details>
<summary><strong>Find the app, change languages or try separate settings</strong></summary>

<img align="right" src="docs/images/menu-empty.png" width="235" alt="Menu with history off and local tools available before setting up a provider.">

Look for the sparkle in the Mac menu bar. **Compare drafts** opens the workbench without reading a selection. The four local tools open here if OneclickAI lacks Accessibility access or the menu cannot identify an external app. If your editor does not support selection access, open the workbench and paste the text.

Choose English or Simplified Chinese in **General → Appearance & menu bar → Interface language**, then relaunch. Press **⌘F** in a searchable settings list.

Run `./script/build_and_run.sh --preview` for a separate app identity and preferences. Rerunning it restarts that preview, so save your drafts first. Paste into the preview window directly. Only the standard build from `make run` registers the macOS Service. Read the [migration notes](PRIVACY.md) before upgrading.

<br clear="right">
</details>

### Terminal and Swift

On macOS or Linux with Swift 6, run these commands from the source directory. Compare the [original](Demo/original.txt) and [revision](Demo/revision.txt) to keep **15:00** and **20°C** in both languages. The first pipe does the same for a short invitation and prints `Share the draft at 15:00.`.

```sh
make cli
Build/bin/oneclick review --keep-flagged --files Demo/original.txt Demo/revision.txt
printf '%s' '["Send the draft at 15:00.","Share the draft at 16:00."]' | Build/bin/oneclick review --keep-flagged
printf '\n'
printf ' green   tea\ngreen tea\n茶\n' | Build/bin/oneclick clean-spacing unique-lines
printf 'green tea\n' | Build/bin/oneclick --check clean-spacing
swift run --package-path Examples OfflineDemo
```

`review` reports ranges and flags in JSON without excerpts. Supply two files explicitly with `--files`, or pipe in a pair of strings. `--keep-flagged` writes a complete draft and keeps the original at **whole** flagged edits. Check the result for missed changes or adjacent words. `--check` writes nothing and exits with 0 for the clean spacing sample. [File safety and exit codes](docs/CLI.md#read-two-text-files--读取两份文本文件)

In Swift, add `OneclickCore` for text tools or `OneclickReview` for grouping, flags and preview ranges. [SwiftPM setup](docs/CLI.md#use-swift-package-manager--接入-swift-项目) · [Example source](Examples/OfflineDemo.swift)

## Clean up pasted text

**Join lines** repairs wrapped prose while keeping paragraph breaks. **Combine** can run **Clean spaces → Deduplicate** on the original text, save the sequence or copy the equivalent shell command. Press **⇧⌘D** to keep a particular line break.

<picture>
  <source media="(prefers-color-scheme: dark)" srcset="docs/images/workbench-dark.png">
  <img src="docs/images/workbench.png" width="100%" alt="Join lines turns six lines of English and Chinese text into three, retaining the paragraph break.">
</picture>

<details>
<summary><strong>See a two-step cleanup and fix a trailing JSON comma</strong></summary>

<img src="docs/images/pipeline.png" width="100%" alt="Cleaning spaces before deduplication turns five lines into three.">

**Format JSON** runs separately. It preserves key order, duplicate keys, escapes and numbers such as `1e9000`. Try `{"items":[1,2,]}`. **Go to error** selects the comma. **Remove comma** deletes just that character. Press **⌘Z** to undo.

Select the second `"tea"` in `["tea","tea"]` and use the formatted result as input. The same occurrence stays selected. Press **⌥⌘Z** to restore the previous text and selection.

<img src="docs/images/json-error.png" width="100%" alt="An invalid JSON preview offers to locate or remove one trailing comma.">
</details>

## Choose where text goes

| Mode | How to use it | Destination |
| --- | --- | --- |
| Tools | Type, paste or use **Services → Open in OneclickAI** in a participating Mac app | On this Mac. The Service imports a copy without submitting or replacing it. |
| On-device AI | Choose an Agent and press **⌘↩** | Apple's on-device Foundation Models session. If unavailable, generation stays disabled. No provider fallback. |
| Provider AI | Choose a provider in the workbench and press **⌘↩** | Only that configuration receives the prepared input, prompt and parameters. |
| HTTP workflow | Try the [offline example](docs/WORKFLOWS.md), then configure your own request and response fields | Preview stays local. A live action sends the configured headers and rendered body to the specified URL. |

On-device AI needs an eligible Apple Silicon Mac, macOS 26+, a build with the Foundation Models SDK and an available Apple Intelligence model. Both AI modes have a 12,000-character input limit. A model may have a smaller context. If a stream stops early, the workbench leaves the preview selectable and disables whole-result actions. Workbench runs never add history.

### Stay in your editor

Select text in another app and choose a menu bar action. Cross-app reading and write-back use Accessibility. Local tools show a preview. New installations default to review for Agents and workflows too. Choose **Compare** on a completed floating result to open the original selection and proposed replacement side by side. Comparing leaves the editor untouched. You can also copy, append or replace from the panel. A changed destination, editor or selection can block the action.

**No edit sent** means this attempt stopped before writing to the editor. **Last edit unconfirmed** means the change may already be there. Check the original before retrying, especially after **Append**.

For a workflow with two fields, **Copy** uses the visible tab. **Compare write-back**, **Append** and **Replace** use the mapped write-back text. [See both fields](docs/WORKFLOWS.md)

<p align="center"><img src="docs/images/comparison.png" width="566" alt="Two sample translations in a floating panel, with controls to switch the chosen result, revise, copy, append or replace"></p>

Set the provider strategy in **General → Processing**. **Sequential mode** tries eligible providers by priority. **Parallel comparison** queues distinct eligible configurations with 2–4 requests in flight and shows the first success initially. It applies only to floating review. Multiple providers can receive the same input. A follow-up includes the original input, current result and new instruction.

<details>
<summary><strong>Configure a provider, restrict an Agent or set up shortcuts</strong></summary>

<img src="docs/images/provider.png" width="100%" alt="Provider settings show the URL, model search, Keychain control, connection test and HTTP warning">

1. In **Providers**, check the Base URL and model ID. For authenticated services use **Save to Keychain**. All 22 editable presets start disabled.
2. **Find models** sends one GET to the same origin using any saved credentials, without your draft. The picker omits conflicting Unicode spellings. You can enter the exact model ID manually. **Test connection** sends a fixed `ping` once and may be billable.
3. Turn on **Enable this provider**. New Agents include all enabled providers by default.
4. To limit where text goes, open **Agent** and select the Agent. Under **Providers and parameter overrides**, select the provider and click **Only this provider**. Newly enabled providers stay out until you add them. Check the routing before using a shortcut.

The client speaks OpenAI-compatible Chat Completions. Presets include Ollama, vLLM, CLIProxyAPI, OpenAI, Azure OpenAI, DeepSeek, OpenRouter, Groq, Qwen and others. Check the actual URL, model, protocol and capabilities of your service. Some require a gateway. Transient errors can trigger up to two retries per provider. Compatibility attempts after HTTP 400 can send the input again.

Edit prompts, provider overrides, shortcuts and per-app completion actions. Single-Fn rules may require Input Monitoring. The menu works without any global shortcuts.
</details>

## History and privacy

<img align="right" src="docs/images/menu.png" width="196" alt="Menu bar actions with optional history enabled and sample activity.">

History is off on new installs. When enabled, it retains up to 100 successful cross-app Agent or workflow runs, including source and output. Search entries or compare a saved result with its source. Pausing keeps earlier entries. Pausing or clearing also stops pending requests from adding records.

Large histories save in the background. Quit normally to finish pending writes. A force quit can lose recent additions.

Saved provider keys and workflow header values use Keychain. URLs, prompts, templates and enabled history live in preferences. Keep secrets out of them. Full-text variables can send more than your selection. Clipboard managers may retain temporary copies. [Data flow and permissions](PRIVACY.md) · [Report a vulnerability privately](SECURITY.md)

<br clear="right">

## Measured on Apple Silicon

| Local operation | v1.3.0 (ms) | v1.3.1 (ms) | Old / new |
| --- | ---: | ---: | ---: |
| Import a short JSON draft with a font change, through first-character layout | 112.716 | 0.560 | 201.38× |
| Same drafts, font unchanged | 0.536 | 0.513 | 1.05× |
| Import another long draft of equal length with a font change | 225.673 | 112.917 | 2.00× |
| Compare and preview two time changes around 1,200 bilingual notes | 3.345 | 0.025 | 134.94× |
| Compare a time, a price and a link spread over 62,035 bytes | 4.086 | 0.028 | 144.00× |
| Compare the same changes in a 142-byte note | 0.0081 | 0.0130 | 0.62× |
| Clean spacing in 1,480,000 bytes of already clean Chinese text | 3.464 | 0.834 | 4.11× |

The first three rows time a hidden editor from import through layout of the first character. The long drafts have 66,012 UTF-16 code units each and the short JSON has 14. Each ratio compares two medians of 18 samples. The other rows use five rounds of 21 samples and report median times and median paired ratios. The short note took about 5 µs longer.

Measured on one Mac. Timings exclude window drawing, network latency and model generation. [Reproduce these measurements and see the slower cases](docs/PERFORMANCE.md)

## Build and contribute

```sh
make test check-cli check-package check-replays  # macOS and Linux
make verify integration                          # macOS app and loopback HTTP
make universal                                   # arm64 + x86_64 with a supported Mac SDK
```

Use macOS 14+ with Swift Testing for app tests. Images show real views rendered with fictional data and illustrative model replies. [Contributing](CONTRIBUTING.md) · [Report a bug or propose a feature](https://github.com/linw-dev/OneclickAI/issues/new/choose) · [Changes](CHANGELOG.md) · [Release checks](docs/RELEASE_CHECKLIST.md) · [Acknowledgements](ACKNOWLEDGEMENTS.md) · [Third-party licenses](Sources/OneclickAI/Resources/ThirdPartyNotices.txt) · [MIT](LICENSE)
