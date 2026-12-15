# Device QA for a Kin release candidate

**Never use the owner's personal Kin installation or notebook for QA.**
On the owner's iPhone, use only **Kin Dev** with fictional data. Never
install a production Kin beta there, including through TestFlight. Never
open, update, replace, reset or uninstall personal Kin for testing. Never
copy personal data or backups into fixtures. This rule has no exceptions.

## Kin Dev before merge

For app changes, test the PR's candidate commit through internal TestFlight.
The owner's Kin Dev results inform the merge decision. Run the
[production upgrade checks](#production-upgrade-and-hardware-checks) separately
after merge.

Cover affected flows and nearby regressions in the simulator first. Use
the checks below to plan coverage. Give the owner a short, numbered checklist
in chat with only the actions and expected results that still need an iPhone,
the installed build or owner judgment. Keep required device checks.

Record the version/build, commit, device and iOS version, expected behavior
and result privately. Distinguish passed, failed, deferred and not run.
Keep all test data fictional.

1. Add or edit a sample person. Check that Cancel does not save, then save
   and reopen after relaunch. Confirm list membership and any affected links
   or shared pets.
2. At standard and largest accessibility text sizes, inspect wrapping, clipping
   and hit targets, including after scrolling. Check VoiceOver labels, focus,
   navigation and dismissal on iPhone. Check dark appearance and transitions
   on affected screens. An audit warning and device reproduction are separate.
3. Check that the installed build and icon match the intended candidate.
   Kin Dev internal testing does not verify the production upgrade or binary.

## Add checks when relevant

- **App switcher** — Open a fictional profile, then repeat with an unsaved
  edit and the keyboard visible. From each screen, swipe up and pause to
  open the switcher directly. The Kin card should hide all notebook details.
  Check the card again after going Home. Return to Kin, confirm the same
  screen and draft are intact, then cancel and verify the original record.
- **Contacts and Photos:** Test the native picker or export on a test device
  when the affected flow, permissions, handling or iOS behavior changes.
  Include denial or limited access, review, Cancel, save and reopen as
  applicable. For export, confirm the destination and unselected fields,
  and verify a repeated export does not create a duplicate.
- **Storefront:** Compare screenshots, captions and accessibility declarations
  to the final design and verified behavior. Refresh stale images with
  fictional data, and review their order and previews.

## Production upgrade and hardware checks

Starting with **2.3.1**, apply this rule to every release, regardless of
version number. Compare the last shipped production source with the exact
merged `main` candidate. Review the full change for effects on **storage,
migrations or data protection**, including schema, notebook and photo
locations, save and recovery behavior, entitlements and protected-data
handling during lock and unlock. Record both revisions and the reasons
for the decision. The [Kin Dev comparison](LocalRelease.md#production-test-scope)
determines simulator suite coverage separately.

### In-place simulator upgrade

Run this before submission even if the full simulator suites passed. Build
both revisions for the simulator using the `Kin` scheme and `Release`
configuration. Verify both use `com.intriguingideas.Kin`.

1. Install the previous release on a fresh, isolated simulator. Populate
   its normal notebook with fictional people, relationships, notes and
   photos. Record the expected contents.
2. Quit Kin and install the candidate over it on the same simulator.
   Preserve the app container. Never uninstall, reset or reseed between
   versions.
3. Verify the same records, identities, links, notes and photos survived.
   Save an edit, terminate and relaunch. Verify the edit persisted and
   unrelated data stayed intact. Record versions, builds and results.
   Stop and investigate missing data, an empty notebook or a failed save.

### When a dedicated test iPhone is required

- **All three areas unchanged** — A passing simulator upgrade and completed
  Kin Dev iPhone QA satisfy the upgrade and device requirements. No production
  iPhone test or per-build waiver is needed. Record the physical production
  upgrade and lock/unlock protection as **not run — unverified**.
- **Any area changed or uncertain** — Also verify the in-place production
  upgrade with a populated fictional notebook on a dedicated, passcode-protected
  test iPhone. Complete the [device protection checklist](../README.md#notebook-protection-and-device-validation)
  there, including actual lock/unlock and recovery. Obtain approval before
  installation. If no suitable device is available, stop before submission
  and report the blocker. The owner's phone is never a fallback.

Keep simulator, Kin Dev and production hardware results separate. Report
failed or missing required checks before submission. Any owner-approved
exception applies only to the named build. It cannot authorize personal Kin
testing or turn unverified behavior into a pass.
