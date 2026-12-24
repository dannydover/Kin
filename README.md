# Kin

Kin is a local notebook for remembering your people: names, ages, relationships,
and the little details worth keeping.

For contributors and coding assistants, start with [AGENTS.md](AGENTS.md) and the
[cross-agent contributor guide](Development/ContributorHandoff.md).

## Requirements

This checkout contains the family notebook implementation, its shared Xcode
scheme, and unit/integration tests. It targets **iPhone only, iOS 26 or later**,
using **Xcode 27, the Swift 6.4 compiler, and Swift 6 language mode**.

## App features

- One authoritative Person with a stable identity, optional names, gender, notes,
  optional protected adult photo, and unknown, exact, or estimated birth information.
- Each profile starts with initials or an eligible photo, the person's name and
  any known age and connections. Saved facts and notes appear above Family.
  Tap a name to open a relative's profile. Use the pencil to edit the relationship,
  or **Edit relationship** below the name at accessibility text sizes.
  Add, compare and family tree actions each fill a row in their section.
- Independent Friend, Family, and Colleague connections under Your connection.
  Optional connection labels are independent of the explicit Show on main list choice.
  Direct additions start listed; relationship-based additions start unlisted. All people,
  available from the navigation menu, provides searchable recovery for unlisted
  entries and disconnected profiles. Main list is the default menu view; About
  is available in the same menu.
- Explicit parent links (biological, adoptive, step, unspecified) and mutual partner
  links (current, former, unknown), with reuse of existing people or atomic create/link.
  New partner links default to Current; explicit Former/Unknown choices are retained.
  Link an existing person opens a separate searchable list populated immediately.
  Tapping a person opens an unsaved relationship editor with Save/Cancel; duplicate
  names include notebook references. Relationship details follow Create and Link.
  Add parent is available on every profile, in the Family section alongside
  the other eligible add commands. Reuse a person or create/import one
  through the shared editor. The selected person is the parent of the open profile.
  Multiple explicit parents are allowed. Removing a relationship keeps both people.
- Record multiple pets in a person's profile. Choose a species, then optionally
  record an exact birthday or a life-stage estimate for a dog (Puppy, Middle-aged,
  Elderly) or cat (Kitten, Middle-aged, Elderly). Other species support an exact or
  unknown birthday. Kin can suggest an editable gender for a new pet based on its
  name. Use **Belongs to** to keep a pet on one profile or share one record with
  selected people. Dogs, cats and turtles default to family sharing when there’s
  one clear family or no one is linked yet; other pets start on one profile.
  Review the names before saving. Editing a shared pet updates every selected
  profile. Linking a new parent or current
  partner adds them to existing family pets, but never to pets kept for one
  person. Unlinking a relationship doesn’t remove an existing pet share.
  Older one-person pets stay on their current profile unless you change sharing.
- Filter the selected people list by All, Friend, Family or Colleague alongside
  name search. All includes visible people without a category; filters do not
  change records or list inclusion.
- The Main list shows known ages beside names, including (42) for adults,
  (1 yo) for children and (3 months) for babies. Estimates keep the ~ marker.
  Cards preview up to four explicitly linked children with school grades when available.
- Exact birthdays show completed calendar months before the first birthday, with
  “Less than 1 month” for newborns, then years. Estimates retain their precision.
- A fresh Add child draft suggests the source person's surname once; it can be
  edited or cleared without changing any saved person.
- New-person name entry can suggest an editable gender from a bundled offline
  name lookup. Choosing any gender, including Unspecified, keeps that choice for
  the draft. Existing people's gender is never re-inferred. Contacts review shows
  the editable proposal for new people alongside the imported name.
- Shared Add/Edit workflows, one-time Contacts imports, and explicit Save/Cancel.
  Review eligible Contacts photos before importing; reviewed age and explicit
  photo choices retain the same established-adult rules.
- Record optional allergies for a child. Saved text appears on the child's
  profile and in the parent's Family section, and stays in Kin.
- Export a saved person to Apple Contacts from their editor after reviewing the
  fields and account. An eligible photo is opt-in; the destination account may
  sync the card. See [supported fields and account rules](Development/ContactsExport.md).
- Open Data Management from the navigation menu to delete all people, with a scope explanation and separate
  destructive confirmation. Includes unlisted people and their relationships, notes,
  pet records, and managed photos; keeps settings, Contacts and external copies/backups. Cancel
  or dismiss before confirmation changes nothing. This action does not export anything and cannot be undone in Kin.
- Local Core Data SQLite storage with Complete Protection and failure recovery.
- Adaptive system controls and accessibility labels, including larger text.

Leave an unknown first name blank. Kin shows “Katie’s child” for her only
known child or “Katie’s second child” when there are siblings. Each parent’s
profile counts all their children, including those with names. The child’s
profile and All people use “Child of Alex and Katie” or “First child of Alex
and Katie” when both parents are known, counting only their shared children.
Kin updates the order from ages, oldest first. Use Edit relationship to
correct the order for one parent or switch back to Automatic.
Without a named parent, a label such as “Child 3” uses the notebook reference.
Entering a first name replaces the label everywhere and keeps all links and details.

Top-level additions save without a connection label and open the saved profile.
Linked additions start unlisted. Use Show on main list in a linked draft or saved
profile to include that person on the Main list. Changing categories never changes inclusion.
The toggle explains: “Show this person on the main list.”
Legacy payloads without the optional inclusion field retain their previous
category-based visibility. Opening them does not rewrite records or reset data.
Profiles with a recorded current age under 16 hide partner and child rows
and their add controls. Parent links and Add parent remain visible. All stored
links remain intact. Unknown ages are not assumed to be under 16. This display
rule is separate from the adult-photo requirement.

Estimated ages use a native scrollable wheel from 0 to 120 in a compact sheet,
with a larger sheet at accessibility text sizes. Done applies the chosen age to
the draft; Cancel or dismissing the wheel preserves the prior value. A new estimate
requires a deliberate age choice, including zero, before Save is enabled.
Age corrections requiring photo removal present explicit Cancel and Remove photo
and save actions. Cancel keeps the correction as an unsaved draft. Person deletion
and relationship removal also have visible Cancel actions.
Estimates retain the entered age and civil as-of date. The displayed ~age advances
on each as-of anniversary; no birthday is fabricated or persisted. Grades use the
existing September school-year convention and are explicitly approximate, especially
for estimates. Photos require both the displayed age and the youngest age represented
by an estimate to be at least 18. Unknown ages cannot import, store, or display photos.
Changing an age to an ineligible value requires confirmation before removing the
existing photo; canceling the editor preserves the saved age and photo.

Contacts imports use the native single-contact picker without requesting address-book
access. Every selection opens an import review before changing the person draft.
A complete valid birthday imports as an exact civil date; alternate-calendar dates
use their recorded calendar, era, and leap-month information. Incomplete, ambiguous,
invalid, or future dates ask for birth information using the same exact/estimated
controls. Yearless birthdays remain in Contacts; Kin never fills in a year.

The review identifies the current draft and selected contact. For a new person,
Import and Save saves the reviewed name, age, eligible photo and any selected
relationship together, without requiring a connection label. A direct import opens
the saved profile. For an existing person, Import applies reviewed information to
the editor and a separate Save commits it. Confirmed import replaces names and
applies the reviewed birth information and photo
while retaining the same Person identity, notes and existing relationships. If an existing
person’s selected contact has no usable birthday, review keeps the current exact birthday
or estimated age, including unsaved corrections, unless you explicitly change it.
New-person review also lets you edit optional connection labels. Keeping an existing age
does not establish adulthood for the selected contact: including its photo requires
explicit confirmation and still follows the age gate. Continue without importing photo
uses the reviewed age and clears any previous draft photo. Cancel preserves the entire prior draft.
Photo properties are accessed only after the selected or explicitly confirmed birth
information establishes safe adulthood. No contact photo is read for unresolved or
minor ages. Imported edits still require Save, and stored adult-photo removal retains
its explicit age-correction confirmation.

Removing a relationship preserves both people. Deleting a person removes their
incident links, photo, and personal pets, never another person. Shared pets stay
on their remaining profiles. Duplicate/self links and parentage
cycles are rejected. Kin works out relatives such as siblings and cousins from
recorded parent links. A current partner’s parents and siblings, and a sibling’s
current partner, also appear as in-laws. Children of your current partner’s
siblings use the same niece and nephew labels as your own siblings’ children.
These labels update with the links and never add parentage or change anyone’s
records.

Future features and proposals are tracked in [GitHub issues](https://github.com/dannydover/Kin/issues).
An issue is a proposal or work item, not a release commitment.

Name suggestions use recorded sex associations from U.S. Social Security
Administration applications, not individual identity. They require no runtime
network or AI service and never log entered names. The public dataset is CC0;
SSA does not endorse Kin. See [source provenance and reproducible generation](Development/DataSources/SSA.md).

## Open, build, and test

Use a Mac with Xcode 27 and an installed iOS 26 or newer iPhone simulator runtime.
Use a macOS version supported by your Xcode installation. Select Xcode's developer directory
explicitly if Command Line Tools or another Xcode is your system default:

```sh
git clone https://github.com/dannydover/Kin.git
cd Kin
export DEVELOPER_DIR=/Applications/Xcode.app/Contents/Developer
open Kin.xcodeproj
```

In Xcode, select the shared **Kin** scheme and an available **iPhone simulator**.
Use **Product > Build**, **Product > Run**, or **Product > Test**. The shared
scheme includes KinTests unit/integration tests and UI regressions
covering unlisted recovery, canceled edits, naming later, shared partner reuse,
unlinking, deletion, and process relaunch.

```sh
# Core-only package suite; no external packages.
scripts/test-core.sh

# Full suite, including UIKit Contacts/photo integration tests.
xcodebuild -project Kin.xcodeproj -scheme Kin \
  -destination 'platform=iOS Simulator,name=iPhone 17,OS=27.0' \
  -derivedDataPath DerivedData -parallel-testing-enabled NO \
  -collect-test-diagnostics never test CODE_SIGNING_ALLOWED=NO

# Compile a Release build for iPhone without provisioning or signing.
scripts/build-unsigned-device.sh
```

Use a matching installed simulator name and OS in the test destination. iOS 26
compatibility testing is separate from iOS 27 simulator testing; the deployment
target remains iOS 26.0. An unsigned device build is a compilation check and
cannot be installed as a signed app. For physical testing, follow the
[device rules](Development/DeviceQA.md) and keep signing materials out of Git.

Debug-only `--kin-preview empty` uses an empty in-memory notebook. UI regression
launches use `--kin-test-notebook` followed by a generated UUID to create a separate
persisted test notebook; relaunching with the same token reuses only that test store.
Both routes are omitted from Release. Run tests in a fresh isolated simulator.
Never use a personal Kin installation or notebook for QA.

Before the full suite, grant Contacts in that isolated simulator to the UI test
runner, which creates the synthetic Contacts, and to Kin, so the export tests are
not stopped by the system permission prompt:
`xcrun simctl privacy <simulator-id> grant contacts com.intriguingideas.KinUITests.xctrunner`
and `xcrun simctl privacy <simulator-id> grant contacts com.intriguingideas.Kin`.
Importing uses the selection-only picker and needs no permission; Kin asks for
Contacts access only when an [export](Development/ContactsExport.md) reaches
review. The runner creates and removes its own adult, minor, and birthday-free
cards; never grant this fixture access against a personal Contacts store.

## Separate Kin Dev app

The shared **Kin Dev** scheme uses the **Dev** configuration, display name
**Kin Dev**, bundle identifier `com.intriguingideas.Kin.dev`, and a blue blueprint
icon. The **Kin** scheme uses `com.intriguingideas.Kin` and the layered production
icon. Both apps can coexist with separate ordinary app storage. There are no
shared App Groups, custom Keychain groups, iCloud/CloudKit containers, extensions
or backend accounts in this project.

| Kin | Kin Dev |
| --- | --- |
| <img src="Kin/Assets.xcassets/AppIcon.appiconset/AppIcon.png" width="96" alt="Kin two-disc K icon"> | <img src="Kin/Assets.xcassets/AppIconDev.appiconset/AppIcon.png" width="96" alt="Kin Dev blueprint two-disc K icon"> |

The production icon uses [native layered artwork](Kin/Kin.icon/icon.json); the
Dev icon uses a separate asset catalog. [Artwork sources and preparation](Development/IconDesign/README.md)
keep the outlined design and licensing reviewable. iOS applies its own icon mask.

```sh
# Compile Kin Dev without signing, provisioning, or installation.
xcodebuild -project Kin.xcodeproj -scheme 'Kin Dev' -configuration Dev \
  -destination 'generic/platform=iOS' -derivedDataPath DerivedData \
  build CODE_SIGNING_ALLOWED=NO
python3 scripts/check-dev-app.py DerivedData/Build/Products/Dev-iphoneos/Kin.app

# Run the Dev suite on a fresh synthetic-only simulator with fixtures prepared.
xcodebuild -project Kin.xcodeproj -scheme 'Kin Dev' -configuration Dev \
  -destination 'platform=iOS Simulator,name=iPhone 17,OS=27.0' \
  -derivedDataPath DerivedData -parallel-testing-enabled NO \
  -collect-test-diagnostics never test CODE_SIGNING_ALLOWED=NO

# Repository/configuration guards inspect staged content.
python3 -m unittest discover -s scripts/tests -v
python3 scripts/check-repository.py
```

For Dev fixture setup, grant Contacts to the runner
`com.intriguingideas.Kin.dev.uitests.xctrunner` and to Kin Dev,
`com.intriguingideas.Kin.dev`; `scripts/dev-qa.py` does both. Seed a synthetic
Photos fixture with `scripts/create-simulator-photo.py` and `xcrun simctl addmedia`
on the isolated simulator as described in [local validation](Development/LocalRelease.md).

Signed device work requires an already authorized certificate/profile for the
specific bundle identifier. Verify the compiled identity before installation.
Never replace App Store Kin with a Dev build. On the owner's iPhone, test
only Kin Dev with fictional data. Never use personal Kin for QA.
[Development instructions](Development/README.md) cover
isolation, signing checks and installation. Follow the [device QA plan](Development/DeviceQA.md)
for physical checks. Simulator tests cannot establish physical lock/unlock
behavior, VoiceOver speech or final device icon appearance. Keep versioned
release notes and verification results outside this README.

## Continuous integration

[Build and test](.github/workflows/ci.yml) runs repository privacy checks, Python
script tests and simulator-free Swift Core tests on pull requests and main. The
required `validate` check passes only when those checks pass. iOS simulator
unit, integration and UI tests, and Release/device builds, run on Mac Studio as
part of [local release validation](Development/LocalRelease.md). A passing
GitHub check alone does not establish those local results or device QA.

The package has no external dependencies or `Package.resolved`. When dependencies
are introduced, commit the generated app lockfile for reproducible resolution.

The independent [source-only release draft](.github/workflows/draft-release.yml)
is used only after the exact shipped build's App Store approval and distribution
are verified. See [release instructions](scripts/RELEASING.md).

## Data and privacy

The app keeps its notebook on the device. It has no account
system, app backend, analytics, or third-party package dependencies. Optional
Contacts and photo imports are one-time snapshots; ordinary operating-system
backup behavior still applies. Kin does not sync its notebook. You can choose to
copy selected details to Apple Contacts after reviewing and confirming the export.
The destination account may sync the resulting card according to its settings.

Read the [privacy policy](https://www.intriguingideas.com/kin-privacy-policy)
for the app's data practices, including support correspondence. Do not put real
family information, children's details, Contacts exports, or notebook contents
in issues, pull requests, screenshots, or test fixtures.

## Support and security

For help, use [Kin support](https://www.intriguingideas.com/kin-support).
For suspected security vulnerabilities, use GitHub's private
[Report a vulnerability](https://github.com/dannydover/Kin/security/advisories/new)
form. Do not post exploitable details in public issues. If private reporting is
unavailable, email [kin-support@intriguingideas.com](mailto:kin-support@intriguingideas.com)
without secrets or personal notebook data.

## Contributing

Start with an issue for a substantial change, then open a focused pull request.
State which commit and tools you used, what changed, and how you tested it.
Use fictional names, dates, notes, and images, and test only with devices and data
you own or have permission to use.

Keep app data, signing materials, build products, and local execution evidence out
of commits. Include relevant tests with behavior changes. After staging changes, run
`python3 scripts/check-repository.py` to inspect the exact index contents. The
same guard runs against CI's checkout. It blocks unexpected files, signing and
credential patterns, personal paths/identifiers, and unreviewed raster artwork.
It complements human review; it cannot establish that arbitrary prose is
fictional or detect every secret. Review changed fixtures and assets before
publication. Public fixtures must remain synthetic.

## License and branding

The software is licensed under the [MIT License](LICENSE), which permits reuse,
modification, distribution, and commercial use under its terms.

The MIT License does not grant permission to use the Kin name or logo to imply
official origin or endorsement by Intriguing Ideas, LLC. This branding clarification
does not change the MIT terms or exclude asset copyrights from the license.

### Notebook protection and device validation

Kin requests Complete Protection for SQLite, its WAL/SHM companions, external photo
payloads, directories, and protected temporary compatibility-inspection copies.
Protection is verified on devices before/after opening and after saving. The store
closes synchronously when protected data becomes unavailable and reopens after unlock.
Views keep value drafts while the process remains alive. Unsaved edits do not survive
process termination. Failed saves never trigger automatic operation replay or reset.
An explicit retry of an already committed identical person/link save is idempotent;
a newer conflicting edit requires canceling and reopening the editor.

**This Person schema is incompatible with the earlier Friend/Partner/Child schema.**
The default notebook location is retained specifically to detect an existing store,
not silently open a fresh replacement. Compatibility is inspected on a protected
disposable copy because Core Data metadata reads can change SQLite sidecars. Person
payloads and graph invariants are also checked on that copy before the original opens;
malformed estimates fail safely instead of reaching age calculations. External photos
stay in their protected original support directory. Date labels explicitly render the
stored Gregorian civil day in UTC, independently of device calendar and timezone. A legacy,
unsupported, corrupt, or locked notebook is never deleted or migrated automatically.
Old data migration is outside this version's scope. Existing installations will show
an error until an explicit reset is coordinated; this build must not be presented as
a seamless update preserving old schema data.

No reset control is shipped. For a disposable simulator notebook, create a fresh
simulator or a new debug test token. Never reset or uninstall between versions
in an upgrade test. Any separate destructive reset for QA requires explicit
approval and a dedicated test device containing only fictional data. Never
use the owner's personal Kin installation. The automated suite performs no
device resets, phone installations, signing or publication.

Simulator tests exercise availability callbacks, lock/save interruption before and
after commit, protected lifecycle recovery, external-photo persistence, rejected old
stores, and byte preservation. They do not prove actual lock-time denial or physical
protection attributes. Follow the [upgrade and hardware rules](Development/DeviceQA.md#production-upgrade-and-hardware-checks)
for every release. Use the following checklist on a dedicated test iPhone
when storage, migrations or data protection changed or the impact is unclear.
Keep earlier hardware results tied to their reviewed source.

1. Use a passcode-protected test iPhone and synthetic data, with explicit coordination
   before installation or any reset. Verify the old schema is rejected intact.
2. With the fresh Person notebook, run the device-only protection attribute tests.
   Check SQLite/WAL/SHM, support directories, external photos, later-created files,
   temporary compatibility copies, repeated saves, and relaunch.
3. In every Add/Edit/link flow, verify Dynamic Type, VoiceOver focus/order/labels,
   unknown names, All people recovery, optional names, and connection choices.
4. Test Contacts and Photos imports at unknown, under-18, exact-18, and estimated-18
   boundaries. Correct an adult age to minor/unknown, cancel the confirmation/editor,
   verify saved photo preservation, then confirm removal and relaunch.
5. Keep a value draft open through repeated lock/unlock and background transitions.
   Lock during large-photo saves, link saves, unlink, and deletion. Require a fully
   committed or unchanged transaction after recovery, never a partial graph.
6. Repeat the real lock harness with the Person model and separate photo attribute.
   Verify SQLite, WAL, SHM, external photo, and later-file reads through fresh and
   pre-opened handles fail while UIKit reports protected data unavailable. Verify
   a readable control and read/save/reopen recovery after unlock.
7. Relaunch, reboot, and perform first unlock. Locked launch must wait without
   opening, creating, or resetting a notebook. Never treat inaccessible data as empty.

File protection is not an extra app passcode, immediate memory erasure, or a guarantee
about earlier backups. Revisit this design before background sync, widgets, or saves.

Apple references: [Data Protection classes](https://support.apple.com/guide/security/secb010e978a/web),
[Core Data protection option](https://developer.apple.com/documentation/coredata/nspersistentstorefileprotectionkey),
and [protected-data lifecycle callback](https://developer.apple.com/documentation/uikit/uiapplicationdelegate/applicationprotecteddatawillbecomeunavailable(_:)).

Native photo-warning UI regression tests use synthetic simulator Photos fixtures.
Seed an isolated simulator with `xcrun simctl addmedia <simulator-id> <synthetic-image>`
before running that test; it reports a skip if the simulator has no image available.
Never use a personal photo library for automated UI validation.
