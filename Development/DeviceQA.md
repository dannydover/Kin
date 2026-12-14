# Device QA for a Kin release candidate

For changes that affect the app, run this QA on **Kin Dev**, installed from
internal TestFlight and built from
the PR's candidate commit, before that PR merges to `main`. The result decides
whether the PR is ready to merge. Checks that need the production app, such as
upgrading an existing notebook, are called out below and run on the production
candidate after the merge.

Prepare a numbered checklist for the actual candidate. Record version/build,
source commit, device and iOS version, expected behavior, and result. Separate
passed, failed, deferred and not run. Use fictional data. Never reset or
uninstall a real notebook for QA.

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
- **Storage and upgrades:** Verify the production candidate opens a populated
  notebook from the prior release with identities, relationships, notes and
  photos intact. Follow the [real lock/unlock protection checklist](../README.md#notebook-protection-and-device-validation)
  when applicable. Simulator evidence does not establish physical protection
  or upgrade behavior.
- **Storefront:** Compare screenshots, captions and accessibility declarations
  to the final design and verified behavior. Refresh stale images with
  fictional data, and review their order and previews.

Report failed or missing evidence before submission. An owner-approved
exception applies only to the named build and does not convert a skipped,
failed or simulator-only check into a physical pass.
