# Local release validation

GitHub's required `validate` check covers the repository/privacy guard, Python
script tests and simulator-free Swift Core tests. It does not run the iOS
simulator suites or compile a Release app. Run those checks on Mac Studio for
the exact candidate source and record their results before device QA or release.
A smaller passing gate does not invalidate prior failures or establish native
UI behavior. See [Device QA](DeviceQA.md) for checks that need a device.

Run steps 1–5 on the final app PR candidate. After merge, run step 6 on
the exact clean `main` commit chosen for production.

| Stage | Simulator testing |
| --- | --- |
| Final PR candidate | Full `Kin Dev` unit, integration and UI suites. Record `Kin` suites as not run. |
| Merged production candidate | [Focused production checks](#production-test-scope) when inputs match and QA evidence is complete. Otherwise run the full `Kin` suites and the Release startup check. |

Both stages require an unsigned Release build and `check-release.py`.
The `Kin` scheme tests in Debug. Its archive uses Release.

1. Freeze and review the candidate. Check out the exact PR commit for Kin Dev
   or the exact merged `main` commit for production. Confirm
   `git status --porcelain` is empty and record `git rev-parse
   HEAD`, the source tree, Xcode version and build, installed SDK/runtime,
   scheme, version and build. Follow the [App Store Connect API guide](AppStoreConnect.md).
   Check the proposed build before running the suites. Use `dev` or `production`
   for `TARGET` and the checked-in build for `BUILD`.

   ```sh
   python3 scripts/app-store-connect.py builds "$TARGET" --check "$BUILD"
   ```

   Do not override the checked-in version or build locally.

   <a id="check-the-production-version"></a>**Check the production version.**
   Before production checks on `main`, confirm that the `Kin` target has the
   planned marketing version and an unused production build number.

   ```bash
   xcodebuild -project Kin.xcodeproj -scheme Kin -configuration Release -showBuildSettings 2>/dev/null | grep -E ' (MARKETING_VERSION|CURRENT_PROJECT_VERSION|PRODUCT_BUNDLE_IDENTIFIER) = '
   ```

   The bundle identifier must be `com.intriguingideas.Kin`, the version must be
   the release being prepared, and the build must be higher than every
   production build or upload returned by the API. If either still shows
   the previous release, update them in a PR and merge it before testing and
   archiving. Kin Dev's version/build (the `Kin Dev` scheme, `Dev`
   configuration) is separate and does not count.
2. Run the full `Kin Dev` suites on fresh isolated simulators using synthetic
   fixtures. Use the same isolation and reporting rules for production tests
   in step 6. Record test selections, completed counts, failures, skips and
   simulator cleanup. Require a confirmed pass for each required result.
   Prepare synthetic Contacts and Photos fixtures as needed. Preserve real
   user data. Manually test native Contacts and Photos when changes affect
   those flows. Do not claim physical device behavior from simulator results.

   Before a full suite, seed the new simulator with a synthetic photo and grant
   Contacts to the runner and app for the selected scheme. This lets the runner
   create synthetic contacts and the app reach export review.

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

   If a Kin Dev test fails in the full run, rerun it by itself with `--only`
   on the candidate and on `main`. Retain the failure and both results.

   While iterating on a PR, a focused pass on the tests for the changed area is
   enough between builds. Record it as a selected-test run, with the tests not
   selected listed as not run. Run the full Kin Dev gate on the final candidate
   commit before the build that goes to the owner's iPhone QA.
3. Build and validate the unsigned Release device app on Mac Studio.
   `scripts/dev-qa.py` runs this step for the full Dev suites. Repeat it on
   the exact production commit in step 6. Record the outcome and toolchain
   and keep results and build products private.

   ```sh
   scripts/build-unsigned-device.sh
   python3 scripts/check-release.py DerivedData/Build/Products/Release-iphoneos/Kin.app
   ```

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

   Give the owner a short, numbered [iPhone checklist](DeviceQA.md) in chat.
   Cover changes that still need the installed build, physical hardware or
   owner judgment. Record results against the PR commit and build. The owner
   decides whether to merge.
6. For production, check out the exact merged `main` commit. Repeat step 1
   for `production`, run the [production checks](#production-test-scope)
   and repeat step 3. Resolve failures before archiving. Record the test
   selection and reason alongside both commits and trees.

   With the applicable approval, archive that clean Release source. Verify
   the signed archive’s production bundle, version/build, icon, privacy
   manifest, signature, entitlements and matching dSYMs. Retain the archive,
   dSYMs and private evidence.

   Before submission, run the [in-place simulator upgrade](DeviceQA.md#production-upgrade-and-hardware-checks)
   regardless of which simulator suites ran. Set `LAST` to the verified tag
   of the last shipped production release. Review `git diff "$LAST" HEAD`
   for storage, migration or data protection changes to decide whether
   a dedicated test iPhone is required. Never use personal Kin for QA.

   Obtain separate approvals for upload, metadata and submission. Keep release
   automatic after App Review approval per the [release protocol](ReleaseProtocol.md).

   **Encryption check: only when related code changed.** The export compliance
   declaration rests on the owner-approved basis that Kin uses only Apple system
   encryption. Recheck that basis only when the candidate changes
   encryption-related code since the last shipped release tag. Find out with:

   ```sh
   : "${LAST:?Set LAST to the last shipped production tag}"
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

## Production test scope

### Compare the actual inputs

Use the full SHA from the Kin Dev build record as `TESTED_SHA`. Confirm the
recorded tree, version/build, successful full simulator results and owner
iPhone QA for that candidate. Compare both endpoints, including any changes
from other PRs or conflict resolution. A three-dot diff can miss changes on
`main`.

```sh
git status --porcelain
git rev-parse HEAD 'HEAD^{tree}' "$TESTED_SHA^{tree}"
git diff --no-renames --name-status "$TESTED_SHA" HEAD
git diff --no-renames "$TESTED_SHA" HEAD
```

Stop if the checkout is dirty or the production SHA differs from the one
selected for release. If the tested SHA or comparison cannot be verified,
use the full suites. Review every difference. Documentation and
release tooling changes that cannot affect the app or tests are compatible
with focused checks. Include inputs outside `Kin/` such as resources, project
settings, schemes, dependencies, plists, entitlements, generated files,
tests and fixtures. Account for toolchain changes.

- **Equivalent inputs and complete QA** — Run the focused checks below.
- **Changed inputs or insufficient evidence** — Run the full `Kin` unit,
  integration and UI suites on this commit using the [README command](../README.md#open-build-and-test)
  and the fixture setup in step 2. Run the denied Contacts and Release
  startup checks below separately. Cover new production-only behavior and
  revisit affected device checks with the owner. A full run cannot replace
  missing owner approval or resolve an outstanding QA failure by itself.

### Focused production checks

Step 1 verifies production identity and build availability. Step 3 checks
that the compiled app uses the production bundle and icon and excludes debug
fixtures. Use a fresh synthetic-only simulator for each row. For a full `Kin`
run, count the granted Contacts test from the suite if it passed.
`scripts/dev-qa.py` targets Kin Dev only.

| Scheme and configuration | Test | Verify |
| --- | --- | --- |
| `KinReleaseStartup` · Release | `KinUITests/KinUITests/testNormalColdLaunchOpensNotebookAndPreservesSavedPerson` | Cold launch, save, terminate, reopen the same person in the normal notebook. |
| `Kin` · Debug | `KinUITests/ContactExportUITests/testCreateOnceAndReviewTheSameContactOnRelaunch` | Grant Contacts to Kin and its runner per step 2. Verify the same synthetic contact updates after relaunch and cleanup succeeds. |
| `Kin` · Debug | `KinUITests/ContactExportUITests/testDeniedOrLimitedAccessLinksToKinSettings` | Deny Contacts to Kin. Verify the Settings link opens Settings. |

For each row set `SCHEME`, `CONFIGURATION` and `TEST_ID` from the table.
Set `SIMULATOR_ID` to the isolated device and `RESULT` to a unique private
`.xcresult` path outside Git. Only for the denied case, run
`xcrun simctl privacy "$SIMULATOR_ID" revoke contacts com.intriguingideas.Kin`
and prefix `xcodebuild` with `TEST_RUNNER_KIN_TEST_CONTACT_SETTINGS=denied`.

```sh
xcodebuild -project Kin.xcodeproj -scheme "$SCHEME" -configuration "$CONFIGURATION" \
  -destination "platform=iOS Simulator,id=$SIMULATOR_ID" -parallel-testing-enabled NO \
  -collect-test-diagnostics never -resultBundlePath "$RESULT" \
  -only-testing:"$TEST_ID" test CODE_SIGNING_ALLOWED=NO
```

Verify each selected test actually passed in its finalized result bundle.
Stop and investigate any failure, missing result or unexpected skip. If
equivalence is in doubt, expand to the full suites. Record unselected tests
as not run. Keep simulator and signed production evidence separate.
