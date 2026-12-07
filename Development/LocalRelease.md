# Local release validation

GitHub's required `validate` check covers the repository/privacy guard, Python
script tests and simulator-free Swift Core tests. It does not run the iOS
simulator suites or compile a Release app. Run those checks on Mac Studio for
the exact candidate source and record their results before device QA or release.
A smaller passing gate does not invalidate prior failures or establish native
UI behavior. See [Device QA](DeviceQA.md) for checks that need a device.

For changes that affect the app, steps 1 to 5 run on the PR's candidate commit
before it merges: they produce the
Kin Dev internal TestFlight build that the owner tests on an iPhone to decide
whether the PR is ready to merge. Step 6 is the production build, and runs only
after that merge, from the exact `main` commit.

The UI suite runs serially and takes about an hour per scheme on Mac Studio, so
run only the scheme that matches the build being produced:

| Candidate | Full unit and UI suites | Not required |
| --- | --- | --- |
| Kin Dev QA build for a PR, before merge | `Kin Dev` scheme only | `Kin` scheme suites |
| Production candidate on exact `main` | `Kin` scheme | — |

For a Kin Dev QA build, record the `Kin` scheme suites as **not run**, not as
passed. The unsigned Release build and `check-release.py` in step 3 still apply;
they take minutes. A Dev-only run does not establish the production scheme's
behavior: the `Kin` scheme suites must pass on the exact `main` commit before
the production archive in step 6.

1. Freeze and review the candidate. Check out the PR's exact candidate commit,
   confirm `git status --porcelain` is empty and record `git rev-parse
   HEAD`, the source tree, Xcode version and build, installed SDK/runtime,
   scheme, version and build. Confirm the proposed build number in App Store Connect. Do not override the
   checked-in version locally.
2. On an isolated, fresh simulator with synthetic fixtures, run the full iOS
   unit/integration and UI suites for the scheme chosen in the table above,
   using Xcode's Test action or the commands in the README. Record the selected tests, completed
   result counts, failures, skips and simulator cleanup. A missing, partial,
   failed or skipped required result is not a pass. Prepare synthetic Contacts
   and Photos fixtures as the tests require; preserve all real user data. Native
   Photos/Contacts manual testing is required when the changes affect those
   flows. Do not claim physical device behavior from simulator results.

   For a newly created and booted synthetic-only simulator, seed its photo and
   grant Contacts only to the relevant UI test runner before the suite:

   ```sh
   python3 scripts/create-simulator-photo.py "$TMPDIR/kin-synthetic-photo.png"
   xcrun simctl addmedia "$SIMULATOR_ID" "$TMPDIR/kin-synthetic-photo.png"
   xcrun simctl privacy "$SIMULATOR_ID" grant contacts com.intriguingideas.KinUITests.xctrunner
   # For the separate Kin Dev UI runner, use:
   xcrun simctl privacy "$SIMULATOR_ID" grant contacts com.intriguingideas.Kin.dev.uitests.xctrunner
   ```

   Set `SIMULATOR_ID` to the UUID of the isolated simulator you created; delete
   only that simulator after the run and verify it is absent. The test runner's
   synthetic Contacts cleanup must also complete. Retain the finalized result
   bundle privately. The README contains example `xcodebuild` commands.

   The single serial command in the README takes about an hour for the UI
   suite. To shorten it without dropping tests, build once and run the groups
   from `scripts/ci-test-shards.py` (`unit`, `ui-0` to `ui-3`) two at a time,
   each on its own fresh simulator prepared as above:

   ```sh
   xcodebuild -project Kin.xcodeproj -scheme 'Kin Dev' -configuration Dev \
     -destination 'generic/platform=iOS Simulator' -derivedDataPath DerivedData \
     build-for-testing CODE_SIGNING_ALLOWED=NO

   # For each group, with RUNFILE set to the .xctestrun in DerivedData/Build/Products:
   xcodebuild -xctestrun "$RUNFILE" \
     -destination "platform=iOS Simulator,id=$SIMULATOR_ID" \
     -parallel-testing-enabled NO -collect-test-diagnostics never \
     -resultBundlePath "$RESULTS/$GROUP.xcresult" \
     $(python3 scripts/ci-test-shards.py "$GROUP") test-without-building
   ```

   Keep Xcode's own parallel testing off; the parallelism is separate commands
   on separate simulators. The four UI groups together must equal the full UI
   test inventory, and each finalized result bundle must contain exactly the
   selected tests: check both, for example with
   `scripts/ci-test-shards.py <group> <summary.json> <tests.json>`. Run the
   groups one at a time if fixtures interfere. A sharded run counts as the full
   suite only when every group finished; report a missing group as not run.

   `testDeniedOrLimitedAccessLinksToKinSettings` skips where Contacts is
   granted. Run it by itself on a fresh simulator without the Contacts grant
   and record that result in place of the skip.

   While iterating on a PR, a focused pass with `-only-testing` on the tests
   for the changed area is enough between builds. Record it as a selected-test
   run, with the tests not selected listed as not run. Run the full Kin Dev
   suite on the final candidate commit before the build that goes to the
   owner's iPhone QA.
3. Build and validate the unsigned Release device app on Mac Studio using
   `scripts/build-unsigned-device.sh` and `scripts/check-release.py`. For a
   production candidate, also run the `Kin` scheme's simulator tests locally;
   skip them for a Kin Dev QA build. Record the outcome and toolchain. Keep all test results and build products private.
4. Archive **Kin Dev** from that candidate commit for TestFlight using the ordinary Xcode Archive
   action and Organizer, with its separate Dev bundle identifier and authorized
   Dev distribution profile. Verify signed identity and entitlements preserve
   its separate sandbox; never install a Dev artifact over production Kin. Keep
   the archive and dSYMs privately, together with a short record binding exact
   source SHA/tree, Xcode, scheme, bundle, version/build and validation results.
   Verify existing signing access and the signed archive. Upload requires separate
   approval and review of internal TestFlight settings.

   The App Store distribution signature has debugging disabled and may contain
   Apple's `beta-reports-active` entitlement. Validate its signed entitlements
   with `scripts/check_dev_entitlements.py`, passing a private plist extracted
   with `codesign --display --entitlements :-` and the reviewed team identifier.
   This distribution check permits either no explicit keychain access groups or
   only the exact Dev app group; it rejects shared and unexpected entitlements.
   `scripts/check-dev-app.py --require-signed` is a separate development-install
   check and intentionally requires a development profile with debugging enabled.
5. After upload, check the exact version and build in App Store Connect under
   **TestFlight**. Verify that processing has completed, check for **Missing
   Compliance**, and confirm that the build is available to the intended
   internal testers. If **Missing Compliance** appears, tell the owner which
   build needs an export compliance declaration. Leave the declaration to the
   owner and recheck the status after they complete it. If App Store Connect
   cannot be checked, report availability as unverified.

   Install the available Kin Dev build via TestFlight and complete
   the candidate-specific numbered [Kin Dev QA plan](DeviceQA.md). Include persistence and
   regression checks where relevant. Document the result against the exact
   commit and build on the PR. The owner decides from this QA whether the PR is
   ready to merge. Dev QA does not establish production Release signing, existing-data
   upgrade or the final production binary's behavior.
6. For production, after the PR has merged, check out the exact `main` commit.
   A squash merge creates a different SHA from the commit Kin Dev was built
   from, so recheck it as the [release protocol](ReleaseProtocol.md) requires.
   Separately archive the reviewed exact-main Release source,
   preserve its archive/dSYMs and evidence, verify identity, version/build and
   upgrade/device behavior, and obtain applicable approval before upload,
   submission and release. Before upload, verify that the app and its dependencies
   still use encryption on the owner-approved basis (Apple system encryption only).
   If that basis changes, obtain a fresh determination before relying on the
   declaration. Run the following on the exact archive and stop if it fails:
   `python3 scripts/check-production-export-plist.py "/path/to/Kin.xcarchive" --expected false`.
   Verify actual App Store approval **and distribution**
   of the intended build. TestFlight, processing and submission are not store
   distribution. Only then prepare/publish the GitHub release using
   [RELEASING.md](../scripts/RELEASING.md).
