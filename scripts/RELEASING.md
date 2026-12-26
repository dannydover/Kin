# App Store release drafts

Create one GitHub release for each **public App Store version**, using the exact
commit and version/build used for its shipped app. TestFlight uploads and ordinary
merges do not create releases. After App Store approval and actual distribution are verified, this workflow
prepares a draft with generated notes; a maintainer reviews and publishes it.
TestFlight, processing and submission are not evidence of public distribution.

On the release Mac, run the [App Store Connect and public storefront check](../Development/AppStoreConnect.md#verify-distribution)
for the exact production version and build before starting the GitHub workflow.
Keep the Apple API key local. The GitHub draft workflow needs no Apple credentials.

## Record and verify the shipped source

1. Record the full commit SHA, `MARKETING_VERSION`, and `CURRENT_PROJECT_VERSION`
   when preparing the App Store archive. Use a clean checkout, without local
   version/build overrides. Confirm the archive's actual version/build matches
   these source settings and the App Store Connect build selected for release.
   The workflow checks repository settings; it cannot establish which signed
   archive Apple received or whether Apple has made it available.
2. Confirm the [upgrade and hardware record](../Development/DeviceQA.md#production-upgrade-and-hardware-checks)
   for the shipped build. Verify the populated simulator upgrade, Kin Dev QA
   and any required results from a dedicated test iPhone. Keep unverified hardware checks
   distinct from passes. Keep evidence and signing material outside GitHub.
3. Require a successful **Build and test** main push run on that exact SHA. A PR
   merge-preview check or a successful check on a later commit does not qualify.
   The latest attempt and its `validate` job must both succeed. If it failed or
   was cancelled, investigate and complete CI before preparing a draft.

## Prepare the draft

**The owner gives standing authorization for routine GitHub releases.**
Once Apple approval and public App Store distribution of the exact production
version and build are verified, create the draft, review and revise its notes
as needed, then publish and verify it without asking for further approval.
All release checks still apply. This authorization excludes live workflow
tests, manual exceptions and changes to repository code or workflows.

Follow the [release protocol](../Development/ReleaseProtocol.md) and
[agent instructions](../AGENTS.md). Use an already authenticated GitHub CLI
(`gh`) for every GitHub step. Run one command at a time. Stop on errors,
ambiguous results or missing access. Never open a browser, switch credentials
or bypass the guard with `gh release create` or a manual tag.

Use the verified production records to set the four inputs below as uppercase
shell variables (`SOURCE_SHA`, `VERSION`, `BUILD`, `PREVIOUS_TAG`). Set
`PREVIOUS_TAG=''` only for the first release. Set `TAG` to the canonical tag
and `COUNTRY` to the intended two-letter storefront code. Never infer the
shipped SHA from current main or the version number.

```sh
export GH_HOST=github.com GH_PROMPT_DISABLED=1
REPO=dannydover/Kin
gh auth status --hostname github.com
gh repo view "$REPO" --json nameWithOwner,defaultBranchRef,viewerPermission
gh api "repos/$REPO/git/ref/heads/main" --jq .object.sha
```

Confirm the expected maintainer account, repository, push access (needed
to see drafts) and default branch `main`. Keep authentication output private.
Record the reviewed main SHA for dispatch separately from `SOURCE_SHA`.

| Input | Value |
| --- | --- |
| `source_sha` | Full lowercase 40-character shipped commit SHA, on main history |
| `version` | Exact app Release `MARKETING_VERSION`, such as `1.0` |
| `build` | Exact positive integer app Release `CURRENT_PROJECT_VERSION` |
| `previous_tag` | Previous published stable version tag; empty for the first release |

The version tag is canonical: `1.0` and `1.0.0` both use `v1.0.0`. The build is
recorded in the title and an identity marker in the body, rather than creating a
second release tag for the same public version. Preserve that marker when editing
notes. For subsequent releases, choose the immediately preceding shipped version
as the notes baseline; its published tag must resolve to an ancestor of the source.

The workflow runs trusted scripts from the dispatch commit on main. It reads the
shipped source as data and never executes source-commit scripts or builds an app.
It uses only the ephemeral `GITHUB_TOKEN` with `contents: write` and `actions: read`
for the draft job. Checkout credentials are not persisted. No additional secrets,
signing identities, uploaded app binaries, logs, or evidence artifacts are needed.
GitHub's automatic source archives are ordinary public repository source.

Dispatches are serialized. The guard rejects changed main, missing/unsuccessful
source CI, mismatched app settings, alternate version tags, and conflicting tags
or release identities. Existing lightweight and annotated canonical tags are
accepted only when they resolve to the exact source. A matching draft or published
release is a no-op, preserving manually reviewed notes. It never updates, deletes,
or force-moves a tag or release. A failed/uncertain create can be rerun with the
same inputs; inspect any conflict before taking further action.

GitHub may defer materializing a new draft's tag until publication. The draft's
`target_commitish` is explicitly the shipped SHA, and the guard checks any tag
that already exists. Before publishing, verify the target and any existing tag
again; do not edit release identity or move tags concurrently with this workflow.
Publication remains a maintainer action.

### Check CI and dispatch

Check the highest run number and latest attempt for the shipped SHA. Set
`CI_ID` and `ATTEMPT` from that row and inspect its jobs. Require the exact
workflow path `.github/workflows/ci.yml`, a successful run and exactly one
`validate` job, completed successfully. Verify distribution on the release Mac.

```sh
gh api --paginate "repos/$REPO/actions/workflows/ci.yml/runs?branch=main&event=push&head_sha=${SOURCE_SHA:?}" \
  --jq '.workflow_runs[] | {id,run_number,run_attempt,path,head_sha,event,head_branch,status,conclusion}'
gh api --paginate "repos/$REPO/actions/runs/${CI_ID:?}/attempts/${ATTEMPT:?}/jobs" \
  --jq '.jobs[] | {name,status,conclusion}'
python3 scripts/app-store-connect.py store "$VERSION" "$BUILD" --require-distribution "$COUNTRY"
```

After all checks pass, confirm the reviewed workflow is on main.
Record the dispatch time in UTC and run [gh workflow run](https://cli.github.com/manual/gh_workflow_run)
once. Keep the shipped SHA fixed.

```sh
gh workflow run draft-release.yml -R "$REPO" --ref main \
  -f source_sha="${SOURCE_SHA:?}" -f version="${VERSION:?}" \
  -f build="${BUILD:?}" -f previous_tag="${PREVIOUS_TAG?}"
```

Use the returned run URL if available. Otherwise use the list below to
match dispatch time and recorded **main** SHA. Set `RUN_ID` to the numeric
run ID, confirm the actor and dispatch details, then repeat `gh run view`
until complete. Stop if ambiguous. Never assume the newest run is yours.

```sh
gh run list -R "$REPO" --workflow draft-release.yml --branch main \
  --event workflow_dispatch --json databaseId,createdAt,headSha,status,conclusion,url
gh api "repos/$REPO/actions/runs/${RUN_ID:?}" \
  --jq '{path,event,head_branch,head_sha,actor:.actor.login,run_attempt,status,conclusion}'
gh run view "$RUN_ID" -R "$REPO" --json jobs,status,conclusion,url
```

Require `.github/workflows/draft-release.yml`, `workflow_dispatch`, `main`,
the recorded main SHA and a completed, successful run and `draft` job.
Success can mean an existing release was preserved. Check it directly.

## Review and publish

### Inspect the draft and tag (read-only)

List all pages, including drafts. Require exactly one release for `TAG` and
no alternate spelling of this version. Set `RELEASE_ID` to that row's numeric
`id`. Use [gh api](https://cli.github.com/manual/gh_api) with this fixed ID
through publication, even if GitHub defers creating the tag.

```sh
gh api --paginate "repos/$REPO/releases" --jq '.[] | {id,tag_name,name,draft,prerelease}'
gh api "repos/$REPO/releases/${RELEASE_ID:?}" \
  --jq '{id,tag_name,name,target_commitish,draft,prerelease,assets,body,updated_at,html_url}'
gh api --paginate "repos/$REPO/git/matching-refs/tags/${TAG%.*}" \
  --jq '.[] | {ref,object}'
```

- Match the exact `refs/tags/$TAG` among prefix results. Reject a short alias
  for a patch-zero version. An absent tag is acceptable only for a draft
  after a successful lookup. For each annotated layer, set `OBJECT_SHA` to
  the tag object's SHA and run
  `gh api "repos/$REPO/git/tags/$OBJECT_SHA" --jq .object`. Require the final
  `commit` SHA (direct for lightweight tags) to equal `SOURCE_SHA`. Stop on
  any conflict or unresolved object.
- Require `Kin VERSION (build BUILD)`, exact `target_commitish == SOURCE_SHA`,
  `prerelease: false`, empty assets and this exact marker with values
  substituted (use `none` only for the first release):
  `<!-- kin-release source=SOURCE_SHA version=VERSION build=BUILD previous=PREVIOUS_TAG -->`.
  If already published and matching, go straight to verification without
  editing or publishing. Otherwise require `draft: true`.
- Review the entire body, visible version/build and SHA, previous stable
  tag, change range and links. Remove the generated review reminder,
  internal details, incorrect commitments and anything unsuitable for public
  notes. Preserve the marker and visible identity. Attach no binaries,
  credentials, device identifiers, private evidence, logs, signing files or
  real notebook data.

### Revise notes only if needed

Set `NOTES` to a new private file path outside the checkout. Save the full
body, edit locally and check the final text against the shipped changes.

```sh
(umask 077 && set -C && gh api "repos/$REPO/releases/${RELEASE_ID:?}" \
  --template '{{.body}}' > "${NOTES:?}")
```

Repeat the draft and tag inspection immediately before writing.
Require the same ID, `draft: true`, unchanged original body and verified
tag state. Update only the body, then fetch the draft by ID again and
confirm the exact text, marker and identity.

```sh
gh api --method PATCH "repos/$REPO/releases/${RELEASE_ID:?}" -F body=@"${NOTES:?}" \
  --jq '{id,draft,body}'
```

### Publish the reviewed draft

The workflow only creates drafts. The maintainer publishes through `gh`
under the standing authorization above. The workflow cannot attest to
App Store distribution.

Immediately before publication, repeat the App Store distribution check,
source CI checks and read-only draft and tag inspection. Compare the full
body to the reviewed text, confirm the same ID is still a draft and exclude
concurrent edits. Stop for renewed review on any change or uncertainty.
When all checks pass, publish the same draft.

```sh
gh api --method PATCH "repos/$REPO/releases/${RELEASE_ID:?}" -F draft=false \
  --jq '{id,html_url,published_at}'
```

### Verify publication (read-only)

```sh
gh release view "${TAG:?}" -R "$REPO" \
  --json apiUrl,url,tagName,name,targetCommitish,isDraft,isPrerelease,publishedAt,assets,body
```

Repeat the release and tag inspection by ID above. Require the same release
(`apiUrl` ends in `/releases/$RELEASE_ID`), reviewed identity and body, no
assets, both flags false, a publication timestamp and a public release URL.
The exact tag **must now exist** and resolve to the shipped commit independently
of `target_commitish`. Record the URL, UTC publication time, run ID and
verified SHA privately. On an uncertain write, inspect state before any
retry. Investigate discrepancies. Never repoint a published version to a
different commit or build, or delete or overwrite a conflicting release or tag.

## Failures and limitations

- If main moves after dispatch, rerun from current main with the same shipped
  source. If source CI is pending, wait for it to finish before rerunning.
- GitHub's current API restricts release targets whose workflow files differ
  from the default branch. `GITHUB_TOKEN` cannot receive workflow-write permission.
  This guard conservatively requires identical `.github/workflows` trees at the
  shipped source and current main. This includes historical commits predating this
  workflow: prepare a separately reviewed manual release for those commits rather
  than granting additional credentials or changing the shipped source.
- The guard supports the current explicit app Release settings and integer build
  format. If the project moves to inherited/xcconfig settings or a different build
  format, revise validation in a reviewed change first.
- API/permission failures stop without overwrite or credential fallback. There is
  no rollback that deletes pre-existing releases/tags. Inspect GitHub after an
  uncertain response, then safely retry the same identity.

## Validate a change to this automation

```sh
python3 -m unittest discover -s scripts/tests -v
actionlint .github/workflows/draft-release.yml
git add .github/workflows/draft-release.yml scripts/draft-release.py \
  scripts/tests/test_draft_release.py scripts/RELEASING.md README.md
python3 scripts/check-repository.py
git diff --cached --check
```

Tests use synthetic API state and make no GitHub writes. Do not run the script
locally with a credential to test it; an end-to-end draft creation needs explicit
release authorization after review.

References: GitHub's [release API](https://docs.github.com/en/rest/releases/releases),
[workflow run API](https://docs.github.com/en/rest/actions/workflow-runs),
[Git references API](https://docs.github.com/en/rest/git/refs), and
[GITHUB_TOKEN permissions](https://docs.github.com/en/actions/tutorials/authenticate-with-github_token).

## Proposed one-time Kin 1.2 release-risk exception — review required

This exception applies only to the already-shipped Kin **1.2.0 (6)** and
source `6172840e99687e917aa74db01442fbc4bfb0a6cc`. All other versions keep the
existing policy. This provision allows a separately approved manual release
only after this change is reviewed and merged through normal protections and
an owner explicitly accepts the actual current release risks. Preparing or
merging this policy alone is not approval to release.

This is reduced assurance: the shipped source's exact-source main CI failed;
the later main-push run 40986605922 failed three of 184 tests, zero skips.
PR #57 run 40981748050 previously passed all 184. UI failures have moved across
scenarios and remain unexplained; passing physical-device QA and an unsuccessful
phone reproduction do not rule out a real product defect. The signed archive
records Xcode 27.1 (27A9275), iPhoneOS SDK 27.1; hosted CI used Xcode 27.0
(27A266a). Do not claim the toolchains or resulting binaries are identical.

1. Reverify archive identity, clean recorded source, version/build, signing
   evidence and public App Store availability. Keep private evidence outside
   GitHub. Confirm the source is in current main history.
2. Compare versioned production inputs against the later reviewed source; run
   `python3 scripts/verify-kin12-exception.py VALIDATION_SHA` as a read-only path
   preflight and independently review changed files, project build phases,
   external or generated inputs and archive provenance. A path allowlist is not
   a complete provenance or build-environment attestation. Document and obtain
   explicit acceptance of the known toolchain difference; stop for any new or
   unresolved material input or provenance discrepancy.
3. Inspect and record the latest run and attempt for shipped source and later
   main, including pending, failed, cancelled or incomplete checks. Preserve
   earlier failures and the passing PR evidence. If evidence changes or any
   required fact is uncertain, stop for a fresh owner decision; never label a
   failed or incomplete run successful or represent the earlier PR result as
   a later main-push pass.
4. Obtain an explicit owner decision on the exact, current evidence and risk,
   including the lower CI assurance and toolchain difference, before creating a
   draft, tag or release. This exception waives the exact-source successful-CI
   requirement for this release only; it does not change `validate`, tests,
   workflow permissions, branch protection or other release requirements.
5. Current main workflow files differ from shipped source, so the existing
   automated draft guard deliberately rejects this case. Do not bypass or alter
   it. Use a separately reviewed manual release only after approval. Verify the
   version, build, source ancestry, immediately previous published tag, canonical
   tag and any existing draft or release for conflicts, and recheck main and tag
   state before writes. Set `v1.2.0` to the exact shipped source; never move an
   existing tag. Verify the final release and tag after publication.
6. Public release notes must accurately disclose shipped and later CI source
   SHAs, actual test outcomes and the toolchain difference, with no private
   logs, signed binaries, credentials or device identifiers. The exception must
   not be described as equivalent to a passing exact-source validation.
