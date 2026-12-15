# Kin development

- [Contributor handoff](ContributorHandoff.md): working across agents and PRs.
- [Design system](DesignSystem.md) and [copy conventions](CopyConventions.md): UI rules.
- [Contacts export](ContactsExport.md) and [SSA provenance](DataSources/SSA.md): integration and data.
- [Local validation](LocalRelease.md), [device QA](DeviceQA.md), and [release protocol](ReleaseProtocol.md): testing and shipping.
- [Icon source and license](IconDesign/README.md): artwork and reproduction.

The two Info.plists and KinDev.entitlements are inputs referenced by the Xcode
project, not notes. See [GitHub Releases](https://github.com/dannydover/Kin/releases)
for prior releases.

## Kin Dev

Select the shared **Kin Dev** scheme and **Dev** configuration. This uses
`com.intriguingideas.Kin.dev`, display name **Kin Dev**, and a separate blue
blueprint icon. Kin uses its own bundle identifier and native layered production
icon. The schemes keep identity, signing/entitlements and storage distinct.

Dev inherits Debug compiler behavior. All scheme actions, including Archive,
select Dev. Neither this scheme nor these instructions distribute an app.

## Isolation

The app's existing Application Support `Kin/Kin.sqlite`, photos and temporary
files resolve inside its own iOS data sandbox. A separate bundle identifier
creates a separate sandbox; no production data is read, copied or migrated.
The source has no shared App Group container, custom Keychain access, iCloud or
CloudKit use, extensions, account system or network backend. The Dev entitlement
file is deliberately empty. A signed build must use only its own application
identifier and default Keychain group; never add a production/shared group.

## Build and check

```sh
python3 -m unittest discover -s scripts/tests -v
scripts/test-core.sh
xcodebuild -project Kin.xcodeproj -scheme 'Kin Dev' -configuration Dev \
  -destination 'generic/platform=iOS' -derivedDataPath DerivedData \
  build CODE_SIGNING_ALLOWED=NO
python3 scripts/check-dev-app.py DerivedData/Build/Products/Dev-iphoneos/Kin.app
scripts/build-unsigned-device.sh
python3 scripts/check-release.py DerivedData/Build/Products/Release-iphoneos/Kin.app
```

Choose simulator tests using [local release validation](LocalRelease.md).
Run the full Kin Dev suites on the final PR candidate. On merged `main`,
[compare the tested inputs](LocalRelease.md#production-test-scope) to decide
whether focused production checks suffice. Use fresh isolated simulators and
the documented synthetic fixtures. Never test against a personal notebook.
Keep the checked-in Release settings intact.

## Physical installation gate

Signing is manual and has no checked-in team or provisioning profile. Supply
only an already authorized existing development identity/team/profile locally.
Do not enable automatic provisioning or create credentials, App IDs, profiles,
new access, trust settings or Developer Mode without specific approval.
A profile for `com.intriguingideas.Kin` cannot sign this separate identifier.

For a direct development install, verify the compiled signed app:

```sh
python3 scripts/check-dev-app.py --require-signed \
  DerivedData/Build/Products/Dev-iphoneos/Kin.app
```

After verification and installation approval, use `xcrun devicectl` to install
and launch only `com.intriguingideas.Kin.dev` on the authorized phone. Verify
its identity and report installation and launch separately. On the owner's
iPhone, use Kin Dev with fictional data only. Never use personal Kin for QA.
Reserve [production hardware checks](DeviceQA.md#production-upgrade-and-hardware-checks)
for a dedicated test iPhone.

The development icon is a native SVG blueprint interpretation of the same
outlined two-disc K design used by the production icon. See
[icon provenance and preparation](IconDesign/README.md#development-artwork). Icon sources and flat fallback
assets are separate from screenshots and personal data.
