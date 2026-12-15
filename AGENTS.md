# Kin contributor instructions

This is the shared source of truth for coding agents. Claude Code loads it
through the root `CLAUDE.md`. Keep project rules here rather than maintaining a
second copy or relying on a previous chat.

- Start from the current reviewed `main` or the owner's named branch. Check
  status first, preserve existing edits, and keep each change scoped to the
  agreed issue. An open issue is not approval to implement it. When switching
  agents, resume the same PR and record scope, decisions, exact commit, test
  results and the next step there.
- Read [Working on Kin with any coding agent](Development/ContributorHandoff.md) for the code
  map and verification commands. For UI work, read the
  [design guide](Development/DesignSystem.md) and
  [copy conventions](Development/CopyConventions.md) first.
- Reuse the shared Kin component for the same kind of action. No one-off
  button colors, padding, borders, or styles at call sites. If no component
  fits, show the owner the proposed variant before introducing it.
- Kin's [design system](Development/DesignSystem.md) is the source of truth for
  UI. Take colors from `KinTheme`, names and headings from `KinTitle` with a
  `KinTitleSize`, and spacing and corner radii from `KinSpacing` and
  `KinRadius` (all in `Kin/Views/Theme.swift`). Use system text styles, never
  fixed font sizes. Start a new screen from the closest recipe in that guide.
  Run `python3 scripts/check-design.py` before handing back. Don't raise
  `scripts/design-baseline.json` or add a `design-exception` without the
  owner's design review.
- Form commands should look like buttons. Use a full-width `KinFormAction`
  below its related fields: secondary for alternatives, draft resets, and
  Contacts actions; destructive for deletion or removal. Keep explanations
  adjacent and put warnings before bulk-delete actions. Keep native pickers
  and navigation rows for value selection and navigation.
- Preserve native roles, destructive confirmation, keyboard, VoiceOver, and
  Cancel behavior. Check affected UI at standard and largest accessibility
  sizes. When changing a shared component, update its Design Gallery example
  and check representative callers.
- Never use the owner's personal Kin installation or notebook for QA. On the
  owner's iPhone, use only Kin Dev with fictional data. Any production iPhone
  testing requires a dedicated test device. Follow the
  [upgrade and hardware rules](Development/DeviceQA.md#production-upgrade-and-hardware-checks).
- Use synthetic data only. Keep notebook/Contacts data, signing materials,
  real screenshots, archives, logs, and local assistant settings out of Git.
  Do not change existing storage/identity, permissions, or privacy promises as
  part of unrelated work.
- Local checks, merges, installs, TestFlight, production upload, App Review,
  and publication are separate steps. Do not infer approval from a checklist,
  repository access, prior release, or instructions for another assistant.
  Follow the [release protocol](Development/ReleaseProtocol.md). Use the
  [local App Store Connect API workflow](Development/AppStoreConnect.md)
  for Kin and Kin Dev. Keep the key and release evidence outside Git and CI.
- For PRs that affect the app, iPhone QA runs before merge on a Kin Dev
  internal TestFlight build from the PR's candidate commit. The owner's QA
  result informs the merge decision. Docs-only PRs don't need a TestFlight build. See
  [How QA works](Development/ContributorHandoff.md#how-qa-works).
