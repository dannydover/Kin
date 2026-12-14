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
   scheme, version and build. Follow the [App Store Connect API guide](AppStoreConnect.md).
   Check the proposed build before running the suites. Use `dev` or `production`
   for `TARGET` and the checked-in build for `BUILD`.

   ```sh
   python3 scripts/app-store-connect.py builds "$TARGET" --check "$BUILD"
   ```

   Do not override the checked-in version or build locally.

   <a id="check-the-production-version"></a>**Check the production version.**
   Before running the production `Kin` suites on `main`, confirm the production
   target, not only Kin Dev, carries the new release version and an unused build:

   ```bash
   xcodebuild -project Kin.xcodeproj -scheme Kin -configuration Release -showBuildSettings 2>/dev/null | grep -E ' (MARKETING_VERSION|CURRENT_PROJECT_VERSION|PRODUCT_BUNDLE_IDENTIFIER) = '
   ```

   The bundle identifier must be `com.intriguingideas.Kin`, the version must be
   the release being prepared, and the build must be higher than every
   production build or upload returned by the API. If either still shows
   the previous release, update them in a PR and merge it before testing and
   archiving. Kin Dev's version/build (the `Kin Dev` scheme, `Dev`
   configuration) is separate and does not count.
2. On an isolated, fresh simulator with synthetic fixtures, run the full iOS
   unit/integration and UI suites for the scheme chosen in the table above,
   using Xcode's Test action or the commands in the README. Record the selected tests, completed
   result counts, failures, skips and simulator cleanup. A missing, partial,
   failed or skipped required result is not a pass. Prepare synthetic Contacts
   and Photos fixtures as the tests require; preserve all real user data. Native
   Photos/Contacts manual testing is required when the changes affect those
   flows. Do not claim physical device behavior from simulator results.

   For a newly created and booted synthetic-only simulator, seed its photo and
   grant Contacts to the relevant UI test runner and to the app under test
   before the suite. The runner creates the synthetic contacts; the app asks
   for Contacts access when an export reaches review, and without the grant
   that system prompt fails the Contacts export tests:

   ```sh
   python3 scripts/create-simulator-photo.py "$TMPDIR/kin-synthetic-photo.png"
   xcrun simctl addmedia "$SIMULATOR_ID" "$TMPDIR/kin-synthetic-photo.png"
   # Kin scheme:
   xcrun simctl privacy "$SIMULATOR_ID" grant contacts com.intriguingideas.KinUITests.xctrunner
   xcrun simctl privacy "$SIMULATOR_ID" grant contacts com.intriguingideas.Kin
   # Kin Dev scheme:
   xcrun simctl privacy "$SIMULATOR_ID" grant contacts com.intriguingideas.Kin.dev.uitests.xctrunner
   xcrun simctl privacy "$SIMULATOR_ID" grant contacts com.intriguingideas.Kin.dev
   ```

   Set `SIMULATOR_ID` to the UUID of the isolated simulator you created; delete
   only that simulator after the run and verify it is absent. The test runner's
   synthetic Contacts cleanup must also complete. Retain the finalized result
   bundle privately. The README contains example `xcodebuild` commands.

   The single serial command in the README takes over an hour for the UI
   suite. For a Kin Dev candidate, `scripts/dev-qa.py` runs the same tests in
   about 25 minutes without dropping any:

   ```sh
   scripts/dev-qa.py                 # full Kin Dev gate on the clean candidate commit
   scripts/dev-qa.py --only KinUITests/FamilyTreeUITests/testName   # focused pass
   ```

   It builds Kin Dev once, then runs the groups from
   `scripts/ci-test-shards.py` (`unit`, `ui-0` to `ui-3`) on four fresh
   simulators at a time, each seeded and granted as above and deleted
   afterwards. It checks that the UI groups equal the full UI test inventory
   and that each finalized result bundle contains exactly the selected tests,
   runs the unsigned Release build and `check-release.py` from step 3 alongside,
   and writes `summary.md` with passed, failed, skipped and not-run results
   kept separate. Results go to `~/Library/Developer/KinQA`, outside the
   repository. It never signs, archives, installs or uploads. Use `--jobs` to
   lower the number of simulators, and `--repo` to test another checkout.

   `testDeniedOrLimitedAccessLinksToKinSettings` skips unless Contacts is
   denied for the app and the runner has `KIN_TEST_CONTACT_SETTINGS=denied`.
   The script runs it that way on its own simulator (`simctl privacy revoke`
   and `TEST_RUNNER_KIN_TEST_CONTACT_SETTINGS`), so its one skip in the full
   groups is covered by that result.

   Some UI tests are sensitive to machine load. If a test fails in the full
   run, rerun it by itself with `--only` on the candidate and on `main`, and
   report all of those results; a pass on rerun does not erase the failure.

   While iterating on a PR, a focused pass on the tests for the changed area is
   enough between builds. Record it as a selected-test run, with the tests not
   selected listed as not run. Run the full Kin Dev gate on the final candidate
   commit before the build that goes to the owner's iPhone QA.
3. Build and validate the unsigned Release device app on Mac Studio using
   `scripts/build-unsigned-device.sh` and `scripts/check-release.py`. For a
   production candidate, also run the `Kin` scheme's simulator tests locally;
   skip them for a Kin Dev QA build. Record the outcome and toolchain. Keep all test results and build products private.
4. Archive **Kin Dev** from that candidate commit for TestFlight using the ordinary Xcode Archive
   action with its separate Dev bundle identifier and authorized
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

   Validate with Apple. Run the [upload dry run](AppStoreConnect.md#validate-and-upload)
   for `dev` and use `--approve-upload` only with the owner's approval.
5. After upload, check the exact version, build, processing, compliance and
   internal group availability via the API.

   ```sh
   python3 scripts/app-store-connect.py status dev "$VERSION" "$BUILD" --wait 1800
   ```

   If **Missing Compliance** appears, tell the owner which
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
   upgrade/device behavior, and obtain applicable approval before upload and
   submission. Release is automatic after App Review approval, as the
   [release protocol](ReleaseProtocol.md) says, so it needs no separate approval.

   **Encryption check: only when related code changed.** The export compliance
   declaration rests on the owner-approved basis that Kin uses only Apple system
   encryption. Recheck that basis only when the candidate changes
   encryption-related code since the last shipped release tag. Find out with:

   ```sh
   LAST=v2.2.0   # the most recent shipped production tag
   git diff --name-only "$LAST" HEAD -- Package.swift Package.resolved \
     '*.entitlements' '*Info.plist' '*.xcprivacy'
   git diff "$LAST" HEAD -- Kin.xcodeproj/project.pbxproj | grep -E \
     '^[+-].*(XCRemoteSwiftPackageReference|XCSwiftPackageProductDependency|\.framework|ITSAppUsesNonExemptEncryption)'
   git diff "$LAST" HEAD -- '*.swift' | grep -E \
     '^[+-][^+-].*(import (CryptoKit|CommonCrypto|Security|Network|CryptoTokenKit)|URLSession|SecKey|SecItem|CCCrypt|CC_SHA|SymmetricKey|NWConnection)'
   ```

   - **No output:** record “Encryption check not required: no
     encryption-related changes since `$LAST`” in the build record, and skip
     the rest of this check.
   - **Any output:** review it. Confirm that the app and its dependencies still
     use only Apple system encryption, and get a fresh owner determination if
     that basis changed. Then run the following on the exact archive, and stop
     if it fails:
     `python3 scripts/check-production-export-plist.py "/path/to/Kin.xcarchive" --expected false`.

   Use the [API upload and status commands](AppStoreConnect.md#validate-and-upload)
   for `production`, then follow the [production review steps](AppStoreConnect.md#prepare-production-and-submit-for-review).
   Verify actual App Store approval **and distribution** of the intended build
   with the [storefront check](AppStoreConnect.md#verify-distribution). TestFlight, processing and submission are not store
   distribution. Only then prepare/publish the GitHub release using
   [RELEASING.md](../scripts/RELEASING.md).
