# Release Kin with the App Store Connect API

Use `python3 scripts/app-store-connect.py` from the reviewed checkout on the
release Mac. Keep the [release protocol](ReleaseProtocol.md) and
[local validation](LocalRelease.md) open. The commands below use the API
instead of a browser session. They never merge code, sign an archive, answer
export compliance questions, change tester membership or publish a GitHub release.

## Local setup

Use Python 3.9 or later and Xcode with `xcrun swift` available. No third-party
packages or Apple ID session are needed. The release Mac already has a private
team key profile. For a replacement Mac, obtain an authorized
[App Store Connect team key](https://developer.apple.com/documentation/appstoreconnectapi/creating-api-keys-for-app-store-connect-api)
and the two numeric app IDs. Store the key and `credentials.env` together in
`~/Library/Application Support/KinReleases/AppStoreConnect/`. Use mode `700`
for the directory and `600` for both files, owned by the current user. Use
plain files without symlinks. The profile contains these five lines with real
values substituted locally.

```sh
export ASC_ISSUER_ID=<team-issuer-uuid>
export ASC_KEY_ID=<team-key-id>
export ASC_PRIVATE_KEY_PATH='<absolute path to the private .p8 file>'
export KIN_APPLE_ID=<numeric-production-id>
export KIN_DEV_APPLE_ID=<numeric-dev-id>
```

The helper parses the file as data. Never source it in a build, paste its
contents in chat, or put it, the key, tokens, Xcode logs or signing assets in
Git or CI. CryptoKit signs short-lived
[API tokens](https://developer.apple.com/documentation/appstoreconnectapi/generating-tokens-for-api-requests)
locally. GET requests use resource scopes except for the upload history
relationship, where Apple rejects the matching scope. Writes and that one
read use a 90-second team token. An access failure stops the command.

## Check the candidate before testing

```sh
python3 scripts/app-store-connect.py builds dev
python3 scripts/app-store-connect.py builds production
python3 scripts/app-store-connect.py builds "$TARGET" --check "$BUILD"
```

Set `TARGET` to `dev` for Kin Dev on the PR or `production` for Kin on
the exact merged main commit. Use the scheme's checked-in marketing version
as `VERSION` and its positive integer build as `BUILD`. Each command checks
the pinned Apple ID against the exact bundle ID. The two number sequences
are independent. The highest recorded number includes older versions,
expired builds and uploads still processing. A successful check reserves
nothing. Fix collisions in source before testing.

## Validate and upload

After the required tests and approvals, archive the exact candidate with
Xcode. Complete the signing, entitlements, provenance and Apple validation
checks in [local validation](LocalRelease.md). Keep the archive and dSYMs.
Use absolute private paths outside the checkout for `ARCHIVE` (the
`.xcarchive`), `OPTIONS` (a reviewed ExportOptions plist) and `EXPORT_DIR`
(a fresh Xcode export destination). The plist must specify the following.

| Setting | Kin Dev | Kin |
| --- | --- | --- |
| `method` / `destination` | `app-store-connect` / `upload` | Same |
| `signingStyle` / `provisioningProfiles` | `manual` / exact Dev bundle mapped to its authorized profile | `manual` / production bundle mapped to its authorized profile |
| `manageAppVersionAndBuildNumber` | Boolean false | Boolean false |
| `testFlightInternalTestingOnly` | Boolean true | Boolean false or omitted |

```sh
python3 scripts/app-store-connect.py upload "$TARGET" "$VERSION" "$BUILD" \
  --archive "$ARCHIVE" --options "$OPTIONS" --export-path "$EXPORT_DIR"
```

The default checks identity, settings and number availability. **Only after
the owner authorizes that upload**, repeat it with `--approve-upload`.
Xcode runs `-exportArchive` with the API key and existing signing assets.
Keep its terminal output private. It may re-sign on export. Check status
before retrying any interrupted command.

```sh
python3 scripts/app-store-connect.py status "$TARGET" "$VERSION" "$BUILD" --wait 1800
```

Omit `--wait` for a single check. Pending, failed, expired or unverified
results exit nonzero. Leave missing export compliance to the owner, then
recheck. Dev requires an internal-only build in beta testing, membership
in **Kin Dev Internal** and a nonempty internal tester group. This verifies
group availability only. The owner still installs the build and performs
[iPhone QA](DeviceQA.md). For production, success here means processing
and compliance are clear for the App Store eligible build.

## Prepare production and submit for review

These commands target **production Kin only**. Set `NOTES` to a UTF-8 file
with reviewed public What’s New text. Keep App Review notes separate.
Use the reviewed locale, shown here as `en-US`.

```sh
python3 scripts/app-store-connect.py prepare "$VERSION" "$BUILD" --locale en-US --notes "$NOTES"
```

Review the plan. With metadata approval, repeat with `--approve-metadata`.
It creates or updates the iOS version, selects the exact build, sets
`AFTER_APPROVAL`, then updates only that locale's public notes. Existing
localizations are required. These are separate requests. If a step fails,
inspect the version and current state before retrying.

```sh
python3 scripts/app-store-connect.py store "$VERSION" "$BUILD" --previews "$PREVIEW_DIR"
```

Choose a new absolute `PREVIEW_DIR` outside the checkout. Review the metadata,
caption accuracy and numbered Apple previews for each display size in order.
Omit `--previews` to check status without saving images. The helper leaves
screenshots intact. When replacements are needed, use only synthetic captures,
review the [specifications](https://developer.apple.com/help/app-store-connect/reference/app-information/screenshot-specifications)
and use Apple's [asset upload API](https://developer.apple.com/documentation/appstoreconnectapi/uploading-assets-to-app-store-connect)
for the approved localization and screenshot set. Verify the new previews in
a fresh directory before proceeding.

```sh
python3 scripts/app-store-connect.py submit "$VERSION" "$BUILD" --locale en-US --notes "$NOTES"
```

The default only checks readiness. **Only after the owner's final go/no-go
identifying this build and public notes**, repeat with `--approve-submit`.
This creates a review if needed and verifies its sole item before submission.
It refuses unrelated or mixed reviews, mismatched notes, a different selected
build and manual or scheduled release. Apple releases automatically after
approval. Never treat an interrupted request as permission to submit again.

## Verify distribution

Use `store` to monitor the version. Before the
[GitHub release](../scripts/RELEASING.md), check the intended storefront
using its two-letter country code.

```sh
python3 scripts/app-store-connect.py store "$VERSION" "$BUILD" --require-distribution US
```

This requires the selected build, `READY_FOR_DISTRIBUTION`, downloadability
and the exact public bundle, app ID and version from
[Apple’s public lookup](https://developer.apple.com/library/archive/documentation/AudioVideo/Conceptual/iTuneSearchAPI/LookupExamples.html).
Only App Store Connect identifies the build number. Allow for propagation.
Record the storefront, time and exact source provenance privately.

If credentials, agreements or a declaration need owner action, stop and
report the specific blocker. Keep availability unverified until a fresh API
check succeeds. Never silently switch to a browser, bypass approval or use
the other app as a fallback.
