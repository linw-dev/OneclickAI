# Release checklist · 发布前检查

v1.9.3 is a pre-release with an unnotarized universal Mac DMG, a standalone offline HTML reviewer and a source ZIP. Each download has a SHA-256 file. The hosted page opens with a Mac menu simulation and offers separate HTML reviewer samples. Both use only fictional text and preset actions. The [verification workflow](../.github/workflows/verify.yml) has read-only repository permissions. It never publishes artifacts or creates tags.

## Review the candidate · 核对候选版本

- [ ] Check the diff against the previous tag, including generated assets, the staged file list and author addresses. Exclude editor state, credentials, paths, live requests and personal screenshots.
- [ ] Match `VERSION`, the CLI version, both READMEs and the changelog with the intended tag. For v1.9.3, verify `CFBundleShortVersionString` is `1.9.3` and `CFBundleVersion` is `193`. Review the MIT license, [Mac dependencies](../Sources/OneclickAI/Resources/ThirdPartyNotices.txt), [WebAssembly runtime notices](../Portable/NOTICE.txt) and [private reporting link](../SECURITY.md).
- [ ] Use a full checkout for [performance comparisons](PERFORMANCE.md). Record fixture size, hardware, OS, toolchain, baseline, edits or preview counts and exact output checks. Distinguish the full JSON diagnosis from locating an already known error. Separate local decoding from end-to-end latency.
- [ ] Render both languages with `make screenshots`. Inspect `.build/screenshots/en` and `.build/screenshots/zh-Hans`. `make screenshots-review` reruns just the private WebKit example with the staged CLI. Use the unchanged fictional files in `Demo`. Copy only reviewed synthetic images, then check the [English](images/social-preview.png) and [Chinese](images/zh/social-preview.png) share cards. Public PNGs must use sRGB with no private metadata.
- [ ] On macOS, check that `make verify` passes in both Debug and Release, including localization under the SwiftPM test runner. Use `make test-release` for a Release-only rerun.
- [ ] Review [every listed file](../Scripts/source-files.txt) and commit the final files locally. In a trusted checkout, `make verify-source` **rebuilds the ZIP and checksum** in a temporary directory and compares the pair with **HEAD** before replacing the previous files. To check an existing pair in `Build` without overwriting it, use `python3 Scripts/verify_source.py`. Inspect untracked files separately.

```sh
git status --short --untracked-files=all
git diff v1.9.2 --check
make verify integration check-replays check-package verify-source test-portable
./script/build_and_run.sh --verify
make update-release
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
swift run --package-path Examples OfflineDemo
```

On Linux run `make test check-cli check-replays check-package verify-source test-portable`. The [example](../Examples/OfflineDemo.swift) uses **both** public products and ends with `Share the draft at 15:00.`.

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

## Test the menu bar app · 检查菜单栏应用

- [ ] Run `./script/build_and_run.sh --verify` to check an isolated launch. Use `--preview` for interactive checks. The preview uses separate settings and restarts its own process.
- [ ] On a new installation, check that General opens, the optional Accessibility guide appears at most once and no blank window is visible. Try Skip, Esc and closing the guide. Reopen from Finder and the menu. Check a manual upgrade from v1.9.0 and an in-app update from v1.9.2 with existing settings, including an enabled shortcut.
- [ ] Check that dragging away from the menu bar icon never runs an action. On a secondary display, click the icon and check that the action list opens with the search field focused. Check type-to-search with an input method, Return, Esc, filtered command numbers and right-click for details. The opt-in `ONECLICK_MENU_WINDOW=1 swift test --disable-xctest --no-parallel --filter 'statusLauncherNativeWindow|actionPaletteNativeWindow|settingsFieldsNativeWindow'` runs a local panel with intercepted actions.
- [ ] For a repeatable offscreen comparison use `ONECLICK_MENU_BENCHMARK=1 swift test -c release --disable-xctest --no-parallel --filter benchmarkStatusMenu`. The reported values include layout and bitmap rendering. Measure interactive latency separately.
- [ ] Confirm all sidebar destinations open. Open both an Agent and a workflow from Actions. Check the empty and populated menu, History and floating panel for stale actions and ensure that the app bundle has no text import Service.
- [ ] Use General → Result panel → Try a sample without a provider or Accessibility access. Check candidate navigation, keyboard focus, copy, simulated write-back, prompt drafts and shortcut conflicts. Inspect all four panel edges, both languages and appearances.
- [ ] Check permission guidance with a new installation and after replacing an old build. In a test account, allow one editor on macOS 27.3+, revoke access before write-back, then verify the warning. Test drag and file picker support. With an Fn-only shortcut, check that both Input Monitoring routes show the correct guide while access is missing and refresh registration after a grant.
- [ ] With fixtures, stop a provider midstream. Check that write-back requires a completed result or an explicit stop. Try an offline [workflow](WORKFLOWS.md) with different display and write-back values. Verify which field is copied and applied. Check that new destinations cannot receive a request from an old selection.
- [ ] Confirm the panel distinguishes an edit that was never sent from one that was sent but unconfirmed. Simulate an unconfirmed append, switch workflow fields and block a retry. **Last edit unconfirmed** should persist. Switch answers and back before a queued action starts. Check that the old action stays cancelled.
- [ ] In a floating result with a simulated copy failure, check that **Copy** stays in place when the retry message clears. Check both languages with and without an adjacent action.
- [ ] Test a synthetic upgrade with no saved history setting or write-back choice. Verify **History off** and **Preview only** on the first and second launch. Repeat with stored choices, legacy auto-replace and app-specific overrides. Preserve existing records and saved values.
- [ ] With fictional history, change the search while results are pending. Check that the details and Delete command apply only to a current match.

核对首次启动、升级、菜单栏、动作库和各设置页和权限引导。用虚构数据确认浮窗快捷键、精简菜单、输入监控浮窗、停止生成、工作流字段切换和写回前检查。记录实测系统版本和未覆盖的场景。

## Try the browser demo · 网页演示

- [ ] Run `make demo` twice from a clean checkout. Compare the HTML bytes. On a Mac, run `make check-demo` to exercise the actual page in WebKit. Check [both demos](../Demo/README.md) in light and dark mode at desktop and phone widths, with large fonts, keyboard and touch controls. Sample actions must never accept private input, access the clipboard, call a model or make network requests.
- [ ] Open the page without a fragment, then with `#en` and `#zh`. Each should open with the sample selection and action list. Try the keyboard shortcut, arrow keys and the fictional HTTP workflow. Try translation, polishing, summarization and code explanation. Check the floating result, simulated copy, replacement and append. Undo a change and try another action. Check the universal DMG link, installation instructions in both languages and the ad hoc signing notice.
- [ ] Open `#en/meeting` and `#zh/meeting` directly. Confirm that the five examples are identified as a separate HTML reviewer. Test Undo, Redo and Reset. Check all 60 combinations of choices across the two languages. Verify the offline HTML download and checksum.
- [ ] Set the default font to 32 px and the viewport to 320 px wide. Switch from **Tasks** to **Link**, then back again. Check that all five tabs keep their positions even if the row wraps. Repeat with the arrow keys and check the underline in forced colors.
- [ ] Open **Edit final text**. At phone width and with a larger default font, check for both actions, full text and a visible focus indicator. Switch the reference, add the sample line, undo it and redo it. Return with Esc or the button and verify focus, choices and review history. Resume the saved edit. Return again, change a checkbox and try **Restore choices** and **Discard edit** separately. With native dialogs unavailable the review itself should still work.
- [ ] Open `#en/tasks` and `#zh/tasks` in turn. Uncheck **09:00**. A single warning should say that **Seating** is missing and **Lights** appears twice. Choose **Check 09:00** or **核对 09:00**. Verify that focus returns to the unchecked box without changing any choice. Press Space to restore all three tasks, then reset.
- [ ] Open `#en/units` and `#zh/units` directly. Verify that changing languages preserves independent choices. An example link must contain only the language and sample name.
- [ ] Check the benchmark page in both languages. Label v1.5.0 and v1.6.0 candidate data as historical. Identify import and preview as measurements of the Mac workbench retired in v1.7.0. Keep the original data links pinned to v1.6.0.
- [ ] After the release files are public, publish only `index.html`, `.nojekyll`, `social-preview.png` and `benchmarks/index.html` from `Build/Demo` to the Pages branch. Leave private test results and local builds out. Compare both live pages with their local files, then check links to the matching release and both guides.

确认默认入口、`#zh` 和 `#en` 都先展示 Mac 选区和动作列表。检查快捷键、方向键选择和 HTTP 工作流示例。在两种外观、手机宽度和大字号下检查翻译、润色、总结、代码解释、浮窗、模拟复制、回填替换、增添和撤销。演示期间不接收用户文本，不访问剪贴板，不联网或调用模型。核对通用 DMG、临时签名提示和当前语言的安装指南。

从 `#zh/meeting` 和 `#en/meeting` 进入独立 HTML 审阅器示例，检查两种语言共 60 种勾选组合。在 320 像素宽、默认字号 32 像素的窗口中切换调序和链接，确认英文标签位置稳定。试用微调成稿，核对切换对照、撤销和重做示例句、返回后的焦点和审阅记录。打开调序示例，取消勾选 **09:00**。确认同一条提示指出「灯光」重复和「座位」缺失。点**核对 09:00**，焦点应回到仍未勾选的复选框。按空格，三个任务应各出现一次。切换语言并用浏览器返回，确认选择留在原来的语言和示例内。

核对性能页标明历史版本，已移除的 Mac 工作台测量归入历史数据。确认线上两页与本地构建一致，并检查独立 HTML 下载和校验文件。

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
gh release download v1.9.3 --repo linw-dev/OneclickAI --dir "$downloads" \
  --pattern 'OneclickAI-1.9.3-source.zip*' --pattern 'OneclickAI-1.9.3-offline.html*'
python3 Scripts/verify_source.py --ref v1.9.3 "$downloads/OneclickAI-1.9.3-source.zip"
make verify-portable PORTABLE_HTML="$downloads/OneclickAI-1.9.3-offline.html"
```

- [ ] Compare these four asset names, sizes, digests and bytes with the local builds. Inspect public README links, images, Quick Start, issue forms and release notes. Treat delayed traffic statistics and maintainer downloads separately from external adoption.

## Mac preview · Mac 预览版

Keep earlier assets and tags intact. Match the DMG and checksum links in the [English](../README.md#mac-app) and [Chinese](../README_ZH.md#mac-应用) installation instructions to the verified image.

- [ ] Build with `make update-release` in a fresh checkout of the tag. Check the version, identifier, deployment targets, code signatures, localizations and licenses with `bash Scripts/verify_bundle.sh Build/Distribution/OneclickAI.app --updates`.
- [ ] Check that the image contains only the verified app and a link to `/Applications`. Inspect both architectures, compare the app with the local build and record the Gatekeeper assessment. For this ad hoc preview, expect rejection. State the absence of Developer ID and notarization next to the download. Keep system protections enabled.
- [ ] Retrieve the public pair into an empty directory. Compare both files byte for byte with the reviewed copies. Check the digest against the release record before mounting the image read-only. Eject it after checking the bundle.

```sh
dmg=OneclickAI-1.9.3-macOS-universal-adhoc.dmg
images="$(mktemp -d)"
gh release download v1.9.3 --repo linw-dev/OneclickAI --dir "$images" \
  --pattern "$dmg" --pattern "$dmg.sha256"
(cd "$images" && shasum -a 256 -c "$dmg.sha256" && hdiutil verify "$dmg")
```

## Signed updates · 签名更新

- [ ] Increase `BUILD_NUMBER` on every release, including major version changes. Never reuse a build number. Build the downloadable app with `make update-release`. It verifies the pinned Sparkle archive before extracting it. The ordinary `make build` and `make universal` targets remain offline and omit the updater.
- [ ] Keep the private signing key for the `com.oneclickai.menubar` account in the release Mac’s login keychain. Back it up securely outside the project. Only the matching public key belongs in [Updates.pub](../Scripts/Updates.pub). If the key is lost, users will need to install a new build manually. Never generate a replacement during an ordinary update.
- [ ] On the second launch, check that consent controls scheduled checks. Verify General → Updates and the right-click menu, the menu bar reminder, cancellation and launch from a read-only image. With a separate test key and disposable bundle identifier, upgrade a test app and reject altered feeds, mismatched identifiers and changed archives.
- [ ] Sign only a reviewed DMG. Use a fresh directory containing the final DMG and its SHA-256 file. Pass plain-text notes in a separate UTF-8 file. The official tool reads the keychain. Verify the signed feed and DMG with the public key alone.

```sh
bash Scripts/sign_update.sh "$images" "$notes"
swift -swift-version 6 Scripts/verify_update.swift "$images/appcast.xml" "$images/$dmg"
```

- [ ] After verifying the public release asset, publish `appcast.xml` byte for byte at the root of the project’s `gh-pages` branch alongside `Build/Demo`. Preserve it across unrelated demo deployments. Fetch [the live feed](https://linw-dev.github.io/OneclickAI/appcast.xml) and the public DMG into a separate directory. Repeat verification on both downloaded files. Keep the .nojekyll file.

提高构建号并用 `make update-release` 打包。用现有专用密钥签署已核验的最终 DMG 和更新源，私钥不进仓库。发布后重新下载更新源和安装包，用项目公钥逐一验签。单独更新演示页时请保留原有更新源。

## Before a notarized Mac release · 发行公证版前

- [ ] Run `./script/build_and_run.sh --preview` in both appearances and languages. Verify keyboard navigation, input methods, undo, selections, workflows, small windows and a second display.
- [ ] In a disposable test account, use the standard app identity to test upgrades and menu commands. With fictional text and authorization, check Accessibility, ordinary shortcuts, single-Fn rules, secure fields and unsupported editors. Switch target or selection before write-back and confirm the original remains untouched.
- [ ] Test a disposable login Keychain credential across upgrades, denied access, migration, origin changes and removal. Back up older preferences privately before upgrading.
- [ ] Use controlled endpoints to test streaming, cancellation, fallback, comparison and workflow side effects. Verify history disabled, enabled and cleared.
- [ ] Inspect arm64 and x86_64 slices, then run the app on each supported architecture and the oldest claimed system. Building a slice alone does not test its runtime.
- [ ] Use Developer ID signing, hardened runtime, timestamping, notarization and stapling. Require Gatekeeper acceptance and test a browser download on a clean Mac before describing a build as ready for standard installation.

本版提供源码 ZIP、离线 HTML、Mac 预览版 DMG 及各自的 SHA-256 校验文件。请核对六个附件、标签、提交、两种语言的下载按钮和安装指南。DMG 内的应用使用临时签名，未经 Apple 公证。公证版发布前还需完成设备、权限、钥匙串、跨应用写回、系统版本和签名公证检查。
