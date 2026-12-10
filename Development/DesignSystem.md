# Kin design guide

Use native SwiftUI controls for interaction and accessibility. Reuse Kin’s shared
appearance by intent, not by screen. In the table below, “secondary” means an
action users should see without mistaking it for the primary next step.

| Intent | Use | Examples |
| --- | --- | --- |
| Primary next step in a form | `KinFormAction` | Review contact, Confirm and create contact |
| Secondary command below form content | `KinFormAction(primary: false)` in its own action section | Find existing contacts, Import from Contacts, Export to Contacts, Continue without importing photo |
| Secondary button that must stay inside a grouped form | Same component with `inFormGroup: true` | Keep a button visibly styled when it intentionally stays in its group; never substitute a plain text row |
| Profile or relationship action | `RelationshipProfileAction`; `ProfileRowEditAction` for a separate pencil beside a person navigation link | Add child, Add pet, Edit relationship |
| Profile row that opens an editor directly | A single tappable row with a decorative `ProfileRowEditGlyph`; no duplicate edit target | Edit pet from a person’s Pets section |
| Modal navigation-bar actions | `SheetEditActions` | Native glass Cancel; Kin confirmation for Save, Done, or Import |
| Destructive command below form content | `KinFormAction(role: .destructive)` in its own action section | Remove relationship, Delete person, Remove pet, Remove photo, Clear allergies, Delete all people |
| Pet species badge | `PetBadge` | Use the brown gradient, rim, and avatar shadow on both Main list and profile pet rows. Read the adjacent species text, not the decorative icon. |
| Person in the family tree | `FamilyTreeNode` | One tappable card per person; the center has the accent border. Line styles come from `FamilyTreeLineStyle`, which the tree and its line key (`FamilyTreeKey`, opened from the link above the tree or Tree options) share. The List view repeats links in words. |
| Link in explanatory text | Native SwiftUI `Text` with a link attribute, tint, and underline | Settings in Contacts permission help |

### Keep commands distinct from fields

- Use a full-width Kin button in a separate action section, outside the
  surrounding field group’s row background. Hide native row separators between
  standalone buttons stacked together. Use form rows for values, native
  pickers, and navigation. For ordinary commands and alternate save paths, use
  the secondary button so the primary action remains obvious.
- Put short helper text under a specific action or the small group of actions
  it describes. Say whether it changes the draft or commits immediately.
  Clear allergies and Remove photo confirm and immediately remove only the
  relevant saved item. They do not commit any other changes in the editor.
  When there is no saved item, confirmation simply clears the draft field.
- Use the destructive button for removing or deleting an item. Keep native
  confirmation and Cancel for immediate irreversible actions. Put the scope
  and warning *before* a bulk-delete button, then confirm separately.
- Check long labels wrap, disabled actions stay disabled, and the full button
  remains reachable at both standard and largest accessibility text sizes.

`KinFormAction`, `SheetEditActions`, and the shared label and palette are in
[`Kin/Views/Theme.swift`](../Kin/Views/Theme.swift). Use `KinTheme` and its named
color assets rather than choosing colors or remaking a button in a screen. Add
shared styles only after reviewing the proposed variant. Keep interactions
native and use `ButtonStyle` if a reusable style is the right abstraction.

Profile and row actions live in [PersonDetail.swift](../Kin/Views/PersonDetail.swift);
pet badges live in [PetSpeciesGlyph.swift](../Kin/Views/PetSpeciesGlyph.swift).
Use [Copy conventions](CopyConventions.md) for on-screen terminology. The
**Main list** and **All people** are distinct screens.

## Visual system

Use `KinTheme` for warm dark surfaces, text colors, gradients and shared
spacing. Use `KinTitle` and the established text styles for brand typography.
Lead with the person's name on family cards. Keep child and pet names
emphasized, not ages or grades. Align their badges and text, let long names
wrap, and omit empty child rows and unknown pet ages. Check populated cards
and actual flows, not just examples in the gallery.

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
