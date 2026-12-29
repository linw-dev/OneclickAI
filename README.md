<p align="center"><img src="docs/images/app-icon.png" width="78" alt="OneclickAI icon"></p>
<h1 align="center">OneclickAI</h1>
<p align="center"><strong>Translate, polish or run a workflow on selected text from your Mac menu bar.</strong></p>
<p align="center">
  <a href="https://github.com/linw-dev/OneclickAI/releases/download/v1.7.1/OneclickAI-1.7.1-macOS-universal-adhoc.dmg"><img src="docs/images/download-macos.svg" width="268" alt="Download OneclickAI for macOS (DMG)"></a><br>
  Apple Silicon and Intel · <strong>Not notarized</strong><br>
  <a href="#mac-app">First launch guide</a> · <a href="https://github.com/linw-dev/OneclickAI/releases/download/v1.7.1/OneclickAI-1.7.1-macOS-universal-adhoc.dmg.sha256">SHA-256</a>
</p>
<p align="center">
  <strong>English</strong> · <a href="README_ZH.md">简体中文</a> ·
  <a href="https://github.com/linw-dev/OneclickAI/releases/tag/v1.7.1">v1.7.1 preview</a> ·
  <a href="#offline-reviewer">Offline HTML</a> · <a href="#terminal-and-swift">CLI &amp; Swift</a> ·
  <a href="https://linw-dev.github.io/OneclickAI/benchmarks/#en">Benchmarks</a> · <a href="PRIVACY.md">Privacy</a>
</p>

Select a paragraph in your editor and run an Agent or HTTP workflow from the menu bar or a shortcut. Preview the result beside your text, then copy it, append it or replace the selection.

**Try it without permissions or an API key.** Open **General → Result panel → Try a sample**. Switch between two answers with **⌥↑ / ⌥↓**, press **Space** to choose one and hold **⌘** for shortcuts.

<p align="center"><img src="docs/images/keyboard-sample.png" width="460" alt="The practice panel shows two sample answers and keyboard shortcuts for Copy, Append and Replace."></p>

## Start here

### Mac app

**[Download for macOS v1.7.1](https://github.com/linw-dev/OneclickAI/releases/download/v1.7.1/OneclickAI-1.7.1-macOS-universal-adhoc.dmg)** · DMG · Apple Silicon and Intel · Targets macOS 13 and later. No compiler or Xcode needed.

**This preview is not notarized.** The app uses an ad hoc signature and has no Developer ID. Expect macOS to block the first launch. Upgrading? Save your drafts, quit OneclickAI and read the [migration notes](PRIVACY.md#what-is-stored). The app shares settings with the standard source build. For two-draft review, use the [offline HTML](#offline-reviewer) or [CLI](#terminal-and-swift).

1. Check the source of the download and verify the file. Open the DMG and drag **OneclickAI** to **Applications**.
2. Eject the disk image and open **OneclickAI** from Applications. First launch opens **General**. To return, click the sparkle in the menu bar and choose **Open settings**.
3. If macOS only says it cannot verify the developer or check for malicious software, dismiss the alert. If you trust this copy and your Mac allows it, go to **System Settings → Privacy & Security**, find OneclickAI and choose **Open Anyway**. Follow the confirmation prompt. [Apple’s guidance](https://support.apple.com/en-us/102445)

Stop if macOS reports damage, malware or a risk of harm, or if device policy blocks the app. Keep Gatekeeper enabled. You can also use the [offline reviewer](#offline-reviewer).

**Accessibility is required to read or change selected text in other apps.** Choose **Skip for now** or press **Esc** in the first-launch guide to try the sample first. Return to **General → Permissions & status** when ready. Standard keyboard combinations need no Input Monitoring access.

<details>
<summary><strong>Use selected text in other apps</strong></summary>

<picture>
  <source media="(prefers-color-scheme: dark)" srcset="docs/images/first-launch-dark.png">
  <img src="docs/images/first-launch.png" width="496" alt="First launch gives you two choices, Skip for now and Request Accessibility.">
</picture>

Choose **Request Accessibility**. If no prompt appears, click **Open System Settings**. The floating OneclickAI guide appears beside System Settings and hides when you switch apps.

- **macOS 27.3 and later**. In System & App Protection Override, open OneclickAI or add it with **+ → Recently Requested → OneclickAI**. Use **Choose Apps** to allow just the editors you use. If OneclickAI is missing, click **Choose App…** and drag the icon into the file picker. You can also click **Copy App Path**, press ⇧⌘G in the picker and paste.
- **Earlier versions**. Turn on OneclickAI in Accessibility. If missing, drag its icon from the guide into the list. If the list rejects the drop, use **+** to select the app.

<img src="docs/images/coach-modern.png" width="300" alt="Add OneclickAI from Recently Requested and choose editors."> <img src="docs/images/coach-legacy.png" width="300" alt="Drag the icon into Accessibility on older systems.">

**Switch on but access still off?** After an ad hoc update, macOS may retain a [permission entry for an older copy](https://developer.apple.com/documentation/technotes/tn3127-inside-code-signing-requirements). Save any pending edits, quit from the menu bar and reopen OneclickAI from Applications. If necessary, quit again, eject the installer and remove only **OneclickAI** from the Accessibility list with **−**. Click **+**, press **⇧⌘G**, enter `/Applications/OneclickAI.app` and enable that copy. Reopen the app and check **General → Permissions & status**.

Confirm access in macOS. OneclickAI checks again when you return. You can also click **Check again**.

</details>

<details>
<summary><strong>Set up Input Monitoring for Fn alone</strong></summary>

Only a shortcut that uses **Fn by itself** may need this permission. With an Fn rule enabled, go to **General → Permissions & status → Input Monitoring**.

1. If access is missing, choose **Request access** or **Open System Settings**. A floating guide appears beside System Settings.
2. Turn on **OneclickAI** in the Input Monitoring list. If it’s missing, drag the app icon from the guide into the list. If macOS rejects the drop, click **Copy App Path** in the guide, click **+** in System Settings, press **⇧⌘G** and paste the path. Add the app and enable its switch.
3. Confirm any macOS prompt. The app refreshes its status automatically. If macOS asks you to quit and reopen the app, follow that prompt.

<img src="docs/images/coach-input.png" width="300" alt="The Input Monitoring guide shows the app icon for dragging and the Copy App Path button.">

</details>

<details>
<summary><strong>Verify the DMG with SHA-256</strong></summary>

Save the [checksum](https://github.com/linw-dev/OneclickAI/releases/download/v1.7.1/OneclickAI-1.7.1-macOS-universal-adhoc.dmg.sha256) beside the DMG. Keep both filenames unchanged and run this command in that folder. Look for the filename followed by `OK`. If verification fails, do not open the file. A match confirms the file contents. Check the source separately.

```sh
shasum -a 256 -c OneclickAI-1.7.1-macOS-universal-adhoc.dmg.sha256
```

</details>

<details>
<summary><strong>Optional · Build from source</strong></summary>

Use Swift 6 and Make from recent Apple Command Line Tools or Xcode. [KeyboardShortcuts](Vendor/KeyboardShortcuts/README.md) is bundled, so building from the source tree needs no dependency downloads. For separate settings, use `./script/build_and_run.sh --preview` in place of `make run`. Both commands launch the app with `--settings` to open General.

```sh
git clone https://github.com/linw-dev/OneclickAI.git &&
cd OneclickAI &&
git switch --detach v1.7.1 &&
make run
```

Or download the [source ZIP](https://github.com/linw-dev/OneclickAI/releases/download/v1.7.1/OneclickAI-1.7.1-source.zip) and [SHA-256 checksum](https://github.com/linw-dev/OneclickAI/releases/download/v1.7.1/OneclickAI-1.7.1-source.zip.sha256). [Verify the download](docs/CLI.md#get-the-source--获取源码), unzip it and run `make run` beside `Package.swift`. This opens `Build/OneclickAI.app` with a local ad-hoc signature.

</details>

### Smart docking and keyboard controls

Open **General → Result panel → Try a sample**. No permissions, provider or API key required. Copy updates the clipboard. The sample simulates follow-ups, Replace and Append.

- Smart docking picks an edge when the panel opens. Choose the nearest button per Agent or select a bottom bar or left column in **General → Result panel → Action layout**.
- Press **⌃⇧J** to focus a visible panel. Enable **Keyboard first** for automatic focus when a shortcut opens a preview. Hold **⌘** for hints.
- **⇧⌘C** copies the current result, **⌥⌘↩** replaces, and **⇧⌘↩** appends. You can change these shortcuts and the focus key. During generation you can copy the text received so far. Wait for completion or choose Stop before writing back.
- Use **Tab** or **⇧Tab** to choose an action and **Space** to run it. Browse other answers with **⌥↑ / ⌥↓** and press **Space** to adopt one.
- Press **/** to refine. Return submits the prompt and **Esc** hides it while retaining the draft. Press **Esc** again to leave the panel. Pinned panels stay open.

<details>
<summary>Customize the shortcuts</summary>

<p align="center"><img src="docs/images/result-settings.png" width="100%" alt="Result panel settings for keyboard focus, shortcuts and the local practice panel."></p>

</details>

### Menu bar shortcuts (current source)

**The v1.7.1 download still has the original menu.** Build this branch to open the fan with a click on the menu bar sparkle. Right-click the sparkle or click the app icon at the center to open the details panel shown below.

<p align="center"><img src="docs/images/fan.png" width="378" alt="Fan menu with the target app, result action and five shortcuts."> <img src="docs/images/commands-dark.png" width="378" alt="Keyboard search for Agents and workflows."></p>

- **Mouse**　Click a segment or drag from the sparkle and release over an action. Release in a gap or back on the sparkle to cancel. The center action opens setup if a provider is missing.
- **Keyboard**　Use left and right to choose a segment, then Return to run. Type, press **/** or **⌘F**, or choose **More** to search. Use up and down, then Return, or press a displayed **⌘number** shortcut. **Esc** returns to the fan and a second press closes it.
- **Stable positions**　Use the details panel to set an app’s preferred Agent. A one-off run leaves the layout unchanged. Choose HTTP workflows explicitly in the list. Opening the menu and searching never reads or sends selected text.
- **History and settings**　The clock opens History. A crossed-out eye means recording is paused. Right-click the sparkle to toggle history, inspect trends, change result handling or quit.

### Stay in your editor

<img align="right" src="docs/images/menu-empty.png" width="235" alt="The menu before provider setup, with history off.">

1. For **Translate** or **Polish**, enable a provider in **Providers** and make sure the Agent can use it. An [HTTP workflow](docs/WORKFLOWS.md) uses its own URL and headers and needs no AI provider.
2. Select text in a supported app and click the sparkle in the menu bar. Check **App**, **After AI runs** and history before running anything. New installations default to **Preview only**. Upgrades keep your saved rules.
3. Run the current Agent with the main button, or click **…** to choose another Agent or a saved workflow. You can also assign a shortcut. A changed target, editor or selection can block write-back.

**No edit sent** means this attempt stopped before writing to the editor. **Last edit unconfirmed** means the change may already be there. Check the original before retrying, especially after **Append**.

In **General → Appearance & menu bar**, select **System**, **Light** or **Dark** to change the theme immediately. Changing the interface language takes effect after relaunch. Use **⌘K** to find a setting, app, Agent, model or workflow. Use **↑↓** to select, **Return** to open and **Esc** to dismiss. **⌘F** searches the current list.

<br clear="right">

### Where does my text go?

Open **Apps** and choose an app by name. Follow its default menu action from app to Agent, provider and result. Select a step to edit it. For multiple providers, inspect the fallback order or parallel candidates. Shortcuts and independent HTTP workflows use their own rules.

<p align="center"><img src="docs/images/settings-route.png" width="100%" alt="TextEdit uses Translate with OpenAI and keeps the original text in preview mode."></p>

Click **Preview** or press **⌥⌘P** to try the menu and result panel. Changes on the left save immediately. The preferred Agent and completion action apply to this app. The button layout applies to all apps. The example on the right uses built-in text and never reads a selection, calls a provider, modifies the clipboard or writes to an editor.

### Providers and workflows

<details>
<summary><strong>Configure a provider, restrict an Agent or set up shortcuts</strong></summary>

<img src="docs/images/provider.png" width="100%" alt="Provider settings show the enable switch, model, Keychain control and manual connection test">

1. In **Providers**, check the Base URL and model ID. For authenticated services use **Save to Keychain**. All 33 editable presets start disabled.
2. **Find models** sends one GET to the same origin using any saved credentials, without your draft. The picker omits conflicting Unicode spellings. You can enter the exact model ID manually. **Test connection** sends a fixed `ping` once and may be billable.
3. Turn on the switch beside **Configuration**. **Enabled** makes it eligible for requests. The connection test has its own status. New Agents include all enabled providers by default.
4. To limit where text goes, open **Agent** and select the Agent. Under **Providers and parameter overrides**, choose **Only this provider** for the intended provider. If only one is enabled, its controls appear directly. Newly enabled providers stay out until you add them. Check the routing before using a shortcut.

**For text translation with OpenAI**, set Base URL to `https://api.openai.com/v1` and Model to `gpt-5.4-mini`. `gpt-transcribe` requires audio input. For a 404, check the model ID, Chat Completions support and project access.

**After upgrading**, use **Add Provider** to add individual presets without resetting your settings. Existing proxy configurations remain as custom compatible APIs. Choose the region matching your key. Replace the workspace ID for Qwen or the resource name for Azure. Enter your Azure deployment name or loaded LM Studio model ID in Model.

The client speaks OpenAI-compatible Chat Completions. Presets include Ollama, vLLM, LM Studio, OpenAI, Azure OpenAI, Claude, Gemini, DeepSeek, OpenRouter, Groq, Qwen, Baidu Qianfan, Tencent Hunyuan and others. Check the actual URL, model, protocol and capabilities of your service. Some require a gateway. Transient errors can trigger up to two retries per provider. Compatibility attempts after HTTP 400 can send the input again.

Edit prompts, provider overrides, shortcuts and per-app completion actions. The menu works without any global shortcuts.
</details>

In **General → Processing**, turn on **Compare providers in parallel** to compare replies in **Preview only** mode. Set the concurrency limit between 2 and 4. OneclickAI queues the remaining eligible configurations and shows the first successful reply. Multiple providers can receive the same input. With this switch off or automatic write-back on, it tries providers in priority order. A follow-up includes the original input, current result and new instruction.

For a custom HTTP endpoint, try the [offline workflow example](docs/WORKFLOWS.md). A live run sends the configured headers and rendered request body directly to the URL you set.

For a workflow with two fields, **Copy** uses the visible tab. **Append** and **Replace** use the mapped write-back text. [See both fields](docs/WORKFLOWS.md)

## History and privacy

<img align="right" src="docs/images/menu.png" width="196" alt="Menu bar actions with optional history enabled and sample activity.">

History is off on new installs. When enabled, it retains up to 100 successful cross-app Agent or workflow runs, including source and output. Search the entries and copy either the original text or the result. Pausing keeps earlier entries. Pausing or clearing also stops pending requests from adding records.

Large histories save in the background. Quit normally to finish pending writes. A force quit can lose recent additions.

Saved provider keys and workflow header values use Keychain. URLs, prompts, templates and enabled history live in preferences. Keep secrets out of them. Full-text variables can send more than your selection. Clipboard managers may retain temporary copies. [Data flow and permissions](PRIVACY.md) · [Report a vulnerability privately](SECURITY.md)

<br clear="right">

## Other tools

### Offline reviewer

**[Try the meeting](https://linw-dev.github.io/OneclickAI/#en)** · [Find a missing task](https://linw-dev.github.io/OneclickAI/#en/tasks) · **[Download the offline reviewer](https://github.com/linw-dev/OneclickAI/releases/download/v1.7.1/OneclickAI-1.7.1-offline.html)** · [SHA-256](https://github.com/linw-dev/OneclickAI/releases/download/v1.7.1/OneclickAI-1.7.1-offline.html.sha256)

The live demo uses fictional text. To compare your own drafts, open the standalone HTML on your computer. It runs the Swift comparison engine from `OneclickReview` through WebAssembly. No installation, account, server, model or API key required.

1. [Verify the download](Portable/README.md#check-the-download--核对下载文件). Open the HTML file from disk in a current desktop browser. You can disconnect first.
2. Choose **Load example**, then **Review changes**. To use your own drafts, paste text into each side or use the file buttons. You can also drop one UTF-8 text file on each side.
3. **All edits start checked.** In the sample, choose **Keep flagged originals** for the four flags. Look for the new wording, **15:00** and **20°C** in both languages. Flags can miss changes. With your own text, check each edit even if there are no flags.
4. Choose **Edit final text**, add a sentence and press **⌘S** or **Ctrl+S**. Check your downloads for `oneclick-edited.txt` before closing.

**Replacing the entire edited copy?** Select all and type over it. In Chrome 158 on macOS, deleting everything first can leave the editor blank after undo and redo. If you see “The edited copy is empty,” cancel the download and check the text. [What you can still save](Portable/README.md#replacing-the-entire-copy--整篇替换)

**Back in review?** Saving here gives you `oneclick-final.txt` with the checkbox choices alone. Choose **Resume editing** to save the sentence you added. If you changed any checkboxes, choose **Check edits → Save earlier edit** to save your copy and keep the new choices.

<details>
<summary><strong>See the two drafts and the edited copy</strong></summary>

<picture>
  <source media="(prefers-color-scheme: dark)" srcset="docs/images/portable-dark.png">
  <img src="docs/images/portable.png" width="100%" alt="The two notices differ in wording, time and temperature unit. Each draft has an Open file button and byte count.">
</picture>

<picture>
  <source media="(prefers-color-scheme: dark)" srcset="docs/images/edit-dark.png">
  <img src="docs/images/edit.png" width="100%" alt="The reference on the left says 16:00 and 20°F. The edited copy keeps 15:00 and 20°C and adds a reminder about sketches.">
</picture>

Press **Esc** to check your choices. After a change, **Restore earlier choices** lets you keep writing. **Use current preview** asks before discarding your typing.

</details>

Each input can be up to **128 KiB**. The file makes no network requests and keeps no draft history. Reloading or closing ends the session. Downloads are unencrypted. [Keyboard shortcuts, line endings and troubleshooting](Portable/README.md)

### Terminal and Swift

You'll need Swift 6 and Make on macOS or Linux. Download the [v1.7.1 source ZIP](https://github.com/linw-dev/OneclickAI/releases/download/v1.7.1/OneclickAI-1.7.1-source.zip) and [SHA-256 checksum](https://github.com/linw-dev/OneclickAI/releases/download/v1.7.1/OneclickAI-1.7.1-source.zip.sha256) if you don't have a checkout. [Check the ZIP](docs/CLI.md#get-the-source--获取源码) before extracting it, then open a terminal in the folder containing `Makefile`. Try the [original](Demo/original.txt) and [revision](Demo/revision.txt) first.

```sh
make cli &&
review_page='Build/review.html' &&
Build/bin/oneclick review --html "$review_page" --files Demo/original.txt Demo/revision.txt &&
printf 'Created %s\n' "$review_page"
```

Open `Build/review.html` in a browser only after you see `Created Build/review.html`. The command leaves an existing file in place. For another run, set `review_page` to a new path.

Choose **Keep flagged originals** to keep **15:00** and **20°C** in both languages. Inspect the other two edits and choose **Save final text** to download `oneclick-final.txt`. No server is needed.

**For your own drafts**, replace the two paths after `--files` with the original and revision, each in quotes. Pick a new `.html` path in a private folder. The page contains both complete drafts, including rejected text, without encryption. Reloading resets the choices. [Offline controls and file safety](docs/CLI.md#offline-review--离线审阅)

<picture>
  <source media="(prefers-color-scheme: dark)" srcset="docs/images/offline-dark.png">
  <img src="docs/images/offline.png" width="100%" alt="Private browser review after keeping four flagged originals. The preview uses share and 分享 while both notices still say 15:00 and 20°C.">
</picture>

To save the mixed result directly, choose a new `.txt` path. The first command creates `Build/final.txt` and refuses to overwrite it. The second prints `Share the draft at 15:00.`.

```sh
Build/bin/oneclick review --keep-flagged --output Build/final.txt --files Demo/original.txt Demo/revision.txt
printf '%s' '["Send the draft at 15:00.","Share the draft at 16:00."]' | Build/bin/oneclick review --keep-flagged
printf '\n'
printf ' green   tea\ngreen tea\n茶\n' | Build/bin/oneclick clean-spacing unique-lines
printf 'green tea\n' | Build/bin/oneclick --check clean-spacing
swift run --package-path Examples OfflineDemo
```

`review` reports ranges and flags in JSON without excerpts. Supply two files explicitly with `--files`, or pipe in a pair of strings. `--keep-flagged` writes a complete draft and keeps the original at **whole** flagged edits. With `--output`, inspect the file after an interruption. It may be incomplete. Check the result for missed changes or adjacent words. `--check` writes nothing and exits with 0 for the clean spacing sample. [`--check review --flagged`](docs/CLI.md#check-for-flags--只检查标记) can tell a script whether the comparison found any number or link flags. [File safety and exit codes](docs/CLI.md#read-two-text-files--读取两份文本文件)

In Swift, add `OneclickCore` for text tools or `OneclickReview` for grouping, flags and preview ranges. Check for dropped and repeated tasks with [`taskMoves`](docs/CLI.md#check-moved-tasks--核对调序任务). [SwiftPM setup](docs/CLI.md#use-swift-package-manager--接入-swift-项目) · [Example source](Examples/OfflineDemo.swift)

## Measured on Apple Silicon

| Local task | v1.5.0 (ms) | v1.6.0 (ms) | Old / new |
| --- | ---: | ---: | ---: |
| Compare a long link with Chinese at the start of its path | 16.118 | 2.202 | 7.37× |
| Same drafts through a CLI pipe, keeping the original link | 20.595 | 6.483 | 3.17× |
| Short link through a CLI pipe | 2.824 | 2.797 | 1.01× |
| Compare a price and percentage as separate choices in v1.6.0 | 0.00796 | 0.01313 | 0.62× |
| Keep 45,000 list items with mixed digits in Swift | 7.781 | 5.481 | 1.41× |
| Decode 16,384 events with two previous previews held | 102.70 | 36.35 | 2.83× |

The **7.37×** comparison uses a 120,045-byte stress case with 讲义 near the start of a long URL. Including CLI startup and I/O, the ratio was **3.17×**. Both short-link commands took about 2.8 ms. Splitting a price and percentage into two choices cost about 5 µs. In the streaming test the process peak rose from 16.4 to 17.1 MiB.

One Apple M6 Mac, synthetic inputs. Timings exclude network, model and drawing time. The table shows medians from five paired rounds of 21 trials, including the median of the five ratios. [Explore all 208 measurements](https://linw-dev.github.io/OneclickAI/benchmarks/#en) · [Raw data and reproduction steps](docs/PERFORMANCE.md)

## Build and contribute

<a href="https://github.com/linw-dev/OneclickAI/actions/workflows/verify.yml"><img src="https://github.com/linw-dev/OneclickAI/actions/workflows/verify.yml/badge.svg?branch=main" alt="macOS and Linux verification"></a>

To test the libraries, CLI, source package and offline examples, use Swift 6, Make, Python 3 and Git. Use Linux or a Mac with macOS 14+ and Swift Testing.

```sh
make test check-cli check-package check-replays
```

On a Mac with macOS 14+ and Swift Testing, verify the app in Debug and Release and test HTTP over loopback.

```sh
make verify integration
```

To build for both arm64 and x86_64, run `make universal` with a Mac SDK that supports both.

Images show real views rendered with fictional data and illustrative model replies. [Contributing](CONTRIBUTING.md) · [Report a bug or propose a feature](https://github.com/linw-dev/OneclickAI/issues/new/choose) · [Changes](CHANGELOG.md) · [Release checks](docs/RELEASE_CHECKLIST.md) · [Acknowledgements](ACKNOWLEDGEMENTS.md) · [Third-party licenses](Sources/OneclickAI/Resources/ThirdPartyNotices.txt) · [MIT](LICENSE)
