# Release preparation protocol

Keep the README evergreen. Record each candidate's change list and public What's
New separately from private App Review notes and private verification evidence.
Never put signing materials, device identifiers or personal notebook data in a PR.

Use the [local App Store Connect API commands](AppStoreConnect.md) for both
apps. Keep credentials on the release Mac. Run the read-only checks first.
Each write requires the applicable owner approval and its own explicit flag.
Never use the owner's personal Kin installation for QA. Only Kin Dev with
fictional data may be tested on the owner's iPhone.

1. Develop on a feature branch and open a draft PR early once publication is
   authorized. Run automated checks on the PR's candidate commit.
2. For app changes, run the full `Kin Dev` suites on the final PR candidate
   and cover affected flows in the simulator. Follow [local validation](LocalRelease.md)
   and send that commit to internal TestFlight with owner approval. Give the
   owner a short, numbered [iPhone checklist](DeviceQA.md) in chat for changes
   that still need device testing. Record the tested commit and tree, Dev
   version/build, simulator results and owner feedback. Keep deferrals explicit.
   Docs-only PRs still need review and required checks.
3. Freeze code, assets, version/build and the reviewed notes. Kin and Kin Dev
   have separate version settings: setting Kin Dev's version/build for TestFlight
   does not change the App Store app. Before the last PR for a release merges,
   that PR (or a version-only PR merged before production testing) must set the
   production `Kin` target's `MARKETING_VERSION` to the new release version and
   `CURRENT_PROJECT_VERSION` to a build number App Store Connect has not used,
   with the matching expectation in `scripts/tests/test_dev_identity.py`. See
   [check the production version](LocalRelease.md#check-the-production-version).
   Merge only with owner approval and passing required checks. Respect branch
   protections. Record the exact resulting `main` commit and tree.
4. [Choose production tests](LocalRelease.md#production-test-scope) on that
   clean `main` commit. Compare its contents directly with the tested Kin Dev
   commit, including changes introduced by the merge. When the app and test
   inputs match and QA evidence is complete, run focused production checks
   for identity, launch, persistence and permissions. Run the full `Kin` suites
   if those inputs changed or the evidence is insufficient. A new squash SHA alone
   does not require repeating the suites.

   Always validate the unsigned Release build. Archive production Kin only
   from the verified `main` commit with authorized signing. Verify the
   archive's actual bundle identity, version/build, icon,
   privacy/entitlements and dSYM identity. Preserve the archive, dSYMs and a private
   build manifest binding source SHA/tree, toolchain, settings, artifact hashes,
   test scope, results and any limitations. Keep the Dev and production
   source records distinct.

   Starting with 2.3.1, verify a [populated simulator upgrade](DeviceQA.md#production-upgrade-and-hardware-checks)
   for every release before submission. Compare the merged candidate with
   the last shipped version. If storage, migrations and data protection are
   unchanged, retain Kin Dev iPhone QA and record production hardware checks
   as unverified. If any changed or the impact is unclear, also complete
   production upgrade and protection checks on a dedicated test iPhone.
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
