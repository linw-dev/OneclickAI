<p align="center"><img src="docs/images/app-icon.png" width="78" alt="OneclickAI icon"></p>
<h1 align="center">OneclickAI</h1>
<p align="center"><strong>Select text on your Mac. Run an AI action or call your own HTTP service.</strong></p>
<p align="center">
  <a href="https://github.com/linw-dev/OneclickAI/releases/download/v1.9.3/OneclickAI-1.9.3-macOS-universal-adhoc.dmg"><img src="docs/images/download-macos.svg" width="268" alt="Download OneclickAI for macOS (DMG)"></a><br>
  Apple Silicon and Intel · <strong>Not notarized</strong><br>
  <a href="#mac-app">First launch guide</a> · <a href="https://github.com/linw-dev/OneclickAI/releases/download/v1.9.3/OneclickAI-1.9.3-macOS-universal-adhoc.dmg.sha256">SHA-256</a>
</p>
<p align="center">
  <strong>English</strong> · <a href="README_ZH.md">简体中文</a> ·
  <a href="https://github.com/linw-dev/OneclickAI/releases/tag/v1.9.3">v1.9.3 preview</a> ·
  <a href="https://linw-dev.github.io/OneclickAI/#en"><strong>Try it in your browser</strong></a> ·
  <a href="PRIVACY.md">Privacy</a>
</p>

Select text in your editor and press **Control-Shift-Space** or click the sparkle in the menu bar. Choose **Translate**, **Polish**, **Explain code** or an HTTP workflow. Preview the result beside the original, copy it, replace the selection or append it below.

<p align="center"><img src="docs/images/palette.png" width="430" alt="The Action Palette shows AI actions and HTTP workflows with their destinations and output modes."> <img src="docs/images/bar-list.png" width="338" alt="Search actions directly from the Mac menu bar."></p>

**[Try a sample](https://linw-dev.github.io/OneclickAI/#en)** · [Set up an action](#stay-in-your-editor) · [Connect an HTTP service](#providers-and-workflows) · [Keyboard guide](docs/ACTIONS.md#english)

The browser demo uses fictional text and preset replies. It never reads your selection, contacts a model, changes your clipboard or writes to another app.

## Start here

### Mac app

**[Download for macOS v1.9.3](https://github.com/linw-dev/OneclickAI/releases/download/v1.9.3/OneclickAI-1.9.3-macOS-universal-adhoc.dmg)** · DMG · Apple Silicon and Intel · Targets macOS 13 and later. No compiler or Xcode needed.

**This preview is not notarized.** The app uses an ad hoc signature and has no Developer ID. Expect macOS to block the first launch.

**Using v1.9.0 or earlier?** Install this DMG manually once. Save your drafts, quit the old app and replace the copy in Applications. The DMG shares settings with the standard source build. Check [saved rules and history](PRIVACY.md#what-is-stored) before your first run.

**Installed the v1.9.2 DMG or later?** Save your drafts and update in the app. Open **Settings → General → Updates** or right-click the menu bar sparkle and choose **Check for Updates…**. On the second launch, Sparkle asks if you want automatic checks. If you opt in, Sparkle checks about once a day while OneclickAI is running. A dot beside the menu bar sparkle signals a new version. You choose when to download, install and restart. [How update checks work](PRIVACY.md#when-data-leaves-your-device)

- **v1.9.3** removes the fan menu. Click the sparkle to search for an action, or right-click for app details and trends. Dragging the icon no longer runs an action.
- **v1.9.0** opens a searchable action list on click. Find Agents and workflows together in **Actions**.
- **v1.7.0** removed the text workbench, its file and draft tools, Apple’s on-device model mode and the Service for importing selections. Start in your editor and use the menu bar. For two drafts, use the separate [offline reviewer](#offline-reviewer).
- **v1.7.1** removed **Selection tools** and its four local actions from the Mac app. The [CLI and Swift libraries](#terminal-and-swift) remain available separately.

**Install and open the app**

1. Check the source of the download and verify the file. Open the DMG and drag **OneclickAI** to **Applications**.
2. Eject the disk image and open **OneclickAI** from Applications. First launch opens **General**. To return, click the sparkle in the menu bar and choose the gear at the bottom of the list.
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

Save the [checksum](https://github.com/linw-dev/OneclickAI/releases/download/v1.9.3/OneclickAI-1.9.3-macOS-universal-adhoc.dmg.sha256) beside the DMG. Keep both filenames unchanged and run this command in that folder. Look for the filename followed by `OK`. If verification fails, do not open the file. A match confirms the file contents. Check the source separately.

```sh
shasum -a 256 -c OneclickAI-1.9.3-macOS-universal-adhoc.dmg.sha256
```

</details>

<details>
<summary><strong>Optional · Build from source</strong></summary>

Use Swift 6 and Make from recent Apple Command Line Tools or Xcode. [KeyboardShortcuts](Vendor/KeyboardShortcuts/README.md) is bundled. The default `make build` works offline and omits the updater. For separate settings, use `./script/build_and_run.sh --preview` in place of `make run`. Both commands launch the app with `--settings` to open General.

```sh
git clone https://github.com/linw-dev/OneclickAI.git &&
cd OneclickAI &&
git switch --detach v1.9.3 &&
make run
```

Or download the [source ZIP](https://github.com/linw-dev/OneclickAI/releases/download/v1.9.3/OneclickAI-1.9.3-source.zip) and [SHA-256 checksum](https://github.com/linw-dev/OneclickAI/releases/download/v1.9.3/OneclickAI-1.9.3-source.zip.sha256). [Verify the download](docs/CLI.md#get-the-source--获取源码), unzip it and run `make run` beside `Package.swift`. This opens `Build/OneclickAI.app` with a local ad-hoc signature.

</details>

### Menu bar shortcuts

| Gesture | What happens |
| --- | --- |
| **Control-Shift-Space** | Open the Action Palette. Search by name, then use ↑↓ and Return, or press **⌘1–9** for a visible numbered action. |
| **Click the sparkle** | Search the action list. Press **Esc** to clear a query or close an empty search. |
| **Right-click** | Check the current app, preferred Agent, shortcut, output rule and history. |
| **⌘T** in the palette or menu | Type or paste text. **⌘Return** runs the action. Manual input always opens a preview, skips history and cannot overwrite the editor. |
| **⌘I** in the palette | Replace the AI instruction just for this run and preview the result. |

Opening the palette or menu and searching leave the selection untouched. Running an action sends its input to the configured destination. If the default shortcut conflicts with an existing binding, change or clear it at the top of **Actions**.

### Stay in your editor

1. For AI actions, [connect a provider](#providers-and-workflows). For your own service, choose **Actions → New Action → HTTP Workflow**. HTTP workflows use their own URL and headers and need no AI provider.
2. In **Actions**, choose **When done** for each row. For example, preview translations, replace a rough draft with polished text or append a code explanation. A specific action setting takes precedence over the app rule, followed by the global default. New installations start with **Preview only**. Upgrades keep existing rules.
3. Select a sentence in a supported editor, press **Control-Shift-Space** and run the action. For a frequent action, click **Add** in its shortcut column to assign a key that skips the palette.

<p align="center"><img src="docs/images/action-library.png" width="100%" alt="Actions shows shortcuts, destinations and output choices for AI and HTTP actions."></p>

OneclickAI checks the original editor and selection before writing back. **No edit sent** means the attempt stopped before writing to the editor. **Last edit unconfirmed** means the change may already be there. Check the original before retrying, especially after **Append**.

**Find a setting** with **⌘K**. Search the current list with **⌘F**. In [General → Appearance & menu bar](docs/images/menu-settings.png), preview a click or right-click. Changing a trend setting opens a sample chart. Theme changes apply immediately. Relaunch to switch languages.

### Smart docking and keyboard controls

In [General → Result panel](docs/images/result-settings.png), switch between short, long and multiple responses. Click around the sample text to see where the buttons dock. Copy, Append and Replace inside this preview are simulations.

Open **General → Result panel → Try a sample**. No permissions, provider or API key required. Copy updates the clipboard. The sample simulates follow-ups, Replace and Append.

<p align="center"><img src="docs/images/keyboard-sample.png" width="460" alt="The practice panel shows two sample answers and keyboard shortcuts for Copy, Append and Replace."></p>

- Smart docking picks an edge when the panel opens. Choose the nearest button per Agent or select a bottom bar or left column in **General → Result panel → Action layout**.
- Press **⌃⇧J** to focus a visible panel. Enable **Keyboard first** for automatic focus when a shortcut opens a preview. Hold **⌘** for hints.
- **⇧⌘C** copies the current result, **⌥⌘↩** replaces, and **⇧⌘↩** appends. You can change these shortcuts and the focus key. During generation you can copy the text received so far. Wait for completion or choose Stop before writing back.
- Use **Tab** or **⇧Tab** to choose an action and **Space** to run it. Browse other answers with **⌥↑ / ⌥↓** and press **Space** to adopt one.
- Press **/** to refine. Return submits the prompt and **Esc** hides it while retaining the draft. Press **Esc** again to leave the panel. Pinned panels stay open.

### Where does my text go?

**Apps** groups app-specific rules separately from apps that inherit all defaults. Use **⌘F** to find an app or action. Compare shortcuts, behavior without a selection and default output. An explicit choice stays fixed even if it matches today’s global default. An action’s own output setting takes priority.

<p align="center"><img src="docs/images/action-applications.png" width="100%" alt="App rules showing shortcuts, disabled global actions, selection behavior and default output."></p>

The list starts empty. Global shortcuts still work. Choose **Add app** or click a listed app to edit it. Open **Request path** to check the preferred Agent’s provider order or parallel requests. Press **⌥⌘P** to switch between the path and editor, or **⌘[** to return to the list.

Choose **Try it** or press **⌘R** in the app editor to use the built-in sample. The simulation leaves your selection, clipboard and editor alone and sends no requests. Rule changes save immediately.

Right-click an app to remove its settings. **Apps → More → Clear all app rules** asks before removing the list and all app-specific rules and shortcuts. Global settings, Agents and workflows stay in place.

### Providers and workflows

<details>
<summary><strong>Configure a provider, restrict an Agent or set up shortcuts</strong></summary>

<img src="docs/images/action-services.png" width="100%" alt="Providers grouped by enabled status, with each model and switch shown beside the provider and drag handles for priority">

1. In **Providers**, press **⌘F** to find a name or model. Open its row and check the Base URL and model ID. For authenticated services use **Save to Keychain**. All 33 editable presets start disabled.
2. **Find models** sends one GET to the same origin using any saved credentials, without your draft. The picker omits conflicting Unicode spellings. You can enter the exact model ID manually. **Test connection** sends a fixed `ping` once and may be billable.
3. Enable the provider in its row or in the editor. Press **⌘[** to go back. Clear the search and drag a handle to change priority. **Enabled** makes a provider eligible for requests. Test results are separate and last until you leave Providers. New Agents include all enabled providers by default.
4. To limit where text goes, open **Actions** and click an AI action’s name. Under **Providers and parameter overrides**, choose **Only this provider** for the intended provider. If only one is enabled, its controls appear directly. Newly enabled providers stay out until you add them. Check the routing before using a shortcut.

**For text translation with OpenAI**, set Base URL to `https://api.openai.com/v1` and Model to `gpt-5.4-mini`. `gpt-transcribe` requires audio input. For a 404, check the model ID, Chat Completions support and project access.

**After upgrading**, use **Add Provider** to add individual presets without resetting your settings. Existing proxy configurations remain as custom compatible APIs. Choose the region matching your key. Replace the workspace ID for Qwen or the resource name for Azure. Enter your Azure deployment name or loaded LM Studio model ID in Model.

The client speaks OpenAI-compatible Chat Completions. Presets include Ollama, vLLM, LM Studio, OpenAI, Azure OpenAI, Claude, Gemini, DeepSeek, OpenRouter, Groq, Qwen, Baidu Qianfan, Tencent Hunyuan and others. Check the actual URL, model, protocol and capabilities of your service. Some require a gateway. Transient errors can trigger up to two retries per provider. Compatibility attempts after HTTP 400 can send the input again.

Open an AI action to edit its prompt or provider overrides. To share the instructions, use **… → Export Action Template**. Check for private text before sharing the JSON. [What templates include](docs/ACTIONS.md#english)
</details>

In **General → Processing**, turn on **Compare providers in parallel** to compare replies in **Preview only** mode. Set the concurrency limit between 2 and 4. OneclickAI queues the remaining eligible configurations and shows the first successful reply. Multiple providers can receive the same input. With this switch off or automatic write-back on, it tries providers in priority order. A follow-up includes the original input, current result and new instruction.

**Call your own service.** In **Actions → New Action → HTTP Workflow**, enter a trusted HTTPS URL. New workflows send the raw selection as JSON by default. Paste a sample response to map fields locally. This preview sends no request.

For example, select `DEV-2048` and have your issue tracker return a title and a link. Choose `data.title` to display the title and `data.url` to insert the link. **Replace**, **Append** and automatic copy use the write-back field. The panel’s **Copy** button copies the visible text.

<details>
<summary>Preview the HTTP wizard and workflow settings</summary>

<p align="center"><img src="docs/images/http-action.png" width="530" alt="An example JSON response with separate display and write-back paths."></p>

Open a saved workflow to edit headers, the request template and response mapping. A live run sends the configured request to your URL and can change data on the server. [Check the request offline first](docs/WORKFLOWS.md).

<img src="docs/images/action-workflows.png" width="100%" alt="Workflow settings show the endpoint, method, body format and response format.">

</details>

## History and privacy

<img align="right" src="docs/images/bar-history.png" width="196" alt="The right-click details panel with history enabled and seven days of sample activity.">

Right-click the menu bar sparkle and look for **History off** or **History on** at the top of the details panel. History is off on new installs. Manual input always skips history. When enabled, it retains up to 100 successful cross-app Agent or workflow runs, including source and output. Search the entries and copy either the original text or the result. Pausing keeps earlier entries. Pausing or clearing also stops pending requests from adding records.

Large histories save in the background. Quit normally to finish pending writes. A force quit can lose recent additions.

Saved provider keys and workflow header values use Keychain. URLs, prompts, templates and enabled history live in preferences. Keep secrets out of them. Full-text variables can send more than your selection. Clipboard managers may retain temporary copies. [Data flow and permissions](PRIVACY.md) · [Report a vulnerability privately](SECURITY.md)

<br clear="right">

## Other tools

These tools run separately from the Mac app. You can use them without installing OneclickAI.

### Offline reviewer

**[Try the meeting](https://linw-dev.github.io/OneclickAI/#en/meeting)** · [Find a missing task](https://linw-dev.github.io/OneclickAI/#en/tasks) · **[Download the offline reviewer](https://github.com/linw-dev/OneclickAI/releases/download/v1.9.3/OneclickAI-1.9.3-offline.html)** · [SHA-256](https://github.com/linw-dev/OneclickAI/releases/download/v1.9.3/OneclickAI-1.9.3-offline.html.sha256)

The two web examples use fictional drafts. To compare your own texts, [verify the downloaded HTML](Portable/README.md#check-the-download--核对下载文件) and open it from disk in a desktop browser. Each input can be up to 128 KiB. The file makes no network requests and keeps no draft history. All edits start checked. Flags can miss changes, so review each edit. Downloads are unencrypted. Check that your work was saved before closing or reloading. [Guide and troubleshooting](Portable/README.md)

### Terminal and Swift

Use Swift 6 and Make on macOS or Linux. [CLI guide](docs/CLI.md) · [SwiftPM setup](docs/CLI.md#use-swift-package-manager--接入-swift-项目) · [Example source](Examples/OfflineDemo.swift)

<details>
<summary>Get the source and run the two-file example</summary>

Download the [v1.9.3 source ZIP](https://github.com/linw-dev/OneclickAI/releases/download/v1.9.3/OneclickAI-1.9.3-source.zip) and [SHA-256 checksum](https://github.com/linw-dev/OneclickAI/releases/download/v1.9.3/OneclickAI-1.9.3-source.zip.sha256). [Verify the ZIP](docs/CLI.md#get-the-source--获取源码), extract it and run these commands in the folder containing `Makefile`.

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

To build for both arm64 and x86_64, run `make universal` with a Mac SDK that supports both. The DMG release uses [`make update-release`](docs/RELEASE_CHECKLIST.md) to include [Sparkle 2.11.2](ACKNOWLEDGEMENTS.md).

Images show real views rendered with fictional data and illustrative model replies. [Contributing](CONTRIBUTING.md) · [Report a bug or propose a feature](https://github.com/linw-dev/OneclickAI/issues/new/choose) · [Changes](CHANGELOG.md) · [Release checks](docs/RELEASE_CHECKLIST.md) · [Acknowledgements](ACKNOWLEDGEMENTS.md) · [Third-party licenses](Sources/OneclickAI/Resources/ThirdPartyNotices.txt) · [MIT](LICENSE)
