# Working on Kin with any coding agent

Use the issue for agreed scope, the branch for the code, and the pull request
for the handoff. A new agent should be able to continue from GitHub without
having the previous conversation or access to a particular machine.

## Start or resume work

1. Start at the repository root and read [AGENTS.md](../AGENTS.md). Claude Code
   loads it through the tracked [CLAUDE.md](../CLAUDE.md); in any tool that
   doesn't load the file automatically, ask it to read it explicitly. Keep
   personal instructions and permission settings local and untracked.
2. Open the issue and any active PR. Read the acceptance criteria, decisions
   and review threads. A closed issue is not a substitute for the actual code,
   and an open issue is not permission to implement it.
3. For new work, branch from the current reviewed `main`. For ongoing work,
   continue on the existing branch at the reviewed PR head. Check
   `git status --short` and `git rev-parse HEAD` before editing. If the handoff
   SHA differs from the current checkout, inspect what's changed and preserve
   any uncommitted work. Don't restart the implementation or overwrite changes
   to make the checkout match an old note.
4. Verify the target version from the issue or release plan, not from an old
   handoff. Keep unrelated changes and new design variants out of the PR.

Suggested kickoff for any agent:

> Continue the linked Kin issue or PR. Read AGENTS.md and the relevant design,
> code and test guidance. Confirm the branch and last verified commit. Pick up
> at the listed next step and update the same PR with decisions and test results.

## Keep code and design consistent

- Follow the nearest working implementation before adding an abstraction.
  Keep view layout and interaction in SwiftUI, reusable components in the
  shared design layer, domain rules in Core, and system APIs in Integration.
  Put regression tests at the same layer as the behavior being changed.
- For UI, start with the [design system](DesignSystem.md) and
  [copy conventions](CopyConventions.md). Identify the shared component and
  one existing screen with the same action. Show deviations for approval
  rather than creating one-off styles. Use the Design Gallery to compare
  reusable states, and verify the actual flow at standard and largest text.
- Preserve record identity, save/cancel behavior, and privacy boundaries.
  Never put real notebook or Contacts data, signing material, build archives,
  or private QA evidence into public issues, PRs, or commits.

| Area | Start here |
| --- | --- |
| Main list and All people | [ContentView](../Kin/ContentView.swift), [PeopleFilterState](../Kin/Core/PeopleFilterState.swift) |
| Person, relationships, pets, and storage | [Person](../Kin/Core/Person.swift), [Pet](../Kin/Core/Pet.swift), [KinStore](../Kin/Core/KinStore.swift), [NotebookProtection](../Kin/Core/NotebookProtection.swift) |
| Derived kinship, the “you” entry, and family tree | [Kinship](../Kin/Core/Kinship.swift), [FamilyTree](../Kin/Core/FamilyTree.swift), [KinshipViews](../Kin/Views/KinshipViews.swift), [FamilyTreeView](../Kin/Views/FamilyTreeView.swift) |
| Person and pet screens | [PersonEditor](../Kin/Views/PersonEditor.swift), [PersonDetail](../Kin/Views/PersonDetail.swift), [PetProfileSection](../Kin/Views/PetProfileSection.swift) |
| Contacts and photos | [Integration](../Kin/Integration/), [Contacts export contract](ContactsExport.md) |
| Shared UI, tokens and gallery | [Design system](DesignSystem.md), [Theme](../Kin/Views/Theme.swift), [Design Gallery](../Kin/Debug/KinDesignGallery.swift), [design check](../scripts/check-design.py) |
| Tests | [KinTests](../KinTests/), [KinUITests](../KinUITests/), [script tests](../scripts/tests/) |

## How QA works

For PRs that affect the app, iPhone QA happens on **Kin Dev**, not on Kin,
before the PR merges to `main`. Docs-only PRs don't need a TestFlight build or
device QA; review the diff and let required checks pass.

1. Finish the PR's automated and simulator checks and record the exact
   candidate commit on the PR.
2. Build Kin Dev from that candidate commit and send it to internal TestFlight.
   Archiving, signing and upload each need the owner's approval. Follow
   [local release validation](LocalRelease.md) and the
   [App Store Connect API workflow](AppStoreConnect.md).
3. Send the owner a short, numbered [iPhone checklist](DeviceQA.md) in chat
   for the changes that still need testing on the installed Kin Dev build.
4. The owner's QA result decides whether the PR is ready to merge. Record the
   Kin Dev version and build, the commit it was built from, and the result on
   the PR. A result covers only the commit that was built: if the PR changes
   afterwards, say so and ask the owner whether a new build is needed.

Kin Dev has its own bundle identifier, icon and data sandbox, so this QA never
touches a production notebook. It also means Kin Dev QA does not verify the
production binary or an upgrade over existing data. Those checks belong to the
production release steps. On the exact merged `main` commit, follow the
[production test decision](LocalRelease.md#production-test-scope). Record
which checks ran and why, even if the only change was the squash commit ID.

## Verify and hand back

- For Core or repository changes, run `scripts/test-core.sh` and
  `python3 -m unittest discover -s scripts/tests -v` as applicable. After
  staging, run `python3 scripts/check-repository.py` and
  `git diff --cached --check`. The privacy guard reads the index.
- For UI changes, run `python3 scripts/check-design.py` and check the change
  against the [design system](DesignSystem.md) checklist in the PR template.
  Use an isolated iPhone simulator with synthetic fixtures.
  Follow the [README](../README.md#open-build-and-test) and
  [local release validation](LocalRelease.md) and [device QA](DeviceQA.md). GitHub's `validate` does not
  establish simulator, TestFlight or physical iPhone QA. Report checks that
  passed, failed, were skipped or were not run as distinct results.
- Update the same PR using the [PR template](../.github/pull_request_template.md).
  Record the exact checkpoint SHA, scope and decisions, verification and
  remaining work. Push only reviewed public-safe changes to the authorized
  branch. Don't replace the PR with a new branch for each tool. Leave one
  explicit next step; do not rely on chat history for design decisions.
- Follow the [release protocol](ReleaseProtocol.md) for every version. Kin Dev
  internal TestFlight is the pre-merge QA build; production Kin is archived
  separately from the merged `main` commit. Treat installation, signing,
  upload, submission and publication as separate steps, and confirm which ones
  are authorized for this release.
