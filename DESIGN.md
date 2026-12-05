# tana — Halo Design Specification

Normative specification for the **Halo** visual direction (prototype variant I) in the tana Dart mobile app. `MUST` / `MUST NOT` are normative. The accepted reference is the Halo Home and Settings screens in light and dark themes.

## 1. Scope and reference

**Status.** Halo is the accepted visual direction, validated in light and dark themes.

**In scope.** Halo Home and Settings, plus the shared tokens, materials, accessibility rules, and total/settings semantics in this document. Detail, Add, and Edit still use the Nacre indigo envelope in the prototype; the target MUST reuse their structure and apply the Halo background, cards, and controls without changing the flows or hierarchy in §3.

**Out of scope.** Software architecture, persistence, sync, and new features.

**Prototype.** Local-only and git-ignored: `docs/prototypes/tana-prototype.html`. It may be absent from a fresh clone; this document is the self-contained, normative source of truth. When present, open it with these query strings:

| Theme | 0 preorders | 1 preorder | 6 preorders (long names) |
|---|---|---|---|
| Light | `?variant=I&theme=light&preorders=0` | `?variant=I&theme=light&preorders=1` | `?variant=I&theme=light&preorders=6` |
| Dark | `?variant=I&theme=dark&preorders=0` | `?variant=I&theme=dark&preorders=1` | `?variant=I&theme=dark&preorders=6` |

- `preorders=6` is the long-name stress case.
- Screens are reached from Home: item card → detail; add button → Add; Réglages pill → Settings. The prototype exposes no deep links.
- Verification views: 390×844 and 320×640, light and dark, with 0/1/6 preorders. Check focus order, focus rings, Enter/Space activation, no horizontal scrolling, and a local `file://` load.

## 2. Intent

Halo is a bright, compact expense notebook:

- a **diffuse blue light** at the top of the screen, with no image or illustration;
- **opaque, very soft cards** raised by a light shadow, with no heavy border;
- **selective frosted glass** reserved for secondary controls, never for cards;
- **notebook density**: compact dates, aligned amounts, discreet separators;
- the 棚 seal as the only signature, with no literal Japanese ornament.

Legibility over material: glass and gradients MUST NOT reduce text contrast.

## 3. Structure and navigation

### 3.1 Home

Fixed vertical order:

1. **Header**: 棚 seal + "tana" left; "Réglages" pill right.
2. **Month**: title of the displayed month and year (e.g., "Décembre 2026"), first letter capitalized at display, then the summary block.
3. **Summary**: eyebrow "Total du mois en cours" when the shown month is the calendar month and "Total du mois" otherwise, then the large total, inclusion note, and "Ajouter une dépense" button.
4. **"À recevoir"**: two-digit counter, then one card per preorder in the month.
5. **"Dépenses"**: counter, then one continuous panel listing the month's movements.

The order is fixed. The total and add button MUST be visible without scrolling on a 390×844 screen; lists follow.

**Header.** Transparent over the gradient. Seal 25 px, indigo `#425786` light / `#647cab` dark. "tana" uses the wordmark token. The Réglages pill is glass; see §8.3. No divider below the header.

**Month and summary.** The month title uses the Month title token. The calendar month is the only month with a title cue: its title sits on a solid Halo indigo rectangle — `#33456e` light / `#5b6b92` dark — with a small 7 px radius and white text (`#ffffff`), which keeps at least 5:1 contrast in both themes. The rectangle fits the text footprint only: it is aligned left on the title text, uses 7 px horizontal and 2 px vertical padding, and never spans the row, adds a row, or changes the row height. Every other shown month has no background and uses `--soft`, so the distinction never depends on the reset control alone. The total uses the Month total token and is the strongest typographic element on the screen. The note uses the Summary note token in the secondary color. The eyebrow reads `Total du mois en cours` only when the shown month is the device’s calendar month, `Total du mois` for every other month; the longer literal never adds a row.

The month title is a live heading. Non-glass chevrons beside it move one month at a time in either direction. They have 44 × 44 px minimum targets, visible focus, and the accessible labels `Mois précédent` and `Mois suivant`. The corresponding arrow is disabled at the first or last supported month. Changing month keeps focus on the arrow. While the month is pinned, a non-glass today control appears in the same row immediately before the chevrons, with a 44 × 44 px minimum target, visible focus, the tooltip and accessible label `Mois en cours`. It never adds a row to the month block.

Home opens on the device’s current month. Browsing away pins the selected month through resume, clock changes, retries, Settings, and saves. Stepping onto the current month or selecting `Mois en cours` resumes following the device month. `Mois en cours` is visible only while pinned; selecting it returns focus to the heading. Whether the shown month is the calendar month is decided by the device clock alone, never by the pin: a pinned future month that the clock reaches keeps its pin and reset control but is then titled and labelled as the current month. A loading or failed read MUST NOT show rows or a total from another month. Add still defaults to the real local date, even while browsing another month.

**Add.** Primary action, content-width pill (not stretched); see §8.2.

**À recevoir.** Each preorder is a full-width card-button:

- grid `3.3rem minmax(0,1fr) auto`, gap 13 px;
- date tile 3.3 rem wide, `date-face` background; day uses the Date day token; abbreviated month uses the Date month token;
- name uses the Preorder name token and may wrap;
- amount below the name, Preorder amount token, secondary color, not pushed right;
- chevron 15 px, secondary color, vertically centered;
- card panel (see §7); no separator.

**Dépenses.** One panel (see §7) contains all rows. Each row is a full-width button:

- grid `3.8em minmax(0,1fr) auto`, gap 8 px;
- short date left, Expense date token, secondary color;
- name uses the Expense name token; below it the movement type with a 14 px icon (bag = payment, arrows = subscription), Movement type token, secondary color;
- amount right, Expense amount token, max-width 7em, may wrap;
- wave separator between consecutive rows only, never before the first or after the last (see §5.5);
- rounded first-row top corners and last-row bottom corners (see §7), so the hover background follows the panel.

**Empty states.** `Aucune précommande ce mois-ci.` in a panel card in À recevoir. `Aucune ce mois-ci.` as plain text in the Dépenses panel.

**Hover.** Preorder cards and expense rows take `date-face` as background. In dark theme this lightens the surface and drops the secondary amount below 4.5:1; the target MUST preserve text contrast in the hover state (see §8.5).

### 3.2 Detail

Structure: Retour, type eyebrow, title, amount, property list, then the actions.

| Element | Specification |
|---|---|
| Eyebrow | `Précommande`, `Abonnement`, or `Paiement`. |
| Title | Detail/wizard title token; wraps and allows long-word breaks. |
| Amount | Detail total token, `night` color, margins `14px 0 26px`. |
| Properties | `dt` / `dd` rows separated by a rule, 14 px vertical padding; label left in secondary color, value right at weight 600; value may wrap. |
| Actions | A saved one-off payment has a full-width "Modifier" button with a pencil icon and a separate "Supprimer" text button in the error color. A past recurring entry has `Corriger ce montant`. Actions affecting the series are grouped separately under `Récurrence`. |

Property rows by type:

| Type | Rows in order |
|---|---|
| Précommande | `Récurrence · Ponctuelle`; `Date de sortie · 8 décembre 2026`. |
| Abonnement | `Récurrence`; `Date du premier prélèvement` (original start date); `Échéance` (date of the selected occurrence). |
| Paiement | `Récurrence`; `Date du paiement` (date of the one-off payment or selected recurring occurrence). |

If a saved source name differs from the title, show it as `Source` before the other properties. Removing a source from the catalog does not remove its name from existing fiches.

Detail does not use a content card; it sits directly on the app light.

For a one-off payment, "Supprimer" on Detail opens a confirmation titled `Supprimer ce paiement ?` with the text `Ce paiement sera définitivement supprimé.`. `Annuler` has initial focus. `Annuler`, Back, and tapping outside close the confirmation without changing the payment. Selecting `Supprimer` in the dialog permanently removes this payment and returns to Home with the month’s list and total refreshed.

If deletion fails, Detail stays open and announces `Impossible de supprimer le paiement.`. A retry requires confirmation again. Deleting a one-off payment is not how a recurring charge is stopped.

Recurring Detail shows the selected occurrence’s amount and saved source. It shows `Fin de la récurrence` when an end is scheduled or already effective. `Changer le montant` is available when the series has a due date remaining; `Arrêter la récurrence` is available only if a due remains and no end is set.

- **Changer le montant** opens with an empty `Montant (€)` and a `Date d’effet` set to the next eligible due. The date may be today or later, but must be before a scheduled end. `Enregistrer le montant` applies the amount from that date until the next scheduled change.
- **Arrêter la récurrence** shows only `Date d’effet`, initially the next eligible due. `Confirmer l’arrêt` removes dues on and after the chosen date, preserving earlier ones.
- **Corriger ce montant** is available only on a due strictly before today. It shows a read-only `Échéance` and the current amount prefilled. `Enregistrer la correction` changes only that due and returns to Detail, which focuses the title and announces `Montant corrigé.` Home refreshes the month being browsed.

Retour or Back before saving makes no change and restores focus to the Detail title. A write failure keeps the draft intact and announces `Impossible d’enregistrer la modification.` A saved price change or stop returns to Home and refreshes the month being browsed. Closing recurring Detail restores focus to the Home month heading.

### 3.3 Add

Panel-by-panel wizard with one central decision per screen. Sticky top bar: "Retour" left, `Étape 01 · Type` right (two-digit step number). Context eyebrow: `Nouvelle fiche`, the chosen type, or the name entered from the amount step.

| Step | Content | Advance |
|---|---|---|
| Type | Two cards: `Abonnement` (arrows icon) and `Paiement` (bag icon). | Choice → Service or Name |
| Service | Grid: `Autre`, then favorites, then remaining sources. | Choice → Name (`Autre`) or Amount (listed source) |
| Name | Name field; for a payment, an optional source control, then a full-width `Précommande` row with the checkbox on the right. | `Suivant` |
| Montant | Prominent amount field, `inputmode="decimal"`, placeholder `0,00`. | `Suivant` |
| Récurrence | `Une seule fois`, `Tous les mois`, `Tous les ans`, according to type. | Choice → Date or Summary |
| Date | Explicitly chosen `Date de sortie` (preorder) or `Date du premier prélèvement` (recurring, defaults to today). | `Suivant` |
| Récapitulatif | Type, name, amount, recurrence, date; date editable for a one-off payment. | `Enregistrer` |

Branches:

- A subscription goes through Service; `Autre` opens the free-name field, and `Suivant` continues without a source. That Name step also offers `Créer une source`, which opens the Settings source editor prefilled with the draft name and an optional logo: an explicit `Créer` saves only the reusable source, selects it, and advances to Amount exactly as a listed source does, while `Annuler` or Back leaves the Name step and the draft unchanged. A listed source supplies the name and advances directly to Amount, skipping Name.
- For a payment, `Choisir une source` opens an optional picker shared with subscriptions; its first card is `Autre`. Selecting a source proposes its name only if the title is blank or still matches the previous source. `Autre` closes the picker, returns to Name and clears the selected source reference without altering the title. Retour or Back cancels the picker, keeps the current selection, and returns focus to its launcher. Removing the source leaves the title in place. The summary shows `Source` after `Nom` only when the two differ.
- A preorder is a one-off payment: the `Précommande` checkbox forces recurrence to `Ponctuelle` and changes the date label to `Date de sortie`. The Récurrence step remains but offers only `Une seule fois`.
- A payment may be one-off, monthly, or yearly. A subscription may be monthly or yearly.
- A one-off payment has no Date step: its date is today and remains editable at the summary. To change the first-charge date of a recurring entry, use Retour from the summary to Date.
- When the Amount step opens, its field receives focus synchronously on render, requesting the decimal keyboard. The Name step focuses its first field the same way.
- Validation: name non-empty and amount strictly greater than zero. On failure, show `Indiquez un nom.` or `Indiquez un montant supérieur à zéro.` on the field.
- The primary button reads `Suivant` until the summary, then `Enregistrer`.
- Saving a payment or subscription returns directly to Home and announces `Fiche enregistrée.` through the Home status region. If the entry is due in the displayed month, its row opens Detail, even when its due date is after today. An entry that starts in a later month is saved without changing the displayed list or total.

Presentation: choice cards and fields follow §7. `Autre` comes first when available, followed by favorite sources and then remaining sources. Within each group, custom sources come first in alphabetical order, then built-in sources in their usual order. A small filled star marks each favorite card and its accessible label includes `source favorite`. The star is not a separate control: the card selects the source, and favorites are managed in Réglages → Sources. Every source card shares one size in the two-column grid; long names wrap to two lines and are visually ellipsized while their full label stays announced. The `Précommande` row is a single touch target at least 52 px high, with the checkbox on the right.

### 3.4 Edit

From Detail, "Modifier" opens a form titled "Modifier la fiche" with, in order: Nom, Montant (€), Type, Récurrence, Date, then "Enregistrer les modifications".

- Type (`Paiement` or `Précommande`) and `Récurrence · Ponctuelle` are read-only. Edit Nom, Montant (€), or the date (`Date du paiement` or `Date de sortie`).
- Retour and system Back discard unsaved changes.
- Saving updates the record, returns to Detail, and announces `Fiche enregistrée.` through the status region.
- Home recalculates the displayed month. If the date moves outside that month, the updated Detail stays open and the payment no longer contributes to that month’s list or total.

### 3.5 Settings

Dedicated screen reached from the Home pill, with Retour at the top.

1. Eyebrow `Préférences`, title `Réglages`.
2. **Thème** block: `Suivre le système ou forcer un mode.`, then a three-choice segmented control: `Système` / `Clair` / `Sombre`. Geometry and active state are in §8.3.
3. **Inclure les précommandes dans le total** block: description `Les précommandes restent visibles dans « À recevoir ».`, switch on the right (geometry in §8.3).
4. **Sources** row: opens a catalog with `Créer une source`, `Favoris` when nonempty, `Mes sources`, and `Sources intégrées` when any built-in sources are unpinned. Pinned sources appear only in `Favoris`. When every custom source is pinned, omit `Mes sources`; when none exists, show `Aucune source personnalisée.`. Built-in sources are read-only except for favorite status. Both Add pickers use the saved order after relaunch.

The theme applies immediately to every screen and the selected mode survives a normal close and relaunch. Système follows changes to the device theme; Clair and Sombre override it. The inclusion setting affects only the total and its note. Retour returns to Home and restores focus to the Réglages pill.

Creating a source requires a nonblank name that does not match an existing source, ignoring surrounding whitespace and case. `Supprimer` on a custom source requires confirmation, with `Annuler` focused initially. Confirming removes it from the pickers but leaves existing fiches and totals unchanged. Returning to Réglages restores focus to the `Sources` row.

The star beside each name adds or removes the source from favorites, with or without a logo. The existing state stays visible until saved. Success is announced and focus goes to `Créer une source`; a write failure leaves the order unchanged, announces `Impossible de modifier les favoris.` on that row, and returns focus to its star for retry. Deleting a source also removes its favorite status; a newly created source starts unpinned. Changing favorites never affects existing fiches or totals.

The source editor offers `Choisir un logo` after the name. Opening the picker downloads the Dashboard Icons catalog from jsDelivr; service names and aliases are searched on the device. Visible online results show decorative previews when available. The CDN receives the identifiers of images requested for those previews, not the query or ledger data. Failed previews leave the result name usable; only a logo committed with its source is stored permanently. The bundled results remain available if the catalog cannot be loaded. A source may be saved by name alone. `Crédits des logos` stays reachable and returning preserves the query. Selecting a result or returning restores focus to the editor’s logo control. `Changer le logo` and `Retirer le logo` change only the draft; `Créer` or `Enregistrer` commits it.

Each custom source offers `Modifier le logo` and `Supprimer` below its wrapping name, even in `Favoris`. Cancelling an edit restores focus to that source’s edit action. A saved logo is decorative and appears in the source catalog, both Add source pickers, and the selected payment-source control. Downloaded images are kept on the device and shared by sources using the same logo. Removing the last reference deletes the image; displaying a saved logo never requires the network. A source whose logo is unavailable remains usable by name. Existing fiches keep the source name recorded when they were saved; changing or removing a logo does not affect them.

## 4. Total and preorder semantics

- The month total adds one-off expenses in the month, recurring dues, and, **by default, preorders whose release date falls in the month**.
- The inclusion switch is on by default. Turning it off removes preorders from the total without removing them from "À recevoir" or changing its counter.
- The summary note reads `Précommandes du mois incluses.` or `Précommandes du mois exclues.` according to the switch.
- A preorder from another month appears in neither the list nor the total.
- A monthly recurring item starts at its first charge and is then due every month, on the day of that first charge, clamped to the last day of the month when necessary.
- A yearly recurring item is due only in its anniversary month.
- Recurring dues before today retain their dated amount and saved source across relaunch. Dues today and later use the amount scheduled for the actual due date. A price or stop boundary applies on the selected date, including an end-of-month clamped due that falls on it. Correcting a past due changes only that date’s amount and month total.
- A one-off expense counts only in its own month.
- The total is always formatted in euros with locale `fr-FR`, two decimals, and tabular figures.

## 5. Tokens and materials

### 5.1 Halo palette

| Role | Token | Light | Dark | Use |
|---|---|---|---|---|
| Background | `--paper` | `#edf1f8` | `#2b3752` | app base, mobile background |
| Card | `--panel` | `#fafbff` | `#42506f` | preorders, expenses, Settings blocks |
| Text | `--ink` | `#212e49`* | `#edf2ff` | titles, amounts, labels |
| Secondary text | `--soft` | `#465471` | `#c9d5ef` | notes, secondary amounts, metadata |
| Rule | `--line` | `#c2ccdb`* | `#57658a` | wave separators |
| Background top | `--upper` | `#cfddff` | `#3a4763` | vertical gradient |
| Right flare | `--flare` | `#789cff` | `#4d68d6` | upper-right halo; active switch track in dark |
| Center mist | `--mist` | `#adadff` | `#5d61a8` | central halo |
| Left light | `--light` | `#effaff` | `#4f6994` | upper-left halo |
| Date surface | `--date-face` | `#e7edfc` | `#5b6b92` | date tiles, segment track, switch track |
| Date ink | `--date-ink` | `#344d81` | `#f0f4ff` | date digits, plus icon, switch border |
| Glass | `--control` | `#ffffff65` | `#ffffff24` | Réglages pill background |
| Glass rim | `--control-rim` | `#ffffffc9` | `#ffffff70` | glass border |
| Card shadow | `--panel-shadow` | `0 3px 14px #253c6810` | `inset 0 1px 0 #ffffff1f, 0 3px 14px #0e1b3a70` | card elevation |
| Primary top | `--halo-top` | `#4a5e8f` | `#5c70a3` | primary gradient |
| Primary bottom | `--halo-bottom` | `#33456e` | `#465a88` | primary gradient |
| Primary rim | `--halo-rim` | `#8ea3ce` | `#a3b6dd` | primary border |
| Focus | `--focus` | `#4c6aa8` | `#c3d4ff` | focus ring |
| Browser chrome | `theme-color` | `#cbd8f7` | `#3a4763` | system bar |

\* Light `--ink` and `--line` are inherited from the indigo envelope (`#212e49`, `#c2ccdb`); Halo redefines them only in dark. Keep them unchanged.

### 5.2 Secondary screens

These screens still use the Nacre indigo envelope in the prototype. To implement them consistently, reuse the structures and components in §3, then apply the Halo language; until that migration, the prototype uses these exact values:

| Role | Token | Light | Dark |
|---|---|---|---|
| Background | `--paper` | `#edf2f8` | `#34445c` |
| Text | `--ink` | `#212e49` | `#f4f7ff` |
| Secondary | `--soft` | `#465873` | `#d1dff2` |
| Rule | `--line` | `#c2ccdb` | `#60738d` |
| Accent | `--accent` | `#485491` | `#cbd5ff` |
| Deep | `--night` | `#354673` | `#dce6ff` |
| Wash | `--wash` | `#dbe4f3` | `#526683` |
| Field | `--input-face` | `#f9fbff` | `#455a78` |
| Field rim | `--input-rim` | `#7e91af` | `#91a5c1` |
| Key surface | `--key-face` | `linear-gradient(165deg, #fbfdff, #dce6f4)` | `linear-gradient(160deg, #58708f, #4a5d7b)` |
| Key rim | `--rim` | `#aabbd1` | `#8397b4` |
| Foot | `--foot` | `#97aac5` | `#27374f` |
| Key shadow | `--key-foot` | `#222e51` | `#223047` |
| Focus | `--focus` | `#3b4fa5` | `#dee9ff` |
| Primary surface | `--action` (fallback `--night`) | `#354673` | `#55699b` |

The Nacre envelope uses `--gutter: clamp(16px, 5vw, 25px)`, a 22 px app radius on desktop, and this key shadow: `inset 0 1px 0 var(--glint), 0 2px 0 var(--foot), 0 5px 9px -3px var(--shadow)`. Its background is a radial opaline gradient; the Halo target MUST replace it with the light background in §5.3.

### 5.3 Halo light background

Four layers, in this order, on the app:

```css
background:
  radial-gradient(ellipse 75% 150px at 100% 96px, var(--flare), transparent 90%),
  radial-gradient(ellipse 62% 115px at 74% 184px, var(--mist), transparent),
  radial-gradient(ellipse 85% 180px at 0 170px, var(--light), transparent),
  linear-gradient(var(--upper), var(--paper) 330px);
```

The vertical gradient starts at the top and reaches `--paper` at 330 px. Halos overlap without a visible edge. No motif may pass in front of content.

### 5.4 Seigaiha behind the month

A very discreet engraved seigaiha sits behind the month block (title + summary). It is denser at the upper right, then fades toward the total and the edges.

- Two offset wave grids: tile 26 × 13 px; the second grid offset by 13 px / 6.5 px.
- Pattern: concentric rings cut with `radial-gradient(circle at 50% 100%, ...)` at radii 4–5.5 px, 9–10.5 px, and 12–13 px.
- Color: `#31456f` at 14% in light; `#e9efff` at 12% in dark.
- Area: `inset: -16px 0 -12px` relative to the month block, behind content (`z-index: -1`).
- Mask: intersection of a 100° horizontal fade, a vertical fade, and an ellipse at `88% 4%`. The pattern is strongest behind the title, then dissolves before the total.

Pattern formula:

```css
--wave: radial-gradient(circle at 50% 100%,
  #0000 0 4px, currentColor 4px 5.5px,
  #0000 5.5px 9px, currentColor 9px 10.5px,
  #0000 10.5px 12px, currentColor 12px 13px,
  #0000 13px);
background:
  var(--wave) 0 0 / 26px 13px repeat,
  var(--wave) 13px 6.5px / 26px 13px repeat;
```

Seigaiha is a background texture, never a frame or a section separator.

### 5.5 Expense wave rhythm

Between two expense rows, place a 4 px high wave-tooth separator at `top: -2px`, with 2.4–3.2 px circles spaced 9 px apart:

```css
background:
  radial-gradient(circle at 50% 100%,
    #0000 0 2.4px, currentColor 2.4px 3.2px, #0000 3.2px)
    0 0 / 9px 4px repeat-x;
```

The color is `--line`. The separator appears only between rows, never at the panel ends. It echoes seigaiha without repeating it.

## 6. Typography

System stack: `system-ui, -apple-system, BlinkMacSystemFont, "Segoe UI", sans-serif`.

| Element | Size | Weight | Line height | Tracking |
|---|---|---|---|---|
| Wordmark | 23 px | 720 | 1 | `-0.07em` |
| Month title | `clamp(20px, 5vw, 25px)` | 550 | 1.13 | `-0.04em` |
| Month total | `clamp(40px, 11vw, 54px)` | 630 | 1.05 | `-0.05em` |
| Summary eyebrow | 12 px | 640 | 1.45 | `0.025em` |
| Summary note | 12 px | 400 | 1.55 | normal |
| Section title | 19 px | 650 | 1.25 | `-0.045em` |
| Counter | 11 px | 640 | 1.45 | `0.025em`, tabular |
| Preorder name | 16 px | 650 | 1.25 | `-0.024em` |
| Preorder amount | 12 px | 500 | normal | normal |
| Date day | 20 px | 650 | 1.04 | tabular |
| Date month | 11 px | 625 | normal | normal |
| Expense name | 14 px | 650 | 1.25 | normal |
| Expense date | 12 px | 600 | 1.4 | tabular |
| Movement type | 12 px | 400 | 1.4 | normal |
| Expense amount | 13 px | 700 | normal | `-0.012em` |
| Settings title | `clamp(29px, 7vw, 36px)` | 650 | 1.1 | `-0.055em` |
| Settings block title | 15 px | 680 | normal | `-0.02em` |
| Settings description | 12 px | 400 | 1.5 | normal |
| Switch label | 14 px | 660 | normal | `-0.012em` |
| Switch help | 12 px | 500 | 1.5 | normal |
| Theme segment | 13 px | 620 | normal | normal |
| Detail / wizard title | `clamp(29px, 7vw, 37px)` | 680 | 1.13 | `-0.055em` |
| Detail total | `clamp(37px, 10vw, 50px)` | 590 | 1.05 | `-0.065em`, tabular |
| Fields | 16 px | 400 | normal | normal |

The total and all amounts use `font-variant-numeric: tabular-nums`. Long titles are never truncated with an ellipsis: they wrap, and `overflow-wrap: anywhere` applies to names and amounts.

## 7. Spacing, radii, and density

Named surfaces:

- **Panel**: `--panel` background, 18 px radius, `--panel-shadow`.
- **Pill**: 100 px radius.
- **Key**: 13 px radius; the Nacre key treatment is defined in §8.3.

| Layout | Value |
|---|---|
| App maximum width | 458 px, centered; full width at ≤ 500 px |
| Side gutter | `clamp(16px, 5vw, 25px)` |
| Page padding | `10px clamp(16px, 5vw, 25px) 32px` |
| Header | side margin = gutter; padding `17px 0 14px`; Halo reduces it to `14px 0 6px` |
| Month block | padding `10px 0 4px` |
| Summary | margin-top 15 px |
| Add button | margin-top 14 px |
| Sections | margin-top 24 px |
| Section header | margin-bottom 9 px |
| À recevoir list | gap 6 px |
| Preorder card | padding `10px 15px 10px 10px` |
| Expense panel | padding `5px 12px` |
| Expense row | padding `9px 0` |
| Choice cards | 2 columns, gap 10 px, min-height 92 px, padding 14 px, radius 13 px, 26 px icon above label |
| Form fields | gap 17 px; min-height 50 px; radius 11 px; 16 px text |
| Settings blocks | padding 16 px, gap 12 px |

Radii:

| Element | Radius |
|---|---|
| Pill (Add, Réglages) | 100 px |
| App | 22 px desktop, 0 on mobile |
| Cards, panels, Settings blocks | 18 px |
| Long primary button | 14 px |
| Keys (Retour, choices, preorder row) | 13 px |
| Expense list ends | 13 px |
| Date tile | 12 px |
| Fields, segment label | 11 px |
| Theme segment | 15 px |
| Switch | 99 px |

Density: keep the preorder list airier than the expense ledger; both stay compact while leaving at least 44 px of touch height for every target.

## 8. Materials, controls, and states

### 8.1 Layers

- Halo background from §5.3; no app border on mobile.
- Panels are opaque (see §7). In light theme, a card differs from the background only by 1.1:1 luminance plus the shadow; do not add a border. In dark theme, the gap is 1.47:1 and a light inner rim reinforces elevation.
- Glass (`backdrop-filter: blur(14px)`, `--control` background, `--control-rim` border) is reserved for the Réglages pill. Cards are never glass.
- The add button and primary actions are never glass; they use the tonal `--halo-top` → `--halo-bottom` gradient.

### 8.2 Primary button

- Vertical gradient, 1 px `--halo-rim` border, radius from §7 (100 px for the add pill), minimum height 46 px.
- Disabled: flat `--paper` surface, 1 px `--line` border, `--soft` label, no gradient or shadow. Size stays the same.
- Light relief: `inset 0 1px 0 #ffffffb8`, `inset 0 -1px 0 #1a27458a`, `0 2px 7px #2032524d`. Dark relief: `inset 0 1px 0 #ffffff4d`, `inset 0 -1px 0 #16223ba8`, `0 3px 8px #0d1830a8`.
- Hover: `filter: brightness(1.06)`.
- Active: translate down 1 px; shadow `inset 0 2px 5px #101c3399`.
- Focus: 3 px `--focus` ring, 3 px offset.
- Transition 0.1 s; remove it under `prefers-reduced-motion`.
- The add pill is content-width, with padding `8px 17px 8px 11px` and gap 8 px. Its plus glyph sits in a 24 px `date-ink` disc with `date-face` glyph color.

### 8.3 Secondary controls

- **Réglages pill**: glass, 17 px icon, 13 px / 650 label, minimum height 44 px, 3 px focus ring, 1 px press translation.
- **Nacre keys** (Retour, choice cards, preorder row): `--key-face`, `--rim` border, key shadow from §5.2; hover/selected state on `--wash` with `--accent` border; press translation 2 px plus inner shadow.
- **Theme segment**: `date-face` track with 44 px choices (see §7). The active choice uses the `panel` background, `date-ink` text, a white inner rim, and a small shadow.
- **Switch**: 50 × 30 px, `date-face` track bordered with `date-ink`, 18 px knob. Active in light: `date-ink` track, white knob. Active in dark: `flare` track, white knob. Background transition 0.15 s.

### 8.4 Focus

On every screen change, focus the title (`tabindex="-1"`), except at the Name and Amount steps, where focus goes to the first field. The Amount field is therefore focused and the decimal keyboard is requested as soon as the step opens. Controls receive a 3 px ring offset by 3 px:

- Halo: `#4c6aa8` light, `#c3d4ff` dark.
- Secondary screens: `#3b4fa5` light, `#dee9ff` dark.
- The preorder row outlines the whole line when its internal checkbox has focus.
- Never remove the ring or replace it with a color change alone.

### 8.5 Contrast

Ratios are computed on the final tokens (WCAG 2.x):

| Pair | Light | Dark |
|---|---|---|
| Text / background | 12.0:1 | 10.6:1 |
| Secondary / card | 7.3:1 | 5.5:1 |
| Date / date tile | 7.1:1 | 4.8:1 |
| White / primary (top → bottom) | 6.4 → 9.5:1 | 4.9 → 6.8:1 |
| Focus / background | 4.7:1 | 8.0:1 |
| Card / background (non-text) | 1.1:1 | 1.47:1 |

The lowest observed text ratio is 4.8:1 in dark. In dark theme, hovering cards and rows replaces the background with `date-face`; secondary text then falls to 3.6:1. The target MUST preserve 4.5:1 on hover without changing the resting colors. Do not compensate for the card/background ratio with a border; shadow and light are sufficient.

### 8.6 Motion

Use short transitions (0.1–0.15 s) on buttons, the switch, and colors. Under `prefers-reduced-motion: reduce`, remove translations and transitions; keep state changes immediate.

## 9. Accessibility and content

- Each preorder card exposes the full date to assistive technology (`Sortie le 8 décembre 2026`); the visible day and month are hidden from assistive technology to avoid double reading.
- Chevrons and icons are decorative (`aria-hidden`).
- Source logos are decorative. Search status is announced without moving focus out of the query field. Source row actions include the source name in their accessible labels. Each favorite star is one keyboard-operable toggle button, with the pressed state and the action `Ajouter <nom> aux favoris` or `Retirer <nom> des favoris` exposed to assistive technology.
- The Réglages pill has an explicit label. The inclusion checkbox is carried by a complete label. The theme segment is a radio group.
- Screen changes are announced by focus on the title or, at Name and Amount, on the first field. Saving is announced through a status region (`role="status"`).
- Every touch target is at least 44 px. Respect bottom safe areas (`safe-area-inset-bottom`), especially on Add.
- Long names are neither truncated nor reduced: the card grows, the amount moves below the name, and the chevron stays right. At 320 px wide, no horizontal scrolling may appear.
- All quoted French UI strings are exact literals. Do not translate, title-case, or paraphrase them.

## 10. Prototype vs target

Reproduce:

- Halo Home and Settings, in both themes;
- the order, density, cards, expense rhythm, seigaiha, and tokens in this document;
- the month total including same-month preorders by default, and the inclusion-switch semantics.

Do not reproduce (prototype-only):

- the variant selector, its floating `PROTOTYPE · I / I` bar, and its arrows;
- the `Thème` selector visible in the header of Detail, Add, and Edit: the theme is set in Settings;
- the `variant`, `theme`, `preorders`, and `includePreorders` URL parameters, and the `file://` fragment fallback;
- the fixed demo data (Atlas des îles oubliées, Marché des Halles, etc.) and the preorder count driven by `preorders`;
- in-memory mutations: the prototype loses additions on reload;
- the desktop presentation frame and outer background.

Known gap: Detail, Add, and Edit still borrow the Nacre indigo envelope. The target MUST apply the Halo light background, cards, and keys to them without changing the flows or hierarchy described here.

## 11. Acceptance checklist

| Area | MUST pass |
|---|---|
| Total and data | Default total = month one-offs + recurring dues + preorders releasing in the month. Turning inclusion off removes preorders from the total and changes the note; "À recevoir" and its counter do not change; turning it on restores the exact previous total. Other-month preorders appear in neither the list nor the total. Monthly items are counted every month from their first charge with end-of-month clamping; yearly items only in their anniversary month. Total is formatted in EUR `fr-FR`, two decimals, tabular. |
| Home | Order is header, month, total + note, add, À recevoir, Dépenses. Header shows the seal, "tana", and the Réglages pill with no separator. The total is the typographic focus; seigaiha stays behind it and does not impair reading. The month title is white on a solid Halo indigo rectangle (`#33456e` light / `#5b6b92` dark, 7 px radius) on the calendar month and undecorated `--soft` on any other shown month, without changing the title row height; the eyebrow reads `Total du mois en cours` only on the calendar month. Preorder cards show date tile, name, amount below the name, and chevron. Expenses share one panel with date left, name + type center, amount right, and wave separators only between rows. Empty states use the exact literals in §3.1. |
| Detail, Add, Edit, Delete | Detail shows the correct eyebrow, title, amount, and dates. A subscription shows both its first-charge date and the selected occurrence’s due date. Add follows Type → Service (subscription) / Name (payment or `Autre`) → Amount → Recurrence → conditional Date → Summary. `Autre` opens the free name; `Suivant` there continues without a source, whereas `Créer une source` optionally saves a reusable source prefilled from the draft, selects it, and advances to Amount. `Annuler` or Back changes nothing. In the payment picker `Autre` comes first, clears the selected source but keeps the title, whereas Retour or Back keeps both. A preorder forces one-off recurrence and release date. A one-off payment has no Date step and stays editable at the summary. Validation blocks empty names and amounts ≤ 0 with the French field messages. Step numbers are two digits; the primary label is `Suivant` then `Enregistrer`. Saving either type returns to Home and announces `Fiche enregistrée.`; a due row opens its Detail. Editing a one-off payment changes only its name, amount, or date, returns to Detail, and announces `Fiche enregistrée.` In the delete confirmation, `Annuler` has initial focus; cancelling preserves the payment. Confirming removes only that payment permanently and returns to Home with the list and total refreshed. |
| History | Previous and next show only the selected month’s rows and total, including future preorders. The heading announces changes, the arrows keep focus, and the `Mois en cours` control resets to the live month from the same heading row and focuses the heading without adding a row. The calendar month is titled in white on the solid Halo indigo rectangle — even while pinned — with the eyebrow `Total du mois en cours`; every other month is undecorated `--soft` with `Total du mois`, including a pinned month the clock has reached. Editing a future preorder’s date refreshes its original displayed month. Recurring price changes and stops apply from the chosen date without rewriting past amounts. Correction changes only the selected past due and announces success; cancel does not write, and a failure can be retried with the same draft. After relaunch Home starts on the live month and earlier months retain their dates, amounts and saved source names. |
| Settings and theme | `Système` / `Clair` / `Sombre` apply immediately to every screen and persist after relaunch. `Système` follows device theme changes; manual modes override them. Inclusion is on by default and its state is understandable without color alone. Retour returns Home and focuses the Réglages pill. |
| Sources | Opening the logo picker may fetch the catalog. Matching logos appear beside their names before selection; offscreen results are not all downloaded up front. The search text stays on-device, and viewing saved sources or choosing a source for an expense does not make network requests. Custom sources, chosen logos, and favorites survive relaunch in airplane mode, and a downloaded image is deleted only after its last reference is removed. Names and actions wrap at both reference widths with no horizontal scrolling. The management star works without a logo and moves the row between sections without duplicating it. Both pickers show `Autre` first when available, then favorites, then remaining sources; custom alphabetical order and built-in order are retained within each group. Source cards share one size and retain full accessible labels for visually ellipsized names. An empty query shows a prompt; a miss, catalog failure or image download failure still permits saving without a logo. Credits remain reachable. Cancelling the editor does not write; returning from the picker without a selection preserves the draft. Changing favorites, replacing or removing a logo, or deleting a source does not change saved fiches, source labels, dates, or totals. |
| Visual and robustness | Light and dark tokens from §5.1 are used without substitution. The four-layer background and masked seigaiha are reproduced; no motif sits in front of content. Glass is limited to secondary controls; cards stay opaque. Buttons have resting, hover, active, and focus states; translations are removed under reduced motion. Every touch target is at least 44 px and safe areas are respected. Text contrast reaches 4.5:1, including hover; focus reaches 3:1. At 320 px and 390 px there is no horizontal scrolling, and long names (6-preorder set) wrap without squeezing the amount or chevron. The variant bar, URL parameters, demo data, and header theme selector are absent from the target. |
