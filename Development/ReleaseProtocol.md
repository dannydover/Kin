# Release preparation protocol

Keep the README evergreen. Record each candidate's change list and public What's
New separately from private App Review notes and private verification evidence.
Never put signing materials, device identifiers or personal notebook data in a PR.

Use the [local App Store Connect API commands](AppStoreConnect.md) for both
apps. Keep credentials on the release Mac. Run the read-only checks first.
Each write requires the applicable owner approval and its own explicit flag.

1. Develop on a feature branch and open a draft PR early once publication is
   authorized. Run automated checks on the PR's candidate commit.
2. For changes that affect the app, build Kin Dev from that candidate commit
   before merging, send it to internal TestFlight, and have the owner run
   iPhone QA on it, following
   [local release validation](LocalRelease.md) and [device QA](DeviceQA.md).
   Record the result against the exact commit and Kin Dev version/build. The
   owner uses this QA to decide whether the PR is ready to merge. Deferred
   checks remain explicitly deferred. Docs-only PRs can skip this step, not
   review or required checks.
3. Freeze code, assets, version/build and the reviewed notes. Kin and Kin Dev
   have separate version settings: setting Kin Dev's version/build for TestFlight
   does not change the App Store app. Before the last PR for a release merges,
   that PR (or a version-only PR merged before production testing) must set the
   production `Kin` target's `MARKETING_VERSION` to the new release version and
   `CURRENT_PROJECT_VERSION` to a build number App Store Connect has not used,
   with the matching expectation in `scripts/tests/test_dev_identity.py`. See
   [check the production version](LocalRelease.md#check-the-production-version).
   Merge only after
   the owner's approval and required checks, without bypassing branch protections. Recheck
   the resulting main commit: a squash merge creates a different SHA from the
   feature branch and from any archive built before that merge.
4. Archive a clean checkout of that exact main SHA for production Kin using existing authorized
   signing. Verify the archive's actual bundle identity, version/build, icon,
   privacy/entitlements and dSYM identity. Preserve the archive, dSYMs and a private
   build manifest binding source SHA/tree, toolchain, settings, artifact hashes,
   tests and any limitations. Do not substitute branch or squash SHAs in the record.
5. Validate with Apple, then upload only after the relevant authorization. Wait
   for processing with `status production`. Use `prepare` for the exact build
   and approved public notes, then verify the result with `store`.
   Validation, upload, submission and release are distinct operations.
6. Verify that storefront metadata, screenshots, and captions match the final
   candidate. Refresh stale screenshots from the candidate using only fictional
   data. Check Apple’s current [screenshot specifications](https://developer.apple.com/help/app-store-connect/reference/app-information/screenshot-specifications)
   for applicable display sizes. Review image order and captions in the
   Apple previews saved by `store --previews` before submission.
   Keep raw captures out of the source repo. Follow [device QA](DeviceQA.md)
   for accessibility and native-flow checks. Obtain the owner's final go/no-go
   identifying the build and public notes. Run the `submit` dry run and use
   `--approve-submit` only within that approval.
   **Always release automatically after approval:** set the version to
   **Automatically release this version** before submitting. This is the
   owner's standing choice, so don't ask about manual or scheduled release
   each time. Use another option only if the owner asks for it for a specific
   version. Use `store --require-distribution` to verify availability in the
   intended storefront independently of submission, approval and processing.
7. Only after App Store approval and actual public distribution are verified, prepare
   and publish the GitHub release from verified shipped provenance using
   [the repository release instructions](../scripts/RELEASING.md). Never infer a
   shipped archive SHA solely from the current main branch or version number.

For historical cleanup, preserve the original archive-source identity. If an
existing source tree is published through a connector that recreates commit
metadata, verify the remote tree exactly and record both SHAs honestly. An
identical file tree does not make two commit hashes identical. Do not replace a
submitted binary merely to make Git history appear to follow a newer protocol.
Record any historical uncommitted build-configuration patch and its scope in
private provenance; do not silently present an application-source commit as a
clean exact archive-source commit when those differ.
