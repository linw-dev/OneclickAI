# Release checklist · 发布前检查

v1.2.0 is a source preview. The [verification workflow](../.github/workflows/verify.yml) has read-only repository permissions. It never publishes artifacts or creates tags.

## Review the candidate · 核对候选版本

- [ ] Check the diff against the previous tag, including generated assets, the staged file list and author addresses. Exclude editor state, credentials, paths, live requests and personal screenshots.
- [ ] Match `VERSION`, the CLI version, `CFBundleVersion`, both READMEs, changelog and the intended tag. Review the MIT license, [third-party notices](../Sources/OneclickAI/Resources/ThirdPartyNotices.txt) and [private reporting link](../SECURITY.md).
- [ ] Use a full checkout for [performance comparisons](PERFORMANCE.md). Record fixture size, hardware, OS, toolchain, baseline, stream frame count and exact output checks. Keep local decoder time separate from end-to-end latency.
- [ ] Render both languages with `make screenshots`. Inspect `.build/screenshots/en` and `.build/screenshots/zh-Hans`. Copy only reviewed synthetic images, then check the [English](images/social-preview.png) and [Chinese](images/zh/social-preview.png) share cards. Public PNGs must use sRGB with no private metadata.
- [ ] Commit the final files locally. `make verify-source` compares the packaged bytes with **HEAD** and must fail for a changed or extra file. It requires a Git checkout. The other build targets also work from an extracted source ZIP.

```sh
git status --short --untracked-files=all
git diff --check
make verify integration check-package verify-source
make universal device-check
make benchmark-text benchmark-stream benchmark
```

On Linux run `make test check-cli check-package verify-source`. In a Mac checkout, `make device-check` reports system availability. On an eligible Mac it also runs one synthetic prompt locally. A successful availability check can report an unsupported device. Use `make exercise-text EXERCISE_SECONDS=21660` for a six-hour offline core run and keep its final `PASS` line.

## Test the source archive · 源码复核

The versioned ZIP and its checksum are distinct from GitHub's auto-generated source links. Check that a clean extraction builds and can independently reproduce the release bytes.

```sh
version="$(cat VERSION)"
name="OneclickAI-$version-source.zip"
make verify-source
(cd Build && shasum -a 256 -c "$name.sha256")
scratch="$(mktemp -d)"
ditto -x -k "Build/$name" "$scratch"
(cd "$scratch/OneclickAI" && make verify integration check-package)
cmp "Build/$name" "$scratch/OneclickAI/Build/$name"
```

- [ ] Check GitHub Actions for the exact candidate and default branch commits. Verify Linux, macOS and the SwiftPM consumer. Distinguish runner unavailability from a failing test.
- [ ] Review and tag the tested commit. Keep earlier tags immutable. Verify the tag checks before publishing. Label the release as a source preview and attach only the reviewed `-source.zip` and `.zip.sha256`.
- [ ] Download both files into a new folder. In the trusted Git checkout run the verifier against the local tag, supplying the **downloaded** file path. It reads both artifacts without extracting the ZIP.

```sh
python3 Scripts/verify_source.py --ref v1.2.0 /path/to/downloads/OneclickAI-1.2.0-source.zip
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
