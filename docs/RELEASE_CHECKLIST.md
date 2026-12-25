# Release checklist · 发布前检查

v1.4.0 is a source preview. The [verification workflow](../.github/workflows/verify.yml) has read-only repository permissions. It never publishes artifacts or creates tags.

## Review the candidate · 核对候选版本

- [ ] Check the diff against the previous tag, including generated assets, the staged file list and author addresses. Exclude editor state, credentials, paths, live requests and personal screenshots.
- [ ] Match `VERSION`, the CLI version, `CFBundleVersion`, both READMEs, changelog and the intended tag. Review the MIT license, [third-party notices](../Sources/OneclickAI/Resources/ThirdPartyNotices.txt) and [private reporting link](../SECURITY.md).
- [ ] Use a full checkout for [performance comparisons](PERFORMANCE.md). Record fixture size, hardware, OS, toolchain, baseline, edits or preview counts and exact output checks. Distinguish the full JSON diagnosis from locating an already known error. Separate local decoding from end-to-end latency.
- [ ] Render both languages with `make screenshots`. Inspect `.build/screenshots/en` and `.build/screenshots/zh-Hans`. Copy only reviewed synthetic images, then check the [English](images/social-preview.png) and [Chinese](images/zh/social-preview.png) share cards. Public PNGs must use sRGB with no private metadata.
- [ ] On macOS, check that `make verify` passes in both Debug and Release, including localization under the SwiftPM test runner. Use `make test-release` for a Release-only rerun.
- [ ] Commit the final files locally. In a trusted checkout, `make verify-source` **rebuilds the ZIP and checksum** and compares the new archive with **HEAD**. To check an existing pair in `Build` without overwriting it, use `python3 Scripts/verify_source.py`. Inspect untracked files separately.

```sh
git status --short --untracked-files=all
git diff v1.3.1 --check
make verify integration check-replays check-package verify-source
./script/build_and_run.sh --verify
make universal device-check
make benchmark-text benchmark-stream benchmark
python3 Scripts/benchmark_workbench.py --baseline v1.3.1 --extended --rounds 5 > Build/measurements.csv
python3 Scripts/benchmark_workbench.py --summary Build/measurements.csv
make benchmark-draft > Build/draft.csv
python3 Scripts/benchmark_draft.py --summary Build/draft.csv
make benchmark-preview > Build/preview.csv
python3 Scripts/benchmark_draft.py --summary Build/preview.csv
swift run --package-path Examples OfflineDemo
```

On Linux run `make test check-cli check-replays check-package verify-source`. On a Mac, `make device-check` reports system availability. On an eligible Mac it also runs one synthetic prompt locally. A successful availability check can report an unsupported device. The [example](../Examples/OfflineDemo.swift) uses **both** public products and ends with `Share the draft at 15:00.`.

For an extended offline run, use `make exercise-text EXERCISE_SECONDS=43260` and `make exercise-review EXERCISE_SECONDS=43260` in separate terminals. Record the revision, elapsed time and final `PASS` for each. Report the actual snapshot tested when the candidate changes.

## Try the workbench · 试用工作台

Run the launch check in a Mac desktop session. It starts and stops a temporary menu bar process with a fresh app identity. Use `./script/build_and_run.sh --preview` for interactive checks. This separate preview keeps its own settings and restarts when you rerun the command. Save any drafts first.

- [ ] In an isolated preview, select **Compare** with ⌘2 and load the sample. Open review with ⇧⌘D. Keep the original time, undo and redo. Both languages should show the new wording with **15:00**. Inspect a long edit with ⌘I. With text already in Tools, check for **Replace workbench input**, press ⌥⌘↩ and restore the prior input with ⌥⌘Z. Revisit both drafts.
- [ ] Use **Edit final text** (⇧⌘E) to add a sentence. Switch the reference, undo and redo the sentence, and copy. Request a return to review, cancel once, then discard the sentence. Check that your time choice and selection survive. In an isolated test, verify a queued export is ignored while a discard or copy warning is pending.
- [ ] Run `Build/bin/oneclick review --files Demo/original.txt Demo/revision.txt`. Expect six edits and four flags. Add `--keep-flagged` immediately after `review` to restore 15:00 and 20°C twice. Both files should be unchanged.
- [ ] Change "Send" to "Share" and "20°C" to "68°F" in the same note. Keep just the flagged edit. Check for "Share" and "20°C", then undo, redo and reject all. Repeat with "20°F" as the proposal. The number and unit must stay together. Check that the copy confirmation clears on a new decision.
- [ ] In a short schedule, rotate three plain tasks under **08:20**, **09:40** and **11:15**. Toggle each change. Verify all three time labels remain in place. Check that the chosen tasks appear on their intended lines.
- [ ] Open two synthetic UTF-8 files with ⌘O and ⇧⌘O. Include CRLF, emoji and combining marks. Verify exact output, unchanged source files and recoverable errors for unsupported or oversized files. Try cancelling the picker and changing an input during a delayed read.
- [ ] Format `{"items":[1,2,]}`, select and remove the extra comma, then undo. Select the second of two identical JSON values, adopt the formatted result, and undo the adoption. Verify the same occurrence is selected in both views. Check a long non-ASCII paste, active input method composition, narrow windows and a second launch.
- [ ] With fixtures, stop a provider midstream. Check that unfinished workbench output cannot replace the input. Try an offline [workflow](WORKFLOWS.md) with different display and write-back values. Verify which field is copied, compared and applied. Check that new destinations cannot receive a request from an old selection.
- [ ] Confirm the panel distinguishes an edit that was never sent from one that was sent but unconfirmed. Switch answers and back before a queued action starts. Check that the old action stays cancelled.
- [ ] In a floating result with a simulated copy failure, check that **Copy** stays in place when the retry message clears. Check both languages with and without an adjacent action.
- [ ] With fictional history, change the search while results are pending. Check that the details and Delete command apply only to a current match.

分别试用英文和简体中文示例。保留原定会议时间，撤销后重做，核对导入文件未被改写，检查替换工作台原文与撤销、日程调序时的行首时间、复制反馈时的按钮位置、JSON 修复、输入法和窄窗口。用合成数据确认未完成的回复不能覆盖原稿，工作流的展示字段和写回字段没有混用。记录未运行的人工检查。

## Try the browser demo · 网页演示

- [ ] Run `make demo` twice from a clean checkout. Compare the HTML bytes. Check the [offline examples](../Demo/README.md) at desktop and phone widths, with keyboard and touch controls. Test both language links, Undo, Redo and Reset. The demo should make no further requests while reviewing samples.
- [ ] Open **Edit final text**. At phone width and with a larger default font, check for both actions, full text and a visible focus indicator. Switch the reference, add the sample line, undo it and redo it. Return with Esc or the button and verify focus, choices and review history. With native dialogs unavailable the review itself should still work.
- [ ] Open `#en/units` and `#zh/units` directly. Verify that changing languages preserves independent choices. An example link must contain only the language and sample name.
- [ ] Publish only `index.html`, `.nojekyll` and `social-preview.png` from `Build/Demo` to the Pages branch. Leave private test results and local builds out. Compare the live page with the local file, then check links to the matching release and both guides.

检查八组中英文示例和所有选择。用手机宽度和大字号试用微调成稿，核对切换对照、撤销和重做示例句、返回后的焦点和审阅记录。打开温度示例，切换语言并用浏览器返回，确认选择留在原来的语言和示例内。核对线上页面与本地构建一致，演示链接能返回指定版本的源码与构建指南。

## Test the source archive · 源码复核

The versioned ZIP and its checksum are distinct from GitHub's auto-generated source links. Check that a clean extraction builds and can independently reproduce the release bytes.

`make verify-source` 会重新生成归档和校验文件。核对已有文件时，请在可信的 Git 仓库中运行 `python3 Scripts/verify_source.py`，下载到其他目录的文件可按下方示例指定路径。

```sh
version="$(cat VERSION)"
name="OneclickAI-$version-source.zip"
make verify-source
(cd Build && shasum -a 256 -c "$name.sha256")
scratch="$(mktemp -d)"
ditto -x -k "Build/$name" "$scratch"
(cd "$scratch/OneclickAI" && make verify integration check-replays check-package)
cmp "Build/$name" "$scratch/OneclickAI/Build/$name"
```

- [ ] Check GitHub Actions for the exact candidate and default branch commits. Verify Linux, macOS and the SwiftPM consumer. Distinguish runner unavailability from a failing test.
- [ ] Review and tag the tested commit. Keep earlier tags immutable. Verify the tag checks before publishing. Label the release as a source preview and attach only the reviewed `-source.zip` and `.zip.sha256`.
- [ ] Download both files into a new folder. In the trusted Git checkout run the verifier against the local tag, supplying the **downloaded** file path. It reads both artifacts without extracting the ZIP.

```sh
downloads="$(mktemp -d)"
gh release download v1.4.0 --repo linw-dev/OneclickAI --dir "$downloads" \
  --pattern 'OneclickAI-1.4.0-source.zip*'
python3 Scripts/verify_source.py --ref v1.4.0 "$downloads/OneclickAI-1.4.0-source.zip"
```

- [ ] Compare the release asset digest and size with the local build. Inspect public README links, images, Quick Start, issue forms and release notes. Treat delayed traffic statistics and maintainer downloads separately from external adoption.

## Before distributing a binary · 另行分发二进制前

- [ ] Run `./script/build_and_run.sh --preview` in both appearances and languages. Verify keyboard navigation, input methods, undo, review, workflows, small windows and a second display.
- [ ] With disposable text and authorization, test macOS Services, Accessibility, ordinary shortcuts, single-Fn rules, secure fields and unsupported editors. Switch target or selection before write-back and confirm the original remains untouched.
- [ ] Test a disposable login Keychain credential across upgrades, denied access, migration, origin changes and removal. Back up older preferences privately before upgrading.
- [ ] Use controlled endpoints to test streaming, cancellation, fallback, comparison and workflow side effects. Verify real Foundation Models generation on an eligible Mac and confirm no remote fallback. Verify history disabled, enabled and cleared.
- [ ] Inspect arm64 and x86_64 slices, then run the app on each supported architecture and the oldest claimed system. Building a slice alone does not test its runtime.
- [ ] Use Developer ID signing, hardened runtime, timestamping, notarization, stapling and Gatekeeper assessment for public distribution. Ad-hoc local bundles are for development.

本版本只发布经过验证的源码 ZIP 和校验文件。请核对标签、提交、两种语言的界面、源码包内容及解压后的构建。不要将本机开发签名应用作为公证版发布。分发二进制前还需完成真实设备、权限、钥匙串、跨应用写回、系统版本和签名公证检查。
