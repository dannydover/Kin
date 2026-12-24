# Kin design system

This is the reference for how Kin looks and behaves. Read it before any UI
change, whether you're a person or a coding agent. It has three layers that
must agree:

1. **This guide** says which element to use, and why.
2. **[`Kin/Views/Theme.swift`](../Kin/Views/Theme.swift)** holds the tokens
   (`KinTheme`, `KinSpacing`, `KinRadius`, `KinTitleSize`, `KinSize`) and the
   shared components, including `RelationshipProfileAction`. Editable profile
   rows live in [PersonDetail.swift](../Kin/Views/PersonDetail.swift) and pet badges
   in [PetSpeciesGlyph.swift](../Kin/Views/PetSpeciesGlyph.swift). Tree nodes,
   shortcuts and lines live in [FamilyTreeView.swift](../Kin/Views/FamilyTreeView.swift) and
   [FamilyTreeKey.swift](../Kin/Views/FamilyTreeKey.swift).
3. **The [Design Gallery](#see-the-real-components)** renders the tokens and
   components live, at standard and largest text.

[`scripts/check-design.py`](../scripts/check-design.py) enforces the mechanical
rules in CI. For wording, follow [Copy conventions](CopyConventions.md).

## Principles

- **A warm, private notebook.** Kin is always dark, with warm brown surfaces,
  cream ink, a clay accent and a book serif. It should feel like a leather
  notebook, not a database. Don't add cool grays, pure black, or saturated
  system colors.
- **Native first.** Use SwiftUI `Form`/`List`, native pickers, toggles, menus,
  alerts, confirmation dialogs, navigation and Liquid Glass toolbars. Kin adds
  its palette and a few branded controls; it doesn't rebuild what iOS already
  does well.
- **People lead.** A person's name is the most prominent thing in any row or
  card, set in the serif. Ages, grades and roles are secondary. Children's and
  pets' names stay emphasized over their details.
- **One component per intent.** Pick a shared component by what the action
  *means*, not by the screen. Never restyle a control at a call site.
- **Readable at every size.** Every layout must work at the largest
  accessibility text size. Content wraps and reflows; it never truncates
  names.

## Foundations

### Color

The app always runs in dark appearance (`.preferredColorScheme(.dark)`). Use
`KinTheme` members only. Colors are named assets in
`Kin/Assets.xcassets` or are composed in `KinTheme`.

| Token | Value | Use for | Don't use for |
| --- | --- | --- | --- |
| `KinTheme.background` | `#130603` | Screen base, pinned bars, empty-list row backgrounds | Cards |
| `KinTheme.backdrop` | `#1B0900` → background, top 310 pt | Applied by `KinBackdrop`/`.kinForm()`; never set by hand | — |
| `KinTheme.surface` | `#251000` | Form rows (`editableFormRow`), grouped buttons, opaque card text backing | Screen backgrounds |
| `KinTheme.field` | `#1F0D00` | Inline text fields, info tiles | Buttons |
| `KinTheme.panel` | surface → field gradient | `.kinPanel()` cards, secondary button fill | Text |
| `KinTheme.border` | `#3F2000` | 1 pt outline of panels, cards and capsules | Dividers inside cards |
| `KinTheme.divider` | `#5C361F` | Grouped button separators, rules inside cards, field outlines, tree lines | Panel outlines |
| `KinTheme.text` | `#F9F0EA` | Primary ink: names, values, body | — |
| `KinTheme.secondary` | `#D5BDAF` | Subtitles, ages, roles, field labels, placeholders | Footers under groups |
| `KinTheme.helperText` | white 0.78 (0.92 with Increase Contrast) | Section footers and helper text under actions | Primary content |
| `KinTheme.accent` | `#EDA37E` | Grouped button labels and symbols, tint, links, edit pencils, toggles, selection, center tree node | Large fills (use `clay`) |
| `KinTheme.clay` | `#F2A07C` → `#DF835C` | Default adult avatar discs and primary button capsules | Text |
| `KinTheme.clayInk` | `#301A0F` | Text and initials on `clay` | Text on dark surfaces |
| `KinTheme.genderDisc(for:)` | pink, blue or cream gradient | Family tree avatars and child avatars | Pet badges |
| `KinTheme.petDisc` | brown gradient | `PetBadge` | People |
| `KinTheme.discRim` | white highlight gradient | Rim on every avatar and badge disc | — |
| `KinTheme.destructive` | `systemRed` | Delete/remove labels and destructive buttons only | Warnings, errors in text |

`KinTheme.sage`, `KinTheme.ink(_:)` and `KinTheme.wash(_:)` exist but have no
callers yet. Don't use them in new UI without design review.

### Typography

Kin uses two families:

- **Libre Baskerville Bold** (bundled) for names, headings, headlines and the
  wordmark. Use `KinTitle(text:size:)` for a plain string, or
  `.kinTitleFont(_:relativeTo:)` on any `Text`, including localized or
  interpolated text. Both scale with Dynamic Type. Don't use
  `.fontDesign(.serif)` (system New York) or `.headline` for these. Always
  choose a `KinTitleSize` step:

  | Token | Size | Use |
  | --- | --- | --- |
  | `KinTitleSize.brand` | 28 | “Kin” wordmark on the Main list; first-run empty-state headline |
  | `KinTitleSize.profile` | 22 | Name in a profile header; filtered empty-state title |
  | `KinTitleSize.card` | 19 | Main list card names, toolbar titles (default) |
  | `KinTitleSize.row` | 17 | Names in navigation rows (`PersonRow`) |
  | `KinTitleSize.section` | 15 | `KinSectionHeading`, names in generation lists |
  | `KinTitleSize.compact` | 14 | Names in dense relationship and pet rows; `FamilyTreeNode` names |

- **System text styles (SF Pro)** for everything else. Always use a Dynamic
  Type style and never a fixed point size:

  | Role | Style | Color |
  | --- | --- | --- |
  | Body and values | `.body` | `KinTheme.text` |
  | Subtitle under a name; secondary value | `.subheadline` | `KinTheme.secondary` |
  | Age, grade, role, field label | `.caption` | `KinTheme.secondary` |
  | Child name on a card | `.subheadline.weight(.semibold)` | `KinTheme.text` |
  | Footer / helper text | Section footer default or `.footnote` | `KinTheme.helperText` |
  | Small all-caps label (`SectionLabel`) | `.caption.weight(.medium)`, tracking 1.5 | `KinTheme.secondary` |
  | Feature names inside sentences | `FeatureReference` (semibold) | inherits |

On Main list cards, `FamilyIndexRow` places a known age beside the name in
`KinTheme.secondary`. Use `.subheadline` for the main age and `.caption` for
child previews. Move the age below the name if the pair needs more room.
Use `AgeRules.mainListAge` for (42), (1 yo), (1 month) and (3 months).
Whole years use “yo” below 18. Estimates retain “~”. Omit an unknown age
from the heading and keep “Age unknown” in child previews. The card's
accessibility label uses full units and speaks “Approximately” for estimates.

Profile identity and family relationship rows use the same compact age
format from `AgeRules.mainListAge`, with full spoken units. Keep the identity
age secondary in `.subheadline` and all family-row ages regular-weight
`.caption` in `KinTheme.secondary`; omit unknown ages on the profile itself.
Names remain the most prominent text.

Pair up to four child previews, with a full-width final row for an unpaired
child. At the two largest regular text sizes, stack each paired child's avatar
above the text. Use one column at accessibility sizes. Check the real card
with `--kin-preview main-list-ages` in Kin Dev.

Use `.kinNavigationTitle(…)` for inline screen titles. It keeps the native
navigation title and displays a `card`-size serif heading in the toolbar. The
Main list has its own wordmark. The long Contacts import heading wraps in
the form to leave room for Cancel and Import and Save.

Section headings in forms use `KinSectionHeading` (serif, not uppercased, with
the header trait). Don't use `.headline` or uppercase native headers for
section titles.

### Spacing

Use `KinSpacing` for new stacks and padding. Pick the nearest step.

| Token | Value | Typical use |
| --- | --- | --- |
| `xxs` | 2 | Title to its own subtitle lines |
| `xs` | 4 | Closely related lines in a row |
| `s` | 8 | Icon to label; compact chips |
| `m` | 12 | Avatar or badge to text; default row spacing; between help paragraphs |
| `l` | 16 | Screen-edge inset outside a Form; pinned action bars |
| `xl` | 20 | Inner padding of `KinCard` |
| `xxl` | 24 | Between editor sections and major blocks |

Inside `Form`/`List`, let the system handle row insets and section spacing.
Existing views still contain some off-scale values (3, 5, 6, 7, 10, 13, 14,
18). Leave them alone unless you are already changing that view. Don't copy
them into new code.

`KinSize.minimumTapTarget` (44 pt) is the minimum size of every tappable
element, including icon-only buttons such as the edit pencil.

### Corner radius

| Token | Value | Use |
| --- | --- | --- |
| `KinRadius.control` | 10 | Inline fields |
| `KinRadius.node` | 14 | `FamilyTreeNode` and the family tree shortcut bar |
| `KinRadius.panel` | 18 | `.kinPanel()` default: Main list rows |
| `KinRadius.card` | 22 | Hero cards: profile summary, `KinCard` |

Buttons that commit or cancel use a `Capsule`, not a rounded rectangle.

### Surfaces and depth

- **Screens** get `.kinForm()`. It hides the system list background, adds
  `KinBackdrop` (the warm glow at the top) and sets text and tint. Every
  `Form` or `List` screen and sheet uses it.
- **Form rows** use `.listRowBackground(KinTheme.editableFormRow)` on the
  section content, inside `.insetGrouped` lists.
- **Cards outside a form** use `.kinPanel(radius:)`, which gives a gradient
  fill and a 1 pt `border` outline, or `KinCard` for padded content.
- **Elevation** comes only from avatars (`kinAvatarShadow(size:)`). Cards are
  flat and are separated by their outline, not by shadow.
- **Liquid Glass** belongs only to the system: navigation bar buttons, menus,
  search and `SheetEditActions`' Cancel. Don't add `glassEffect` to content.

### Avatars and badges

| Element | Component | Size |
| --- | --- | --- |
| Adult by default | `PersonAvatar` / `InitialAvatar` (clay disc, serif initials) | 48 default, 64 in the editor |
| Profile identity | `ProfileIdentity` with the same `PersonAvatar` for a monogram or an eligible photo | 88 |
| Family tree, all ages | `PersonAvatar` with `colorByGender: true` | 42 in Tree, 38 in List |
| Child preview on the Main list | `PersonAvatar` with `colorByGender: true` | `KinTheme.childDiscDiameter` (34, scaled) |
| Pet | `PetBadge` (brown disc, accent glyph) | 34, scaled |

The family tree uses the same colors as the Main list’s child previews at
every age, including when age is unknown. Use the recorded gender to choose
blue for male, pink for female and cream for other or unspecified.
`PersonAvatar` also uses these colors for anyone known to be under 18.

Avatars are decorative (`accessibilityHidden`). The adjacent name carries the
label. An eligible photo replaces initials and keeps its original colors.

### Iconography

Use SF Symbols at the surrounding text style. Kin's established meanings are:

| Meaning | Symbol |
| --- | --- |
| Add | `plus` |
| Edit | `pencil` |
| Compare people | `arrow.left.arrow.right` |
| Family tree | `tree` |
| All people | `person.3` |
| Filter | `line.3.horizontal.decrease` |
| Menu | `line.3.horizontal` |
| More options | `ellipsis.circle` |
| About | `info.circle` |
| Delete (in menus) | `trash` |
| Private / locked | `lock` |
| External link | `arrow.up.right` |

Reuse these meanings and don't introduce a second symbol for the same one.
The pet glyphs are drawn by `PetSpeciesGlyph`. The notebook illustration is
the `notebook` asset, tinted with `accent`.

## Components

Choose by intent. In the table, “secondary” means an action users should see
without mistaking it for the primary next step.

| Intent | Use | Examples |
| --- | --- | --- |
| Primary next step in a form | `KinFormAction` | Review contact, Confirm and create contact, Add your first person |
| Secondary command below form content | `KinFormAction(primary: false)` in its own action section | Find existing contacts, Import from Contacts, Export to Contacts, This isn’t me |
| Secondary button that must stay inside a grouped form | Same component with `inFormGroup: true` | Keep a button visibly styled when it intentionally stays in its group; never substitute a plain text row |
| Destructive command below form content | `KinFormAction(role: .destructive)` in its own action section | Remove relationship, Delete person, Remove pet, Remove photo, Clear allergies, Delete all people |
| Modal navigation-bar actions | `SheetEditActions` | Tint the native Cancel glass with `KinTheme.surface` for contrast behind `KinTheme.text`. Use clay for Save, Done, or Import. |
| Profile or relationship action | One `RelationshipProfileAction` per row in a shared section | Add child, Add pet, Compare with someone, View family tree |
| Pinned or scrolling family tree shortcuts | `FamilyTreeActionBar` with the eligible relationship kinds | Parent, Partner, Child or the Add relative chooser |
| Edit alongside a person or relationship | `ProfileEditableRow` with a separate `ProfileRowEditAction` | Edit relationship, Edit person |
| Profile row that opens an editor directly | A single tappable row with a decorative `ProfileRowEditGlyph`; no duplicate edit target | Edit pet from a person’s Family section |
| Person name or heading | `KinTitle` with a `KinTitleSize`, or `.kinTitleFont(_:relativeTo:)` on a `Text`; `KinSectionHeading` for every section title, in forms and in scroll views | Profile header, section titles, About Kin |
| Person in a list | `PersonRow` (navigation) or `FamilyIndexRow` (Main list card) | All people, Main list |
| Person avatar | `PersonAvatar` (applies age and photo rules) or `InitialAvatar` | Rows, cards, editor |
| Pet species badge | `PetBadge` | Same brown gradient, rim and shadow on Main list and profile pet rows. Read the adjacent species text, not the decorative icon. |
| Person in the family tree | `FamilyTreeNode` | One tappable card per person; the center gets the accent border. Line styles come from `FamilyTreeLineStyle`, which the tree and its key (`FamilyTreeKey`) share. A long name and relationship can use the decorative avatar’s space. The List view repeats links in words and wraps the full name. |
| Padded content card | `KinCard` or `.kinPanel(radius:)` | Summary blocks outside a form |
| Feature name in a sentence | `FeatureReference` / `FeatureHelp` | “Turn on **Show on main list**…” |
| Link in explanatory text | Native `Text` with a link attribute, `accent` tint and underline | Settings in Contacts permission help; See the line key |
| Errors | `.kinError($message)` (native alert titled “Couldn’t finish”) | Save failures |
| Empty, locked or unavailable | `ContentUnavailableView` on the Kin backdrop; for a first-run screen follow the Main list empty state | Notebook locked, No matches |
| Search | `.kinSearch(query:isPresented:prompt:)` | Person pickers. The Main list uses the native search drawer with a scope-specific prompt |

### Grouped profile buttons

Each `RelationshipProfileAction` fills one list row. Let the section supply
the rounded surface and inset separators. Keep even a single action full
width. The whole row responds to a press, including space after the title.
Use `KinSize.profileActionHeight` (52 pt) as a minimum and let titles wrap.
Use `KinSpacing.l` (16 pt) side insets. At standard size, align symbols with
avatars in `KinSize.profileColumn` (38 pt), then leave `KinSpacing.m` (12 pt)
before the accent-colored body label. Start each separator at the label and
end it at the trailing inset. At `.accessibility3` and above, hide the
decorative symbol and give the title the full inset width.

Keep a person's navigation link and edit pencil independent. At accessibility
sizes, `ProfileEditableRow` puts a labeled edit button directly below the
related information. Its spoken label still names the people involved.
Pet rows keep their single edit target. Use `KinFormAction` for commands
below form fields, including destructive actions.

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
- Put the destructive action last on a screen, below secondary actions.
- Check that long labels wrap, disabled actions stay disabled, and the full
  button remains reachable at both standard and largest accessibility text
  sizes.

## Screen recipes

Start a new screen from the closest recipe and the existing screen it names.

**List screen** (Main list, All people;
[ContentView](../Kin/ContentView.swift)). Inline navigation title with
`KinTitle` in the principal slot. Glass toolbar buttons with SF Symbols, and
search through `.kinSearch`. Rows are `.kinPanel()` cards or `PersonRow`s.
Filtered-out results get an empty state with a “Clear search and filters” path.

**Main navigation menu.** Use the native SwiftUI `Menu` with a fixed order.
The compact `ControlGroup` presents Main List, All People and Family Tree
with labels and SF Symbols; selection is native, separate from the icon.
At larger text sizes use vertical menu rows. Separate this group from About
and Data Management using a native divider. Use title case for menu labels,
not for the existing screen headings. Never place bulk deletion in the main
menu.

**Data Management.** Push a native navigation screen with a back button.
Show a notebook summary, count and local-storage explanation; put the full
deletion scope and irreversible-action warning before the shared destructive
`KinFormAction`. Require the existing confirmation and retain its safeguards,
failure recovery and empty/locked disabled state. No change to notebook
storage, scope, Contacts or backups.

**Profile** ([PersonDetail](../Kin/Views/PersonDetail.swift)). Start with
an `.insetGrouped` list and `.kinForm()`. Center `ProfileIdentity` on the
backdrop. The monogram or eligible photo sits above the full `KinTitle`
(`profile`) and any known age or connections. Keep **Edit** and Back in
the navigation bar. Show the inline title when the identity scrolls away.

Use a `KinCard` for the birthday or age estimate, grade, recorded allergies,
relationship to you and notes. Let facts stack when needed. Keep the full
note below the facts and divide them only when both are present. Omit an
empty card. Always show a single **Family** section, even without links.
List recorded partners, children, parents and pets first. Keep each person's
navigation link separate from the `ProfileRowEditAction` pencil and pets as
direct editor rows. Group all eligible `RelationshipProfileAction` add commands
below those rows in a consistent order (partner, child, parent, pet), at every
text size. Never move an add command into a different section after linking.
Preserve age restrictions. Keep derived relatives separate. Use **Family tree** for the comparison
and tree actions when there are no derived relatives. Show recorded gender
and list visibility under **Details**.

**Editor sheet** ([PersonEditor](../Kin/Views/PersonEditor.swift),
[QuickAddPersonView](../Kin/Views/QuickAddPersonView.swift)). A
`NavigationStack` in a sheet: inline title, `SheetEditActions` (Cancel / Save),
and `.kinForm()`. Fields are grouped under `KinSectionHeading`s, with native
pickers and toggles. Below the fields come secondary `KinFormAction`s and
then the destructive `KinFormAction`, each with its helper text directly
underneath. Cancel discards the draft; only actions whose help text says so
commit immediately.

Use `.kinBirthdayWheel()` on the native birthday wheel in a navigation
stack. It shares the backdrop, spacing and title for person and pet birthdays.

**Person names.** Use [PersonNames](../Kin/Core/PersonNames.swift) from the
store for visible names, search and VoiceOver. Supply the parent's ID for
children on that parent's card, profile and relationship editor. Elsewhere
use the shared label. Show a known age alongside a generated child label in
All people. Only the native child order picker in Edit relationship shows
the calculated position (“Automatic - First”). A correction applies to one
parent. Shared labels keep their own age order. Keep generated text out of
name fields and Contacts.

**Chooser** ([PersonChooser](../Kin/Views/KinshipViews.swift),
`ExistingPersonPicker`). A searchable list with guidance in the header in
`helperText`. Rows show the name, plus a caption-sized “Notebook reference”
when names collide. There is a Cancel-only `SheetEditActions`.

**Visual explainer** ([FamilyTreeView](../Kin/Views/FamilyTreeView.swift)). A
native segmented picker switches between the visual and an equivalent
accessible List view. A one-line explanation with a link to the key sits
above. Group eligible add actions in a single rounded bar below its caption.
Use `FamilyTreeActionBar`. It arranges `RelationshipProfileAction` buttons
in equal-width slots with inset vertical rules. If the longest title cannot fit in every
slot, show **Add relative** and the existing chooser. Pin the bar at the
bottom unless the accessible List needs to scroll it with the content.

**Empty and locked states.** `ContentUnavailableView` for system-level states.
Kin's own empty states follow one pattern: an accent-tinted illustration or SF
Symbol (`.largeTitle`, `.imageScale(.large)`), a serif title
(`.kinTitleFont`), a `KinTheme.secondary` explanation, and Kin buttons. The
first-run Main list uses the `notebook` illustration, a `brand`-size headline,
one primary `KinFormAction` and the “Private, on your iPhone” caption. The
Family tree's empty state follows it, with a 56 pt (`@ScaledMetric`) `tree`
symbol in place of the illustration. Don't use `ContentUnavailableView` when
the state has a Kin button: its actions area shrinks the button to its label.
Filtered results (No matches, No people in this category) use a symbol, a
`profile`-size title, and a secondary `KinFormAction` for the alternative
above the pinned primary “Clear search and filters”.

**Confirmations.** Native `.alert` or `.confirmationDialog` with
`role: .destructive` and `.kinDestructiveText()`, plus an explicit Cancel. The
title names the action (“Remove relationship?”), and the message states the
scope.

## Accessibility

- Support Dynamic Type through `.accessibility5`. Use `@ScaledMetric` for any
  fixed dimension that sits beside text (disc sizes already do). Let rows
  switch to vertical layouts at accessibility sizes, as
  `ProfileRowEditAction` and `FamilyIndexRow` do.
- Hide decorative images (avatars, badges, glyphs) from VoiceOver. Give
  combined rows one meaningful label. Mark headings with `.isHeader`.
- Spoken text should be natural: `SchoolGradeLabel` and `spokenAgeOrGrade`
  read “~5 years” as “Approximately 5 years”.
- Respect Increase Contrast. `helperText` and `ConfirmationLabel` already
  adapt.
- Keep every tappable element at least `KinSize.minimumTapTarget`.

## Enforced rules

`python3 scripts/check-design.py` runs in CI. It scans `Kin/**/*.swift` (all
files except `Theme.swift`) and fails on:

| Rule | Fails on | Use instead |
| --- | --- | --- |
| `raw-color` | `Color(red:…)`, `UIColor(white:…)`, `#colorLiteral`, `Color("Asset")` | A `KinTheme` member |
| `named-system-color` | `.blue`, `Color.red`, `.tint(.orange)` | `KinTheme`; `KinTheme.destructive` for red |
| `system-hierarchical-style` | `.foregroundStyle(.secondary)` | `KinTheme.text` / `secondary` / `helperText` |
| `custom-font` | `Font.custom`, `UIFont(name:)` | `KinTitle` or a system text style |
| `fixed-font-size` | `.system(size:)` | A Dynamic Type style or `KinTitleSize` |
| `radius-literal` | `cornerRadius: 12`, `radius: 20` | A `KinRadius` token |

Code that predates the check is counted per file in
[`scripts/design-baseline.json`](../scripts/design-baseline.json). A file may
go below its count but never above it. When you remove an occurrence, lower
the number in the same change. A line ending in
`// design-exception: <reason>` is skipped. Use that marker, or raise a
baseline count, only after the owner has reviewed the design.

The script can't judge intent. Choosing the right component, wording and
layout is still a review responsibility.

## Changing the design system

1. Look for an existing component and screen with the same intent. Most needs
   are already covered.
2. If nothing fits, describe the proposed variant or token, with a synthetic
   screenshot, and get the owner's approval before building it.
3. Add the token to `Theme.swift` (colors as named assets in
   `Assets.xcassets`), or add the component to the shared layer. Keep
   interactions native, and use a `ButtonStyle` if a reusable style is the
   right abstraction.
4. Add or update its Design Gallery example. Update this guide's tables in
   the same PR.
5. Check representative callers at standard and largest text.

## Known deviations

These predate this guide and are kept for now. Don't copy them; fix one only
as an approved, scoped change.

- `FamilyTreeKey` draws its miniature node samples with 5 and 6 pt radii,
  scaled down from `KinRadius.node`.
- The About Kin logo is clipped at 16 pt, the app-icon mask for a 74 pt
  logo. This is a reviewed `design-exception`.

## See the real components

In Xcode select **Kin Design Gallery**, choose an iPhone simulator, and Run.
Toggle **Largest accessibility text** to compare it with standard text. The
gallery shows the shared components first, then the foundations (color, type,
spacing, radius, avatars). Compare short and long labels in **Grouped profile
buttons**, the pencil and labeled action in **Relationship editing**, and
the bar and chooser in **Family tree shortcuts**. The examples reuse the live components. The
gallery opens no notebook or Contacts, and its buttons don't save or delete
anything. It isn't available in the production Release build. The equivalent
debug launch argument is `--kin-design-gallery`.

To see real screens with synthetic data, launch a Debug build with
`--kin-preview family-tree` (or `identity-card`, `index-pets`, `relationships`, `babies`). These
notebooks are memory-only.

When changing a style, compare enabled and disabled examples, tap the
controls, and check wrapping and contrast at both text sizes. On a phone,
check that VoiceOver reads meaningful labels and roles, and that navigation
and cancellation still work.
