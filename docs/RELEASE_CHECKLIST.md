# Release checklist · 发布前检查

v1.6.3 is a pre-release with a standalone offline reviewer, a source ZIP and an unnotarized Mac DMG. Each download has a SHA-256 file. The hosted demo accepts only preset actions on fictional text. The [verification workflow](../.github/workflows/verify.yml) has read-only repository permissions. It never publishes artifacts or creates tags.

## Review the candidate · 核对候选版本

- [ ] Check the diff against the previous tag, including generated assets, the staged file list and author addresses. Exclude editor state, credentials, paths, live requests and personal screenshots.
- [ ] Match `VERSION`, the CLI version, both READMEs and the changelog with the intended tag. For v1.6.3, verify `CFBundleShortVersionString` is `1.6.3` and `CFBundleVersion` is `163`. Review the MIT license, [Mac dependencies](../Sources/OneclickAI/Resources/ThirdPartyNotices.txt), [WebAssembly runtime notices](../Portable/NOTICE.txt) and [private reporting link](../SECURITY.md).
- [ ] Use a full checkout for [performance comparisons](PERFORMANCE.md). Record fixture size, hardware, OS, toolchain, baseline, edits or preview counts and exact output checks. Distinguish the full JSON diagnosis from locating an already known error. Separate local decoding from end-to-end latency.
- [ ] Render both languages with `make screenshots`. Inspect `.build/screenshots/en` and `.build/screenshots/zh-Hans`. `make screenshots-review` reruns just the private WebKit example with the staged CLI. Use the unchanged fictional files in `Demo`. Copy only reviewed synthetic images, then check the [English](images/social-preview.png) and [Chinese](images/zh/social-preview.png) share cards. Public PNGs must use sRGB with no private metadata.
- [ ] On macOS, check that `make verify` passes in both Debug and Release, including localization under the SwiftPM test runner. Use `make test-release` for a Release-only rerun.
- [ ] Review [every listed file](../Scripts/source-files.txt) and commit the final files locally. In a trusted checkout, `make verify-source` **rebuilds the ZIP and checksum** in a temporary directory and compares the pair with **HEAD** before replacing the previous files. To check an existing pair in `Build` without overwriting it, use `python3 Scripts/verify_source.py`. Inspect untracked files separately.

```sh
git status --short --untracked-files=all
git diff v1.6.2 --check
make verify integration check-replays check-package verify-source test-portable
./script/build_and_run.sh --verify
make universal
make benchmark-text benchmark-stream benchmark
python3 Scripts/benchmark_workbench.py --baseline v1.6.0 --extended --rounds 5 > Build/measurements.csv
python3 Scripts/benchmark_workbench.py --summary Build/measurements.csv
old="$(mktemp -d)"
git archive v1.6.0 | tar -x -C "$old"
make -C "$old" cli
python3 Scripts/benchmark_workbench.py --baseline v1.6.0 --cli "$old/Build/bin/oneclick" Build/bin/oneclick --rounds 5 > Build/pipes.csv
python3 Scripts/benchmark_workbench.py --summary Build/pipes.csv
python3 Scripts/benchmark_workbench.py --baseline v1.6.0 --cli-file "$old/Build/bin/oneclick" Build/bin/oneclick --rounds 5 > Build/files.csv
python3 Scripts/benchmark_workbench.py --summary Build/files.csv
python3 Scripts/benchmark_workbench.py --baseline v1.6.0 --stream --rounds 5 > Build/stream.csv
python3 Scripts/benchmark_workbench.py --summary Build/stream.csv
python3 Scripts/benchmark_draft.py --baseline v1.6.0 > Build/draft.csv
python3 Scripts/benchmark_draft.py --summary Build/draft.csv
python3 Scripts/benchmark_draft.py --baseline v1.6.0 --preview > Build/preview.csv
python3 Scripts/benchmark_draft.py --summary Build/preview.csv
swift run --package-path Examples OfflineDemo
```

On Linux run `make test check-cli check-replays check-package verify-source test-portable`. On a Mac, the optional `make device-check` reports system availability. On an eligible Mac it also runs one synthetic prompt locally. A successful availability check can report an unsupported device. The [example](../Examples/OfflineDemo.swift) uses **both** public products and ends with `Share the draft at 15:00.`.

For an extended offline run, use `make exercise-text EXERCISE_SECONDS=43260` and `make exercise-review EXERCISE_SECONDS=43260` in separate terminals. Record the revision, elapsed time and final `PASS` for each. Report the actual snapshot tested when the candidate changes.

## Build and check the offline reviewer · 构建与核验单文件离线版

Follow the [build instructions](../Portable/README.md#build-the-reviewer--构建离线版) for the Swift.org compiler and matching Wasm SDK. Check the toolchain versions and hashes. A change to the engine, currency list or toolchain can change the Wasm bytes. Review those changes and the license notices before updating [the pin](../Portable/engine.sha256). Never take a new pin from an unverified download.

```sh
make portable
reviewer="OneclickAI-$(cat VERSION)-offline.html"
repeat="$(mktemp -d)"
cp "Build/Portable/$reviewer" "Build/Portable/$reviewer.sha256" "$repeat/"
make portable
cmp "$repeat/$reviewer" "Build/Portable/$reviewer"
cmp "$repeat/$reviewer.sha256" "Build/Portable/$reviewer.sha256"
make check-portable PORTABLE_CASES=50000
make screenshots-portable
```

- [ ] Compare the results with native Swift. Record the page and module hashes, seed, distinct pair count, rejected inputs and any mismatch IDs. Include a current desktop browser in each engine family available to you. Note the exact versions and which tests used an offscreen web view.
- [ ] With a local file and the network disabled, load the [bilingual sample](../Portable/README.md#one-minute-with-the-sample--一分钟试用). Keep the two original times and temperatures. Save both the checked text and the separately edited copy. Read the actual bytes, including the final newline. Close and reopen the original HTML. The inputs should be empty.
- [ ] After typing in the final copy, press Esc, accept all changes and choose **Check edits**. Decline an earlier download and verify that both versions remain. Save the earlier copy, go back and save the selections. Compare both files, including task warnings, empty edits and the two filenames. Restore the earlier choices and undo the restoration.
- [ ] Verify one comparison per worker with new pairs, cancellation, a rejected program transfer and a bad report. Before a comparison starts, only the embedded program can go to a worker. Switching tabs and clearing the inputs should release the idle worker and the page’s reference to the compiled program.
- [ ] Try a file with a BOM, uniform CRLF and a trailing blank line, then a file with mixed endings, a 128 KiB file and an oversized one. Test incomplete UTF-8 and an input method mid-composition. Confirm an earlier review survives a failed replacement. Check that editing a fresh copy never changes the inputs.
- [ ] Check **Help**, license text, keyboard navigation, dark mode, large text and narrow windows. Verify that an embedded or hosted copy offers no draft editor. Keep any CLI-generated review private. It embeds two complete drafts.

使用同版本的 Swift 编译器与 Wasm SDK 连续构建两次，对比页面和校验值。将原生结果与嵌入的引擎逐项核对，用虚构样例检查文件、换行、切换语言、撤销、下载与关闭。记录实测平台、浏览器和未测项目。比较新稿时应新建线程和实例，只复用编译后的程序。

## Try the workbench · 试用工作台

Run the launch check in a Mac desktop session. It starts and stops a temporary menu bar process with a fresh app identity. Use `./script/build_and_run.sh --preview` for interactive checks. This separate preview keeps its own settings and restarts when you rerun the command. Save any drafts first.

- [ ] On an Apple Silicon Mac running macOS 27.2.1, check a fresh launch and an upgrade from v1.6.2. Verify the process stays running without Accessibility access and that the workbench opens from the menu bar. Repeat on macOS 27.3 or later. Record the actual OS versions tested.
- [ ] With fresh settings and no Accessibility access, expect the optional guide in front of the workbench. Confirm there is no system request or Input Monitoring card. Try **Skip for now**, Esc and the close button on separate runs. Check that the workbench remains usable and the welcome guide does not repeat on relaunch. Already authorized users should see the workbench directly. Check for a blank Settings window behind the workbench or on a menu-only relaunch, especially on macOS 15 and later.
- [ ] Check the floating guide in both languages and appearances. Test Finder, copying a path, closing the panel, switching displays and the two-minute timeout. Test a drop into Accessibility on older systems. On macOS 27.3+ test Recently Requested and the file picker. Allow editor A only, check editor B stays untouched, then revoke A before write-back.
- [ ] In a disposable account, choose **Request Accessibility**. Check the manual settings route if the system skips its prompt. Return with access off, then on. A grant closes the guide and a dismissed guide must stay closed. Check shortcut guidance separately, including Fn alone.
- [ ] After dismissing the guide, press ⌘2. Compare should already show two meeting drafts. If you see other text, save it before choosing **Load sample**. Open review with ⇧⌘D. Keep the original time, undo and redo. Check the new wording with **15:00** in each language.
- [ ] In review, close with Esc and resume with ⇧⌘D. Check focus, choices, undo and redo. Change or reimport a draft. Verify the previous review no longer applies.
- [ ] Save with ⌘S in review and then in the final editor. Choose different filenames in a private local folder and compare each copy with its own text. Verify mode `0600` and unchanged sources. Try Cancel, an existing name and a file larger than the 128 KiB import limit. Check that the oversized result saves in full. Record whether the system panel or an injected chooser was used.
- [ ] Return to Tools and enter a different note. Reopen Compare and review the original pair. Check for **Replace workbench input**, press ⌥⌘↩ and restore the note with ⌥⌘Z. Revisit both drafts. Use a separate pair with a long edit to check ⌘I.
- [ ] Use **Edit final text** (⇧⌘E) to add a sentence, select part of it and switch the reference. Press Esc and copy the checked preview. Resume with ⇧⌘E and verify the text and selection. Replace the selection with a word. Press ⌘Z to restore the selected text, then ⌘Z again to restore the checked preview. Redo twice. In an isolated test, target the previous editor and its undo manager after resuming. Confirm the active text stays unchanged. Copy the edited text. Both copies should match the visible view.
- [ ] Return with Esc, change a checkbox, then try to resume. Cancel once, restore the earlier choices and resume, then repeat and discard. Type a new edit and press Esc. Try closing and cancel. Try using a preview that differs from the Tools input. Both actions should ask first. In an isolated test, verify that old commands cannot act on a new review or export during a warning.
- [ ] Run `Build/bin/oneclick review --files Demo/original.txt Demo/revision.txt`. Expect six edits and four flags. Add `--keep-flagged` immediately after `review` to restore 15:00 and 20°C twice. Both files should be unchanged.
- [ ] Run `Build/bin/oneclick --check review --flagged --files Demo/original.txt Demo/revision.txt`. Expect exit 1 and empty stdout. Compare `Do not send.` with `Do send.` and expect exit 0 despite the change in meaning. Run `review --keep-flagged --output` with a new `.txt` path, compare the saved bytes with stdout from the same review without `--output`, then repeat the export to the same path and expect 74.
- [ ] Follow the [private HTML walkthrough](CLI.md#offline-review--离线审阅) in a new directory. Verify both languages, undo and redo, the original and revision tabs, the confirmation before downloading from a reference view and the UTF-8 bytes of `oneclick-final.txt`. Check that the page itself makes no requests, reloading resets choices and a second export to the same path fails with code 74. Keep all private files out of the release.
- [ ] In the same HTML file, toggle a checkbox near the end and press Home. Undo, then press Space. Verify the highlighted row, focused checkbox and edited text still agree. Repeat with Redo and the flagged filter. In a separate example with `a\u2060b` versus `ab` as JSON strings, keep the original. Verify the `U+2060` label and the downloaded bytes `61 E2 81 A0 62`.
- [ ] On a long offline review, press End from a checkbox and shrink the window to landscape phone size. Check that the last checkbox, its focus outline and the current choice stay visible. Scroll away with the wheel and resize again. The page should let you keep reading. Press Home, then resize and check the first decision. Try **Locate in preview** and resize without pressing another key.
- [ ] At a narrow width, increase text alone to 200% and 300%. Try both HTML reviewers in both languages. Find the first and last changes by keyboard. Check both sides of 15:00 → 16:00, Undo, Redo and Flagged. In the downloaded reviewer, open and close Help, select a file, compare, type a hand edit and save. Check the actual control bounds on the left as well as horizontal page scrolling.
- [ ] With forced colors active, use the keyboard to move through a selected filter and then the decisions. Check that keyboard focus is distinct from the active filter. The legend and preview should both use a single underline for changes from the revision and a double one for the original. Try empty and invisible changes too.
- [ ] Change "Send" to "Share" and "20°C" to "68°F" in the same note. Keep just the flagged edit. Check for "Share" and "20°C", then undo, redo and reject all. Repeat with "20°F" as the proposal. The number and unit must stay together. Check that the copy confirmation clears on a new decision.
- [ ] Use the [three-task example](CLI.md#check-moved-tasks--核对调序任务). Uncheck 09:00. Lights should appear twice and Seating should be missing. From the first row, press ⌥⌘J to reach 11:00, then ⌥⌘L to reach 09:00. Press ⌥⌘B twice to visit 11:00 and return to 09:00. Verify that navigation preserves all choices. Press ⌘K to restore the first checkbox. The warnings should clear and all three time labels should stay in place.
- [ ] Open two synthetic UTF-8 files with ⌘O and ⇧⌘O. Include CRLF, emoji and combining marks. Verify exact output, unchanged source files and recoverable errors for unsupported or oversized files. Try cancelling the picker and changing an input during a delayed read.
- [ ] Format `{"items":[1,2,]}`, click **Go to error**, then **Remove comma** and press ⌘Z. Select the second `"tea"` in `["tea","tea"]`, click **Use as input**, then press ⌥⌘Z. Verify the second value remains selected after each step. Check a long non-ASCII paste, active input method composition, narrow windows and a second launch.
- [ ] In both languages, use VoiceOver to review repeated 15:00 → 16:00 edits. Check that the location button identifies the edit and line and leaves the checkbox alone. Select part of the preview, enter the editor with ⇧⌘E, then press Esc. Verify that ⌘C copies the selection and ⇧⌘C copies the entire preview.
- [ ] Scroll a long Tools or Compare input to the end and resize the workbench to its minimum size. The last line should stay visible. Scroll up, resize again and confirm it does not pull you back to the end. Repeat with an offscreen selection.
- [ ] Check complete dimensions next to a separate time or price. Compare `2 × 3 ft` with `2 × 3 in`, then keep the flagged original. Test a long JSON value with changes near the middle and the end, with and without a selection. Check mixed right-to-left text and scroll back to verify the result.
- [ ] With fixtures, stop a provider midstream. Check that unfinished workbench output cannot replace the input. Try an offline [workflow](WORKFLOWS.md) with different display and write-back values. Verify which field is copied, compared and applied. Check that new destinations cannot receive a request from an old selection.
- [ ] Confirm the panel distinguishes an edit that was never sent from one that was sent but unconfirmed. Simulate an unconfirmed append, switch workflow fields and block a retry. **Last edit unconfirmed** should persist. Switch answers and back before a queued action starts. Check that the old action stays cancelled.
- [ ] In a floating result with a simulated copy failure, check that **Copy** stays in place when the retry message clears. Check both languages with and without an adjacent action.
- [ ] Test a synthetic upgrade with no saved history setting or write-back choice. Verify **History off** and **Preview only** on the first and second launch. Repeat with stored choices, legacy auto-replace and app-specific overrides. Preserve existing records and saved values.
- [ ] With fictional history, change the search while results are pending. Check that the details and Delete command apply only to a current match.

分别试用英文和简体中文示例。新窗口按 ⌘2 应直接出现两份会议通知。保留原定会议时间，撤销后重做，核对导入文件未被改写，检查替换工作台原文与撤销、调序时的缺失和重复提醒、微调后返回再继续、恢复的手改能否整组撤销和重做、复制的内容和按钮位置、JSON 修复、输入法和窄窗口。用旁白核对重复改动的序号、行号、勾选与定位。长稿滚到末行再缩窗，主动上滚后再次缩窗。用合成旧配置核对默认行为和已有设置在二次启动后是否保留。用虚构文件核对离线 HTML 的文件权限、下载内容和重复导出保护。用键盘跳到末项再缩窗，检查勾选框和焦点轮廓。用滚轮上翻或在预览中定位后再缩窗，应能继续阅读。用合成数据确认未完成的回复不能覆盖原稿，工作流的展示字段和写回字段没有混用。记录未运行的人工检查。

## Try the browser demo · 网页演示

- [ ] Run `make demo` twice from a clean checkout. Compare the HTML bytes. On a Mac, run `make check-demo` to exercise the actual page in WebKit. Check the [offline examples](../Demo/README.md) at desktop and phone widths, with keyboard and touch controls. Test both language links, Undo, Redo and Reset. Check all 60 combinations of choices across five examples in each of two languages. The demo should make no further requests while reviewing samples.
- [ ] Set the default font to 32 px and the viewport to 320 px wide. Switch from **Tasks** to **Link**, then back again. Check that all five tabs keep their positions even if the row wraps. Repeat with the arrow keys and check the underline in forced colors.
- [ ] Open **Edit final text**. At phone width and with a larger default font, check for both actions, full text and a visible focus indicator. Switch the reference, add the sample line, undo it and redo it. Return with Esc or the button and verify focus, choices and review history. Resume the saved edit. Return again, change a checkbox and try **Restore choices** and **Discard edit** separately. With native dialogs unavailable the review itself should still work.
- [ ] Open `#en/tasks` and `#zh/tasks` in turn. Uncheck **09:00**. A single warning should say that **Seating** is missing and **Lights** appears twice. Choose **Check 09:00** or **核对 09:00**. Verify that focus returns to the unchecked box without changing any choice. Press Space to restore all three tasks, then reset.
- [ ] Open `#en/units` and `#zh/units` directly. Verify that changing languages preserves independent choices. An example link must contain only the language and sample name.
- [ ] After the release files are public, publish only `index.html`, `.nojekyll`, `social-preview.png` and `benchmarks/index.html` from `Build/Demo` to the Pages branch. Leave private test results and local builds out. Compare the live page with the local file, then check links to the matching release and both guides.

检查十组中英文示例的 60 种勾选组合。在 320 像素宽、默认字号 32 像素的窗口中切换调序和链接，确认英文标签不会跳行。用手机宽度和大字号试用微调成稿，核对切换对照、撤销和重做示例句、返回后的焦点和审阅记录。打开调序示例，取消勾选 **09:00**。确认同一条提示指出「灯光」重复和「座位」缺失。点**核对 09:00**，焦点应回到仍未勾选的复选框。按空格，三个任务应各出现一次。切换语言并用浏览器返回，确认选择留在原来的语言和示例内。核对线上页面与本地构建一致，演示链接能返回指定版本的源码与当前语言的 Mac 安装指南。

## Test the source archive · 源码复核

The versioned ZIP and its checksum are distinct from GitHub's auto-generated source links. Check that a clean extraction builds and can independently reproduce the release bytes.

`make verify-source` 会先在临时目录生成归档和校验文件，与 HEAD 核对通过后才会替换已有文件。单独运行 `make source-archive` 或 `make check-package` 会包含清单内尚未提交的修改。核对已有文件时，请在可信的 Git 仓库中运行 `python3 Scripts/verify_source.py`，下载到其他目录的文件可按下方示例指定路径。

```sh
version="$(cat VERSION)"
name="OneclickAI-$version-source.zip"
make verify-source
(cd Build && shasum -a 256 -c "$name.sha256")
scratch="$(mktemp -d)"
ditto -x -k "Build/$name" "$scratch"
(cd "$scratch/OneclickAI" && make verify integration check-replays check-package test-portable)
cmp "Build/$name" "$scratch/OneclickAI/Build/$name"
cmp "Build/$name.sha256" "$scratch/OneclickAI/Build/$name.sha256"
page="OneclickAI-$version-offline.html"
make -C "$scratch/OneclickAI" verify-portable PORTABLE_HTML="$PWD/Build/Portable/$page"
```

- [ ] Check GitHub Actions for the exact candidate and default branch commits. Verify Linux, macOS and the SwiftPM consumer. Distinguish runner unavailability from a failing test.
- [ ] Review and tag the tested commit. Keep earlier tags immutable. Verify the tag checks before publishing. Mark it as a pre-release. Attach the reviewed `-source.zip`, `-offline.html` and matching `.sha256` files. Check the separate Mac preview below.
- [ ] Download the source and offline reviewer pairs into a new folder. From a clean, trusted checkout at the release tag, check the ZIP directly against the tag and reconstruct the HTML from the local interface and the pinned module. These checks neither extract the ZIP nor execute the downloaded program.

```sh
downloads="$(mktemp -d)"
gh release download v1.6.3 --repo linw-dev/OneclickAI --dir "$downloads" \
  --pattern 'OneclickAI-1.6.3-source.zip*' --pattern 'OneclickAI-1.6.3-offline.html*'
python3 Scripts/verify_source.py --ref v1.6.3 "$downloads/OneclickAI-1.6.3-source.zip"
make verify-portable PORTABLE_HTML="$downloads/OneclickAI-1.6.3-offline.html"
```

- [ ] Compare these four asset names, sizes, digests and bytes with the local builds. Inspect public README links, images, Quick Start, issue forms and release notes. Treat delayed traffic statistics and maintainer downloads separately from external adoption.

## Mac preview · Mac 预览版

Keep earlier assets and tags intact. Match the DMG name, file size and SHA-256 in the [English](../README.md#mac-app) and [Chinese](../README_ZH.md#mac-应用) installation instructions to the verified image.

- [ ] Build with `make universal` in a fresh checkout of the tag. Check the version, identifier, deployment targets, code signatures, localizations and licenses with `bash Scripts/verify_bundle.sh Build/Universal/OneclickAI.app`.
- [ ] Check that the image contains only the verified app and a link to `/Applications`. Inspect both architectures, compare the app with the local build and record the Gatekeeper assessment. For this ad hoc preview, expect rejection. State the absence of Developer ID and notarization next to the download. Keep system protections enabled.
- [ ] Retrieve the public pair into an empty directory. Compare both files byte for byte with the reviewed copies. Check the digest against the release record before mounting the image read-only. Eject it after checking the bundle.

```sh
dmg=OneclickAI-1.6.3-macOS-universal-adhoc.dmg
images="$(mktemp -d)"
gh release download v1.6.3 --repo linw-dev/OneclickAI --dir "$images" \
  --pattern "$dmg" --pattern "$dmg.sha256"
(cd "$images" && shasum -a 256 -c "$dmg.sha256" && hdiutil verify "$dmg")
```

## Before a notarized Mac release · 发行公证版前

- [ ] Run `./script/build_and_run.sh --preview` in both appearances and languages. Verify keyboard navigation, input methods, undo, review, workflows, small windows and a second display.
- [ ] In a disposable test account, use the standard app identity to test upgrades and macOS Services. With fictional text and authorization, check Accessibility, ordinary shortcuts, single-Fn rules, secure fields and unsupported editors. Switch target or selection before write-back and confirm the original remains untouched.
- [ ] Test a disposable login Keychain credential across upgrades, denied access, migration, origin changes and removal. Back up older preferences privately before upgrading.
- [ ] Use controlled endpoints to test streaming, cancellation, fallback, comparison and workflow side effects. Verify real Foundation Models generation on an eligible Mac and confirm no remote fallback. Verify history disabled, enabled and cleared.
- [ ] Inspect arm64 and x86_64 slices, then run the app on each supported architecture and the oldest claimed system. Building a slice alone does not test its runtime.
- [ ] Use Developer ID signing, hardened runtime, timestamping, notarization and stapling. Require Gatekeeper acceptance and test a browser download on a clean Mac before describing a build as ready for standard installation.

本版提供源码 ZIP、离线 HTML、Mac 预览版 DMG 及各自的 SHA-256 校验文件。请核对六个附件、标签、提交、两种语言的下载按钮和安装指南。DMG 内的应用使用临时签名，未经 Apple 公证。公证版发布前还需完成设备、权限、钥匙串、跨应用写回、系统版本和签名公证检查。
