# Kin design guide

Use native SwiftUI controls for interaction and accessibility. Reuse Kin’s shared
appearance by intent, not by screen. In the table below, “secondary” means an
action users should see without mistaking it for the primary next step.

| Intent | Use | Examples |
| --- | --- | --- |
| Primary next step in a form | `KinFormAction` | Review contact, Confirm and create contact |
| Secondary action in a form | `KinFormAction(primary: false)` | Find existing contacts, Back to fields |
| Secondary action within a grouped form | Same component with `inFormGroup: true` | Keep the current group’s surface instead of breaking the card around the button |
| Profile or relationship action | `RelationshipProfileAction`; `ProfileRowEditAction` for a separate pencil beside a navigation link | Add child, Add pet, Edit relationship, Edit pet |
| Modal navigation-bar actions | `SheetEditActions` | Native glass Cancel; Kin confirmation for Save, Done, or Import |
| Destructive action below form fields | `KinFormAction(role: .destructive)` in a separate section with explanatory footer | Remove relationship; keep a native destructive confirmation for irreversible actions. |
| Pet species badge | `PetBadge` | Use the brown gradient, rim, and avatar shadow on both Main list and profile pet rows. Read the adjacent species text, not the decorative icon. |
| Link in explanatory text | Native SwiftUI `Text` with a link attribute, tint, and underline | Settings in Contacts permission help |

`KinFormAction`, `SheetEditActions`, and the shared label and palette are in
[`Kin/Views/Theme.swift`](../Kin/Views/Theme.swift). Use `KinTheme` and its named
color assets rather than choosing colors or remaking a button in a screen. Add
shared styles only after reviewing the proposed variant. Keep interactions
native and use `ButtonStyle` if a reusable style is the right abstraction.

## See the real components

In Xcode select **Kin Design Gallery**, choose an iPhone simulator, and Run.
Toggle **Largest accessibility text** to compare it with standard text. The
examples reuse the live components. The gallery opens no notebook or Contacts,
and its buttons do not save or delete anything. It is not available in the
production Release build. The equivalent debug launch argument is
`--kin-design-gallery`.

When changing a style, compare enabled and disabled examples, tap the controls,
and check wrapping and contrast at both text sizes. On a phone, check VoiceOver
reads meaningful labels and roles and that navigation and cancellation still work.
