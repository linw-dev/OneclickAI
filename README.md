<p align="center"><img src="docs/images/app-icon.png" width="78" alt="OneclickAI icon"></p>
<h1 align="center">OneclickAI</h1>
<p align="center"><strong>Translate, polish or run a workflow on selected text from your Mac menu bar.</strong></p>
<p align="center">
  <a href="https://github.com/linw-dev/OneclickAI/releases/download/v1.8.0/OneclickAI-1.8.0-macOS-universal-adhoc.dmg"><img src="docs/images/download-macos.svg" width="268" alt="Download OneclickAI for macOS (DMG)"></a><br>
  Apple Silicon and Intel · <strong>Not notarized</strong><br>
  <a href="#mac-app">First launch guide</a> · <a href="https://github.com/linw-dev/OneclickAI/releases/download/v1.8.0/OneclickAI-1.8.0-macOS-universal-adhoc.dmg.sha256">SHA-256</a>
</p>
<p align="center">
  <strong>English</strong> · <a href="README_ZH.md">简体中文</a> ·
  <a href="https://github.com/linw-dev/OneclickAI/releases/tag/v1.8.0">v1.8.0 preview</a> ·
  <a href="https://linw-dev.github.io/OneclickAI/#en"><strong>Try the fan menu online</strong></a> ·
  <a href="PRIVACY.md">Privacy</a>
</p>

Select a paragraph in your editor. Click the menu bar sparkle and choose **Translate** or **Polish**. With **Preview only**, you can read the answer beside the original, then copy it, append it or replace the selection. You can also run a saved HTTP workflow or use a shortcut.

<p align="center"><img src="docs/images/fan.png" width="378" alt="Fan menu with the target app, result action and five shortcuts."> <img src="docs/images/commands-dark.png" width="378" alt="Keyboard search for Agents and workflows."></p>

**Try it in your browser.** [Choose a segment and apply a sample result](https://linw-dev.github.io/OneclickAI/#en). The simulation uses built-in text and answers. It never reads your selection, calls a model, changes your clipboard or writes to another app.

## Start here

### Mac app

**[Download for macOS v1.8.0](https://github.com/linw-dev/OneclickAI/releases/download/v1.8.0/OneclickAI-1.8.0-macOS-universal-adhoc.dmg)** · DMG · Apple Silicon and Intel · Targets macOS 13 and later. No compiler or Xcode needed.

**This preview is not notarized.** The app uses an ad hoc signature and has no Developer ID. Expect macOS to block the first launch.

**Upgrading from an earlier version?** Save your drafts and quit the old app first. The DMG shares settings with the standard source build. Check [saved rules and history](PRIVACY.md#what-is-stored) before your first run.

- **v1.7.0** removed the text workbench, its file and draft tools, Apple’s on-device model mode and the Service for importing selections. Start in your editor and use the menu bar. For two drafts, use the separate [offline reviewer](#offline-reviewer).
- **v1.7.1** removed **Selection tools** and its four local actions from the Mac app. The [CLI and Swift libraries](#terminal-and-swift) remain available separately.

**Install and open the app**

1. Check the source of the download and verify the file. Open the DMG and drag **OneclickAI** to **Applications**.
2. Eject the disk image and open **OneclickAI** from Applications. First launch opens **General**. To return, click the sparkle in the menu bar and click the gear at the bottom of the fan.
3. If macOS only says it cannot verify the developer or check for malicious software, dismiss the alert. If you trust this copy and your Mac allows it, go to **System Settings → Privacy & Security**, find OneclickAI and choose **Open Anyway**. Follow the confirmation prompt. [Apple’s guidance](https://support.apple.com/en-us/102445)

Stop if macOS reports damage, malware or a risk of harm, or if device policy blocks the app. Keep Gatekeeper enabled.

**Accessibility is required to read or change selected text in other apps.** Choose **Skip for now** or press **Esc** in the first-launch guide to [try the sample first](#smart-docking-and-keyboard-controls). Return to **General → Permissions & status** when ready. Standard keyboard combinations need no Input Monitoring access.

<details>
<summary><strong>Use selected text in other apps</strong></summary>

<picture>
  <source media="(prefers-color-scheme: dark)" srcset="docs/images/first-launch-dark.png">
  <img src="docs/images/first-launch.png" width="496" alt="First launch gives you two choices, Skip for now and Request Accessibility.">
</picture>

Choose **Request Accessibility** in the first-launch guide, or **Request access** under **General → Permissions & status → Accessibility**. If no prompt appears, click **Open System Settings**. The floating OneclickAI guide appears beside System Settings and hides when you switch apps.

- **macOS 27.3 and later**. In System & App Protection Override, open OneclickAI or add it with **+ → Recently Requested → OneclickAI**. Use **Choose Apps** to allow just the editors you use. If OneclickAI is missing, click **Choose App…** and drag the icon into the file picker. You can also click **Copy App Path**, press ⇧⌘G in the picker and paste.
- **Earlier versions**. Turn on OneclickAI in Accessibility. If missing, drag its icon from the guide into the list. If the list rejects the drop, use **+** to select the app.

<img src="docs/images/coach-modern.png" width="300" alt="Add OneclickAI from Recently Requested and choose editors."> <img src="docs/images/coach-legacy.png" width="300" alt="Drag the icon into Accessibility on older systems.">

Confirm access in macOS and return to OneclickAI. It checks again automatically. You can also select **Check again**.

**Still no access?** Save any edits first. To restart OneclickAI, right-click the menu bar sparkle, choose **Quit** and reopen it from Applications.

- **macOS 27.3 and later**. Check that **Choose Apps** includes the editor you want to use. After a change, return to the editor. If access still fails, quit and reopen OneclickAI.
- **Earlier versions**. After an ad hoc update, macOS may retain a [permission entry for an older copy](https://developer.apple.com/documentation/technotes/tn3127-inside-code-signing-requirements). If the switch is on but restarting doesn’t help, quit OneclickAI, eject the installer and remove only **OneclickAI** from the Accessibility list with **−**. Click **+**, press **⇧⌘G**, enter `/Applications/OneclickAI.app` and enable that copy. Reopen it and check **General → Permissions & status**.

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

Save the [checksum](https://github.com/linw-dev/OneclickAI/releases/download/v1.8.0/OneclickAI-1.8.0-macOS-universal-adhoc.dmg.sha256) beside the DMG. Keep both filenames unchanged and run this command in that folder. Look for the filename followed by `OK`. If verification fails, do not open the file. A match confirms the file contents. Check the source separately.

```sh
shasum -a 256 -c OneclickAI-1.8.0-macOS-universal-adhoc.dmg.sha256
```

</details>

<details>
<summary><strong>Optional · Build from source</strong></summary>

Use Swift 6 and Make from recent Apple Command Line Tools or Xcode. [KeyboardShortcuts](Vendor/KeyboardShortcuts/README.md) is bundled, so building from the source tree needs no dependency downloads. For separate settings, use `./script/build_and_run.sh --preview` in place of `make run`. Both commands launch the app with `--settings` to open General.

```sh
git clone https://github.com/linw-dev/OneclickAI.git &&
cd OneclickAI &&
git switch --detach v1.8.0 &&
make run
```

Or download the [source ZIP](https://github.com/linw-dev/OneclickAI/releases/download/v1.8.0/OneclickAI-1.8.0-source.zip) and [SHA-256 checksum](https://github.com/linw-dev/OneclickAI/releases/download/v1.8.0/OneclickAI-1.8.0-source.zip.sha256). [Verify the download](docs/CLI.md#get-the-source--获取源码), unzip it and run `make run` beside `Package.swift`. This opens `Build/OneclickAI.app` with a local ad-hoc signature.

</details>

### Menu bar shortcuts

**Click the sparkle for the fan. Right-click for the details panel.** Clicking the app icon in the center of the fan also opens details. Search lists Agents and workflows that pass local configuration checks. Test the connection separately.

- **Mouse**　Click a segment or drag from the sparkle and release over an action. Release in a gap or back on the sparkle to cancel. The middle segment opens setup if a provider is missing.
- **Keyboard**　Use left and right to choose a segment, then Return to run. Type, press **/** or **⌘F**, or choose **More** to search. Use up and down, then Return, or press a displayed **⌘number** shortcut. **Esc** returns to the fan and a second press closes it.
- **Stable positions**　Use the details panel to set an app’s preferred Agent. A one-off run leaves the layout unchanged. Choose HTTP workflows explicitly in the list. Opening the menu and searching never reads or sends selected text.
- **History and settings**　The clock opens History. A crossed-out eye means recording is paused. Right-click the sparkle to toggle history, inspect trends, change result handling or quit.

### Stay in your editor

<img align="right" src="docs/images/menu-empty.png" width="235" alt="The right-click details panel before provider setup, with history off.">

1. For **Translate** or **Polish**, [configure and enable a provider](#providers-and-workflows) and make sure the Agent can use it. An [HTTP workflow](docs/WORKFLOWS.md) uses its own URL and headers and needs no AI provider.
2. Select text in a supported app and right-click the menu bar sparkle to open the details panel. Check **App**, **After AI runs** and history before running anything. New installations default to **Preview only**. Upgrades keep your saved rules.
3. Run the current Agent with the main button, or click **…** to choose another Agent or a saved workflow. You can also assign a shortcut. A changed target, editor or selection can block write-back.

**No edit sent** means this attempt stopped before writing to the editor. **Last edit unconfirmed** means the change may already be there. Check the original before retrying, especially after **Append**.

In **General → Appearance & menu bar**, select **System**, **Light** or **Dark** to change the theme immediately. Changing the interface language takes effect after relaunch. Use **⌘K** to find a setting, app, Agent, model or workflow. Use **↑↓** to select, **Return** to open and **Esc** to dismiss. **⌘F** searches the current list.

<br clear="right">

### Smart docking and keyboard controls

Open **General → Result panel → Try a sample**. No permissions, provider or API key required. Copy updates the clipboard. The sample simulates follow-ups, Replace and Append.

<p align="center"><img src="docs/images/keyboard-sample.png" width="460" alt="The practice panel shows two sample answers and keyboard shortcuts for Copy, Append and Replace."></p>

- Smart docking picks an edge when the panel opens. Choose the nearest button per Agent or select a bottom bar or left column in **General → Result panel → Action layout**.
- Press **⌃⇧J** to focus a visible panel. Enable **Keyboard first** for automatic focus when a shortcut opens a preview. Hold **⌘** for hints.
- **⇧⌘C** copies the current result, **⌥⌘↩** replaces, and **⇧⌘↩** appends. You can change these shortcuts and the focus key. During generation you can copy the text received so far. Wait for completion or choose Stop before writing back.
- Use **Tab** or **⇧Tab** to choose an action and **Space** to run it. Browse other answers with **⌥↑ / ⌥↓** and press **Space** to adopt one.
- Press **/** to refine. Return submits the prompt and **Esc** hides it while retaining the draft. Press **Esc** again to leave the panel. Pinned panels stay open.

<details>
<summary>Customize the shortcuts</summary>

<p align="center"><img src="docs/images/result-settings.png" width="100%" alt="Result panel settings for keyboard focus, shortcuts and the local practice panel."></p>

</details>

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

<img align="right" src="docs/images/menu.png" width="196" alt="The right-click details panel with history enabled and seven days of sample activity.">

Right-click the menu bar sparkle and look for **History off** or **History on** at the top of the details panel. History is off on new installs. When enabled, it retains up to 100 successful cross-app Agent or workflow runs, including source and output. Search the entries and copy either the original text or the result. Pausing keeps earlier entries. Pausing or clearing also stops pending requests from adding records.

Large histories save in the background. Quit normally to finish pending writes. A force quit can lose recent additions.

Saved provider keys and workflow header values use Keychain. URLs, prompts, templates and enabled history live in preferences. Keep secrets out of them. Full-text variables can send more than your selection. Clipboard managers may retain temporary copies. [Data flow and permissions](PRIVACY.md) · [Report a vulnerability privately](SECURITY.md)

<br clear="right">

## Other tools

These tools run separately from the Mac app. You can use them without installing OneclickAI.

### Offline reviewer

**[Try the meeting](https://linw-dev.github.io/OneclickAI/#en/meeting)** · [Find a missing task](https://linw-dev.github.io/OneclickAI/#en/tasks) · **[Download the offline reviewer](https://github.com/linw-dev/OneclickAI/releases/download/v1.8.0/OneclickAI-1.8.0-offline.html)** · [SHA-256](https://github.com/linw-dev/OneclickAI/releases/download/v1.8.0/OneclickAI-1.8.0-offline.html.sha256)

The two web examples use fictional drafts. To compare your own texts, [verify the downloaded HTML](Portable/README.md#check-the-download--核对下载文件) and open it from disk in a desktop browser. Each input can be up to 128 KiB. The file makes no network requests and keeps no draft history. All edits start checked. Flags can miss changes, so review each edit. Downloads are unencrypted. Check that your work was saved before closing or reloading. [Guide and troubleshooting](Portable/README.md)

### Terminal and Swift

Use Swift 6 and Make on macOS or Linux. [CLI guide](docs/CLI.md) · [SwiftPM setup](docs/CLI.md#use-swift-package-manager--接入-swift-项目) · [Example source](Examples/OfflineDemo.swift)

<details>
<summary>Get the source and run the two-file example</summary>

Download the [v1.8.0 source ZIP](https://github.com/linw-dev/OneclickAI/releases/download/v1.8.0/OneclickAI-1.8.0-source.zip) and [SHA-256 checksum](https://github.com/linw-dev/OneclickAI/releases/download/v1.8.0/OneclickAI-1.8.0-source.zip.sha256). [Verify the ZIP](docs/CLI.md#get-the-source--获取源码), extract it and run these commands in the folder containing `Makefile`.

```sh
make cli &&
review_page='Build/review.html' &&
Build/bin/oneclick review --html "$review_page" --files Demo/original.txt Demo/revision.txt &&
printf 'Created %s\n' "$review_page"
```

Open the file only after you see `Created Build/review.html`. Choose a new output path for another run. The HTML contains both full drafts, including rejected edits, without encryption. Keep it private and do not share it. Reloading resets your choices. [File safety](docs/CLI.md#offline-review--离线审阅)

You can also export text, pipe in two drafts or clean up spacing. The first command refuses to overwrite an existing file. Check for partial output after an interruption.

```sh
Build/bin/oneclick review --keep-flagged --output Build/final.txt --files Demo/original.txt Demo/revision.txt
printf '%s' '["Send the draft at 15:00.","Share the draft at 16:00."]' | Build/bin/oneclick review --keep-flagged
printf '\n'
printf ' green   tea\ngreen tea\n茶\n' | Build/bin/oneclick clean-spacing unique-lines
printf 'green tea\n' | Build/bin/oneclick --check clean-spacing
```

</details>

## Measured on Apple Silicon

The [historical benchmarks](https://linw-dev.github.io/OneclickAI/benchmarks/#en) compare local tasks in v1.5.0 and v1.6.0, including the former workbench. They exclude network and model time and cannot predict response times in the current Mac app. [Raw data and reproduction steps](docs/PERFORMANCE.md)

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
