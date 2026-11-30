# Kin contributor instructions

- For UI changes, read [Kin’s design guide](Development/DesignSystem.md) first.
- Reuse the existing Kin component for the same kind of action. If no existing
  style fits, show Danny the proposed variant and get approval before adding it.
  Don’t add one-off colors, padding, borders, or control styles at call sites.
- Preserve system behavior and roles, including destructive confirmations,
  keyboard interaction, and VoiceOver. Check changed controls at standard and
  largest accessibility text sizes. If a shared component changes, update its
  gallery example and check its existing callers rather than restyling one screen.
