# Release checklist · 发布前检查

Version `1.1.0` is a source preview. The commands below operate locally. The verification workflow in this tree has read-only repository permissions and contains no publishing step.

## Local checks

- [ ] Review `git status --short --untracked-files=all` and `git diff --check`, including untracked files. Exclude real credentials, local captures, editor state and build folders.
- [ ] Run `make verify` with a recent macOS Swift 6 toolchain. Confirm the ad-hoc signature, both resource bundles, the icon, version and licenses.
- [ ] Run `make benchmark` on an otherwise idle Mac. Keep timings tied to the fixture and machine. A headline claiming end-to-end model acceleration would be inaccurate.
- [ ] Run `make screenshots` and inspect the renders in `.build/screenshots` before updating public images. Use only examples and fictitious output.
- [ ] Run `make source-archive` twice. Confirm the same SHA-256 on the same machine, check the ZIP contents and repeat `make verify` from an extracted copy with no prior build cache.

```sh
make verify
make benchmark
make source-archive
(cd Build && shasum -a 256 -c OneclickAI-1.1.0-source.zip.sha256)
scratch="$(mktemp -d)"
ditto -x -k Build/OneclickAI-1.1.0-source.zip "$scratch"
(cd "$scratch/OneclickAI" && make verify)
```

## Manual checks before distributing a binary

- [ ] Try `./script/build_and_run.sh --preview` in both appearances. Verify the four local tools, invalid JSON, undo, copying and keyboard navigation. Check the smallest supported screen and a second display.
- [ ] With disposable text and an approved test setup, verify selected-text reading, ordinary shortcuts, Fn and input monitoring on/off. Change app or selection before write-back and confirm the original document remains untouched. Test secure text fields and an editor without AX support.
- [ ] Test the login Keychain with a disposable credential, including a rebuild, denied access, migration, change of origin and removal. Keep a private backup before upgrading from an older build.
- [ ] Use controlled endpoints for streaming, cancellation, fallback, provider comparison and HTTP workflow side effects. Check that only intended recipients get the input. Confirm history off, on and cleared.
- [ ] Use `make universal` on a toolchain that supports both arm64 and x86_64. This creates a separate local app under `Build/Universal`. Run it on each architecture and the oldest supported OS before claiming runtime compatibility. The macOS 27.3 Command Line Tools warn about Intel deprecation and an arm64-only Swift compatibility archive during cross-compilation.
- [ ] For public binary distribution, use the appropriate Developer ID signing, hardened runtime, timestamping, notarization, stapling and Gatekeeper assessment. The local ad-hoc app is not a notarized release.
- [ ] Review author details, MIT license, third-party notices, private security reporting and repository visibility.

## Source release

- [ ] Verify that the tag matches the tested commit, the version in `VERSION` and the changelog.
- [ ] Download the source ZIP and its SHA-256 file from the release. Verify the checksum and compare the contents with the tag.
- [ ] Check both READMEs, the [social preview](images/social-preview.png) and the build instructions from a signed-out browser.
