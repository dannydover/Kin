# Kin contributor instructions

- For UI changes, read [Kin’s design guide](Development/DesignSystem.md) first.
- Reuse the existing Kin component for the same kind of action. If no existing
  style fits, show Danny the proposed variant and get approval before adding it.
  Don’t add one-off colors, padding, borders, or control styles at call sites.
- A form command should look like a button, not another input or text row.
  Use a standalone, full-width `KinFormAction` below its related fields:
  secondary for alternatives, draft resets, and Contacts actions; destructive
  for deletion and removal. Keep its explanation next to it, and put the
  warning before any bulk-delete action. Keep native pickers and navigation
  rows for selecting a value or navigating.
- Preserve system behavior and roles, including destructive confirmations,
  keyboard interaction, and VoiceOver. Check changed controls at standard and
  largest accessibility text sizes. If a shared component changes, update its
  gallery example and check its existing callers rather than restyling one screen.
