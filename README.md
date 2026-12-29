<p align="center"><img src="docs/images/app-icon.png" width="78" alt="OneclickAI icon"></p>
<h1 align="center">OneclickAI</h1>
<p align="center"><strong>Compare drafts offline. Keep the new wording and the right details.</strong></p>
<p align="center">
  <a href="https://github.com/linw-dev/OneclickAI/releases/download/v1.6.3/OneclickAI-1.6.3-macOS-universal-adhoc.dmg"><img src="docs/images/download-macos.svg" width="268" alt="Download OneclickAI for macOS (DMG)"></a><br>
  Apple Silicon and Intel · <strong>Not notarized</strong><br>
  <a href="#mac-app">First launch guide</a> · <a href="https://github.com/linw-dev/OneclickAI/releases/download/v1.6.3/OneclickAI-1.6.3-macOS-universal-adhoc.dmg.sha256">SHA-256</a>
</p>
<p align="center">
  <strong>English</strong> · <a href="README_ZH.md">简体中文</a> ·
  <a href="https://github.com/linw-dev/OneclickAI/releases/tag/v1.6.3">v1.6.3 preview</a> ·
  <a href="#offline-reviewer">Offline HTML</a> · <a href="#terminal-and-swift">CLI &amp; Swift</a> ·
  <a href="https://linw-dev.github.io/OneclickAI/benchmarks/#en">Benchmarks</a> · <a href="PRIVACY.md">Privacy</a>
</p>

A rewrite changes “send” to “share” and moves your meeting from **15:00** to **16:00**. Uncheck the time change. The invitation now says “share” and the meeting still starts at **15:00**.

**[Try the meeting](https://linw-dev.github.io/OneclickAI/#en)** · [Find a missing task](https://linw-dev.github.io/OneclickAI/#en/tasks) · **[Download the offline reviewer](https://github.com/linw-dev/OneclickAI/releases/download/v1.6.3/OneclickAI-1.6.3-offline.html)** · [SHA-256](https://github.com/linw-dev/OneclickAI/releases/download/v1.6.3/OneclickAI-1.6.3-offline.html.sha256)

The live demo uses fictional text. To compare **your own drafts**, open the downloaded HTML on your computer. It runs the same Swift comparison engine as the Mac app, compiled to WebAssembly. No installation, account, server, model or API key required.

<picture>
  <source media="(prefers-color-scheme: dark)" srcset="docs/images/review-dark.png">
  <img src="docs/images/review.png" width="100%" alt="The Mac app accepts two wording changes. The proposed 16:00 is crossed out and the reviewed text still says 15:00.">
</picture>

## Start here

### Offline reviewer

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

### Mac app

**[Download for macOS v1.6.3](https://github.com/linw-dev/OneclickAI/releases/download/v1.6.3/OneclickAI-1.6.3-macOS-universal-adhoc.dmg)** · 7.1 MB DMG · Apple Silicon and Intel · Targets macOS 13 and later. No compiler or Xcode needed.

**Did v1.6.2 quit before showing a window?** Install v1.6.3 over the old copy. It addresses a startup crash reported on Apple Silicon with macOS 27.2.1. You can open the workbench without granting Accessibility access.

**This preview is not notarized.** The app uses an ad hoc signature and has no Developer ID. Expect macOS to block the first launch. Upgrading? Save your drafts, quit OneclickAI and read the [migration notes](PRIVACY.md#what-is-stored). The app shares settings with the standard source build.

1. Check the source of the download and verify the file. Open the DMG and drag **OneclickAI** to **Applications**.
2. Eject the disk image and open **OneclickAI** from Applications. If no window appears, open the workbench from the OneclickAI menu bar icon.
3. If macOS only says it cannot verify the developer or check for malicious software, dismiss the alert. If you trust this copy and your Mac allows it, go to **System Settings → Privacy & Security**, find OneclickAI and choose **Open Anyway**. Follow the confirmation prompt. [Apple’s guidance](https://support.apple.com/en-us/102445)

Stop if macOS reports damage, malware or a risk of harm, or if device policy blocks the app. Keep Gatekeeper enabled. You can also use the [offline reviewer](#offline-reviewer).

**Accessibility is optional.** The first time you open OneclickAI without access, a guide appears over the workbench. Choose **Skip for now** or press **Esc** to compare drafts and use local tools immediately. You can enable access later in **General → Permissions & status**.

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

**Switch on but access still off?** After an ad hoc update, macOS may retain a [permission entry for an older copy](https://developer.apple.com/documentation/technotes/tn3127-inside-code-signing-requirements). Save your drafts, quit from the menu bar and reopen OneclickAI from Applications. If necessary, quit again, eject the installer and remove only **OneclickAI** from the Accessibility list with **−**. Click **+**, press **⇧⌘G**, enter `/Applications/OneclickAI.app` and enable that copy. Reopen the app and check **General → Permissions & status**.

Confirm access in macOS. OneclickAI checks again when you return. You can also click **Check again**. Local tools work without access. Input Monitoring is only relevant for shortcuts that use Fn alone.

</details>

<details>
<summary><strong>Verify the DMG with SHA-256</strong></summary>

Save the [checksum](https://github.com/linw-dev/OneclickAI/releases/download/v1.6.3/OneclickAI-1.6.3-macOS-universal-adhoc.dmg.sha256) beside the DMG. Keep both filenames unchanged and run this command in that folder. Look for the filename followed by `OK`. If verification fails, do not open the file. A match confirms the file contents. Check the source separately.

```sh
shasum -a 256 -c OneclickAI-1.6.3-macOS-universal-adhoc.dmg.sha256
```

The v1.6.3 DMG has SHA-256 `4eaa0e02adf57d6fb788f68e860264dac3ae85ad96f8a693d237491ac6fcb300`.

</details>

<details>
<summary><strong>Optional · Build from source</strong></summary>

Use Swift 6 and Make from recent Apple Command Line Tools or Xcode. [KeyboardShortcuts](Vendor/KeyboardShortcuts/README.md) is bundled, so building from the source tree needs no dependency downloads. For separate settings, use `./script/build_and_run.sh --preview` in place of `make run`.

```sh
git clone https://github.com/linw-dev/OneclickAI.git &&
cd OneclickAI &&
git switch --detach v1.6.3 &&
make run
```

Or download the [source ZIP](https://github.com/linw-dev/OneclickAI/releases/download/v1.6.3/OneclickAI-1.6.3-source.zip) and [SHA-256 checksum](https://github.com/linw-dev/OneclickAI/releases/download/v1.6.3/OneclickAI-1.6.3-source.zip.sha256). [Verify the download](docs/CLI.md#get-the-source--获取源码), unzip it and run `make run` beside `Package.swift`. This opens `Build/OneclickAI.app` with a local ad-hoc signature.

</details>

#### Try the meeting example

Use the menu bar to compare AI replies, [clean up a PDF paste](#clean-up-pasted-text) or send a selection to a [workflow](docs/WORKFLOWS.md). The workbench’s **Compare** and **Tools** run locally without a provider, Accessibility permission or history.

1. Choose **Compare** in the workbench or press **⌘2**. A fresh workbench shows two versions of the same invitation. If you see your own text, save it before choosing **Load sample** and confirming the replacement.
2. Press **⇧⌘D** to review. Uncheck the time change or choose **1 flagged → Keep original for flagged edits**.
3. Press **⇧⌘E** to edit a separate copy. In the right pane, press **⌘↓** to go to the end, then Return. Type “Please bring your latest sketches.” Switch the left pane between Original and Revision to check your work.
4. Press **⌘S** to save your edited text as a new UTF-8 file. Choose a private folder and a new name. Use **⇧⌘C** to copy the full text or **⌥⌘↩** to use it in Tools. If there’s already text in Tools, the button reads **Replace workbench input**. Press **⌥⌘Z** immediately afterward to restore it.

<details>
<summary><strong>Can I check the edits again without losing what I typed?</strong></summary>

<picture>
  <source media="(prefers-color-scheme: dark)" srcset="docs/images/final-dark.png">
  <img src="docs/images/final.png" width="100%" alt="The revision on the left says 16:00. The editable copy on the right keeps 15:00 and adds a sentence about bringing sketches.">
</picture>

Press **Esc** to return to the review. Your hand edits stay in this review until you close it. Press **⇧⌘E** to resume. If you changed a checkbox, restore the earlier choices to continue or discard your edits to start from the current preview.

**⌘S and ⇧⌘C use the current view.** In review they save or copy the checked preview. To keep your hand edits, return to the editor and save before closing the review. Saved copies remain on disk as unencrypted text. A file over 128 KiB saves in full. Split it before comparing it again.

In review, **⌘Z** undoes a choice. In the editor, it undoes typing. After you resume, you can undo or redo the edits saved at **Esc** as one step. Edits you’d already undone are left out.

**Closed the review?** Choose **Resume review** or press **⇧⌘D** to return to the same edit, choices and undo history. **Accept all** resets the checkboxes and **⌘Z** restores them. Editing or reimporting a draft, running again, switching modes or closing the workbench clears that progress.

Switching modes keeps both drafts. Comparing a result from the floating panel or History replaces them. Press **⌥⌘Z** immediately in Compare to restore the previous pair. Closing the workbench window clears the drafts. The files you opened stay unchanged.
</details>

<details>
<summary><strong>Open two files or review with the keyboard</strong></summary>

<picture>
  <source media="(prefers-color-scheme: dark)" srcset="docs/images/drafts-dark.png">
  <img src="docs/images/drafts.png" width="100%" alt="Original and revision have independent editors, Paste buttons, byte counts and Open file controls.">
</picture>

Paste text or open a nonempty UTF-8 file on each side. Opening a file preserves its byte order mark and line endings and leaves the source untouched. A cloud file provider may download the file. The Mac app treats files with a NUL byte as binary and won’t open them, even if you saved the NUL in a text copy.

Opening files and starting a review each have a limit of **128 KiB per side**. Split longer drafts into sections. You can choose up to **256 changes** independently.

**What does a flag mean?** Local rules highlight some changes to values, times and HTTP(S) links. The digits can stay the same, as in [20°C becoming 20°F](https://linw-dev.github.io/OneclickAI/#en/units) or `9 AM` becoming `9 PM`. The menu shows the total number of flagged edits. After you keep some originals, the bulk action shows how many are left.

Flags can miss changes. Press **⌘I** to inspect a whole edit. Keeping the original can also restore nearby words or adjacent table cells. To keep only part of a group, press **⇧⌘E** and adjust the copy.

**Did a task disappear?** Try [reordering three tasks](https://linw-dev.github.io/OneclickAI/#en/tasks) and uncheck 09:00. Lights now appears twice and Seating is missing. In the app you can jump between the affected edits without changing a choice. Detection works on some short lists and schedules with unchanged labels and unique tasks. Read through the result before copying. [Limits and Swift example](docs/CLI.md#check-moved-tasks--核对调序任务)

<picture>
  <source media="(prefers-color-scheme: dark)" srcset="docs/images/tasks-dark.png">
  <img src="docs/images/tasks.png" width="100%" alt="With 09:00 unchanged, the preview shows Lights at both 09:00 and 10:00. The selected 11:00 edit shows where Seating moved.">
</picture>

| In the workbench | Action |
| --- | --- |
| **⌘1** / **⌘2** / **⌘,** | Workbench in its current mode / Compare drafts / Settings |
| **⌘O** / **⇧⌘O** | Open the original / revision in Compare |
| **⌥⌘←** / **⌥⌘→** | In Compare, focus the original / revision |
| **⌥⌘Z** | Restore the previous draft command when Undo is available |
| **⇧⌘D** | Review two different drafts or a completed result that differs from its input |
| **⌥⌘↑** / **⌥⌘↓** | Previous / next edit |
| **⌘K** / **⌘I** | Toggle the selected edit / show it in full |
| **⌥⌘J** / **⌥⌘L** / **⌥⌘B** | Next missing or repeated task / its proposed location / back |
| **⌘S** | Save a new copy of the checked preview or edited text |
| **⇧⌘E** / **Esc** | Edit or resume final text / return to review |
| **⌘Z** / **⇧⌘Z** | Undo / redo a review decision or a native edit |
| **⇧⌘C** / **⌥⌘↩** | In review or the final editor, copy the current text / use it as input |

When you return to an unchanged draft, the editor restores your selection and brings the reading position back into view. Switching in or out of Compare recreates the editors and clears their native undo histories. **⌥⌘Z** still restores the last eligible draft operation.

After repeated whole-document replacements of drafts at least 128 KiB each, the app can limit native undo depth to manage memory. It keeps at least eight groups when the estimate passes 16 MiB. Ordinary typing does not trigger this limit.
</details>

<details>
<summary><strong>Find the app, change languages or try separate settings</strong></summary>

<img align="right" src="docs/images/menu-empty.png" width="235" alt="Menu with history off and local tools available before setting up a provider.">

Look for the sparkle in the Mac menu bar. **Compare drafts** opens the workbench without reading a selection. The four local tools open here if OneclickAI lacks Accessibility access or the menu cannot identify an external app. If your editor does not support selection access, open the workbench and paste the text.

Choose English or Simplified Chinese in **General → Appearance & menu bar → Interface language**, then relaunch. Press **⌘F** in a searchable settings list.

Run `./script/build_and_run.sh --preview` for a separate app identity and preferences. Rerunning it restarts that preview, so save your drafts first. Paste into the preview window directly. The preview doesn’t register the macOS Service. Use `make run` to try the Service.

<br clear="right">
</details>

### Terminal and Swift

You'll need Swift 6 and Make on macOS or Linux. Download the [v1.6.3 source ZIP](https://github.com/linw-dev/OneclickAI/releases/download/v1.6.3/OneclickAI-1.6.3-source.zip) and [SHA-256 checksum](https://github.com/linw-dev/OneclickAI/releases/download/v1.6.3/OneclickAI-1.6.3-source.zip.sha256) if you don't have a checkout. [Check the ZIP](docs/CLI.md#get-the-source--获取源码) before extracting it, then open a terminal in the folder containing `Makefile`. Try the [original](Demo/original.txt) and [revision](Demo/revision.txt) first.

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

Select the second `"tea"` in `["tea","tea"]` and click **Use as input** on the formatted result. The same occurrence stays selected. Press **⌥⌘Z** to restore the previous text and selection.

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

Select text in another app and choose a menu bar action. Cross-app reading and write-back use Accessibility. Local tools show a preview. New installations show a preview for Agents and workflows too. After upgrading, check **App**, **After AI runs** and history in the menu bar. Previously saved settings still apply. Choose **Compare** on a completed floating result to open the original selection and proposed replacement side by side. Comparing leaves the editor untouched. You can also copy, append or replace from the panel. A changed destination, editor or selection can block the action.

**No edit sent** means this attempt stopped before writing to the editor. **Last edit unconfirmed** means the change may already be there. Check the original before retrying, especially after **Append**.

For a workflow with two fields, **Copy** uses the visible tab. **Compare write-back**, **Append** and **Replace** use the mapped write-back text. [See both fields](docs/WORKFLOWS.md)

<p align="center"><img src="docs/images/comparison.png" width="566" alt="Two sample translations in a floating panel, with controls to switch the chosen result, revise, copy, append or replace"></p>

In **General → Processing**, turn on **Compare providers in parallel** to compare replies in **Preview only** mode. Set the concurrency limit between 2 and 4. OneclickAI queues the remaining eligible configurations and shows the first successful reply. Multiple providers can receive the same input. With this switch off or automatic write-back on, it tries providers in priority order. A follow-up includes the original input, current result and new instruction.

<details>
<summary><strong>Configure a provider, restrict an Agent or set up shortcuts</strong></summary>

<img src="docs/images/provider.png" width="100%" alt="Provider settings show the URL, model search, Keychain control, connection test and HTTP warning">

1. In **Providers**, check the Base URL and model ID. For authenticated services use **Save to Keychain**. All 33 editable presets start disabled.
2. **Find models** sends one GET to the same origin using any saved credentials, without your draft. The picker omits conflicting Unicode spellings. You can enter the exact model ID manually. **Test connection** sends a fixed `ping` once and may be billable.
3. Turn on **Enable this provider**. New Agents include all enabled providers by default.
4. To limit where text goes, open **Agent** and select the Agent. Under **Providers and parameter overrides**, select the provider and click **Only this provider**. Newly enabled providers stay out until you add them. Check the routing before using a shortcut.

**For text translation with OpenAI**, set Base URL to `https://api.openai.com/v1` and Model to `gpt-5.4-mini`. `gpt-transcribe` requires audio input. For a 404, check the model ID, Chat Completions support and project access.

**After upgrading**, use **Add Provider** to add individual presets without resetting your settings. Existing proxy configurations remain as custom compatible APIs. Choose the region matching your key. Replace the workspace ID for Qwen or the resource name for Azure. Enter your Azure deployment name or loaded LM Studio model ID in Model.

The client speaks OpenAI-compatible Chat Completions. Presets include Ollama, vLLM, LM Studio, OpenAI, Azure OpenAI, Claude, Gemini, DeepSeek, OpenRouter, Groq, Qwen, Baidu Qianfan, Tencent Hunyuan and others. Check the actual URL, model, protocol and capabilities of your service. Some require a gateway. Transient errors can trigger up to two retries per provider. Compatibility attempts after HTTP 400 can send the input again.

Edit prompts, provider overrides, shortcuts and per-app completion actions. Single-Fn rules may require Input Monitoring. The menu works without any global shortcuts.
</details>

## History and privacy

<img align="right" src="docs/images/menu.png" width="196" alt="Menu bar actions with optional history enabled and sample activity.">

History is off on new installs. When enabled, it retains up to 100 successful cross-app Agent or workflow runs, including source and output. Search entries or compare a saved result with its source. Pausing keeps earlier entries. Pausing or clearing also stops pending requests from adding records.

Large histories save in the background. Quit normally to finish pending writes. A force quit can lose recent additions.

Saved provider keys and workflow header values use Keychain. URLs, prompts, templates and enabled history live in preferences. Keep secrets out of them. Full-text variables can send more than your selection. Clipboard managers may retain temporary copies. [Data flow and permissions](PRIVACY.md) · [Report a vulnerability privately](SECURITY.md)

<br clear="right">

## Measured on Apple Silicon

| Local task | v1.5.0 (ms) | v1.6.0 (ms) | Old / new |
| --- | ---: | ---: | ---: |
| Compare a long link with Chinese at the start of its path | 16.118 | 2.202 | 7.37× |
| Same drafts through a CLI pipe, keeping the original link | 20.595 | 6.483 | 3.17× |
| Short link through a CLI pipe | 2.824 | 2.797 | 1.01× |
| Compare a price and percentage as separate choices in v1.6.0 | 0.00796 | 0.01313 | 0.62× |
| Keep 45,000 list items with mixed digits in Swift | 7.781 | 5.481 | 1.41× |
| Decode 16,384 events with two previous previews held | 102.70 | 36.35 | 2.83× |
| Edit near the start of 256 KiB of JSON and lay out the result | 429.53 | 363.59 | 1.18× |

The **7.37×** comparison uses a 120,045-byte stress case with 讲义 near the start of a long URL. Including CLI startup and I/O, the ratio was **3.17×**. Both short-link commands took about 2.8 ms. Splitting a price and percentage into two choices cost about 5 µs. In the streaming test the process peak rose from 16.4 to 17.1 MiB.

One Apple M6 Mac, synthetic inputs. Timings exclude network, model and drawing time. The last row includes the usual 80 ms wait and compares medians of 18 samples per version. The other rows show medians from five paired rounds of 21 trials, including the median of the five ratios. [Explore all 208 measurements](https://linw-dev.github.io/OneclickAI/benchmarks/#en) · [Raw data and reproduction steps](docs/PERFORMANCE.md)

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
