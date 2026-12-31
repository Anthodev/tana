# tana — Shelf Design Specification

Normative specification for the **Shelf** visual direction in the tana mobile app. `MUST` / `MUST NOT` are normative. This document supersedes the previous Halo specification: Halo tokens, the seigaiha texture, glass pills, panel cards, and the old `tana-prototype.html` reference MUST NOT be used for new UI work. The accepted visual reference is the approved mobile prototype in light and dark themes.

## 1. Scope and reference

**Status.** Shelf is the accepted visual direction, validated in light and dark themes on the mobile surface.

**In scope.** The visual migration of the existing app to Shelf: Home (including the calendar cabinet and the add FAB), Day, Detail, Add, Edit, the recurring-entry actions, installment purchases (§3.8–§3.9, §4), Settings (including the add-button position and ledger currency, §3.13), optional spending limits (§3.12), and the Sources catalog, source editor, logo picker, and logo credits. Shared tokens, materials, accessibility rules, motion, and the Flutter translation rules in §11 are in scope. Business flows, labels, totals semantics, and persistence contracts in §3–§4 MUST be preserved.

**Languages.** Android supports French and English throughout Shelf, including empty states, errors, dialogs, dates, and accessibility announcements. French examples below specify the French interface.

**Out of scope.** Software architecture, persistence internals, sync, budget planning, notifications, automatic revaluation and multi-currency ledgers. This specification adopts installments (#15), the date split (#16), optional spending limits (#17) and ledger currency conversion (#18) with the controls and summary defined below, not the prototype's extra toggle or third amount.

**Prototype.** Local-only and git-ignored: `docs/prototypes/tana-mobile.html`. It may be absent from a fresh clone; this document is the self-contained, normative source of truth. It is a mobile, single-surface prototype: no desktop frame, no variant selector, and no theme or preorder URL parameters. Only the calendar view may appear in its URL (`?month=YYYY-MM`, `?view=month`), and that mechanism is prototype-only (§12). Verification views: 390×844 and 320×640, light and dark, including the compact adjustments at ≤365 px width (§7). Check focus order, visible focus, Enter/Space activation, no horizontal scrolling, and a local `file://` load.

## 2. Intent

Shelf (棚, *tana* = shelf) is a contemporary Japanese expense notebook:

- a **shelf cabinet** at the top of Home: the month's days stand on shelf boards, and each day with entries carries one matte drawn object;
- **matte, flat objects** (a receipt, a gift box, a stack of cards) with fixed opaque fills in both themes — no gradients or gloss on the objects themselves;
- a **bright sky band** (`--sky` → `--wall`) behind the header, month, and calendar, ending in the summary base panel — no image, halo, or ornament in front of content;
- **hand-drawn numerals** for the total, the Detail amount, and the calendar day objects, while list prices stay in text figures;
- **flat lists** on the paper background: rows separated by a hairline, with no cards.

The 棚-inspired wordmark mark is the only signature. There is no seigaiha, no wave rhythm, and no frosted glass anywhere. Legibility over material: no surface, gradient, or hover state MUST reduce text contrast below the ratios in §8.9.

## 3. Structure and navigation

### 3.1 Home

Fixed vertical order:

1. **Season band**: header, month navigation, calendar cabinet.
2. **Summary base**: one monthly total or two date rows, the inclusion note, and the compact month-limit trailing under the relevant amount (§3.12).
3. **"À recevoir"**: two-digit counter, then one row per preorder due in the month.
4. **"Dépenses"**: counter, then one row per non-preorder movement in the month.

The list order is fixed. The season band and summary base sit above the lists on the paper background; the add FAB (§3.4) floats over the lower edge and MUST NOT cover content (§11.2).

**Header.** Inside the season band, transparent over the sky gradient, minimum height 48 px, no divider. Left: the wordmark — the shelf mark (27 px, stroke width 2.8, `--accent` color) followed by "tana" (22 px, weight 760, tracking `-0.04em`, gap 7 px). Right: the **Réglages** pill. The pill is icon-only (sliders icon, 22 px) in a minimum 44 × 44 px target, with the accessible label `Réglages`. When a month is pinned (§3.3), a `Mois en cours` control (calendar icon + label, 14 px, gap 5 px) appears in the same header row between the wordmark and the pill; it never adds a row.

**Month navigation.** Symmetrical: identical 44 × 44 px chevron buttons (23 px icon, stroke width 2) flank the centered month title in a space-between row, so the title stays centered. Labels are `Mois précédent` and `Mois suivant`; the icons are mirrored left/right pairs. The previous chevron is disabled at `0001-01` and the next at `9999-12`, matching the Flutter date picker. The narrower `1900-01` to `2100-12` range applies only to the web demo. The title is a live, focusable heading (`Décembre 2026`, first letter capitalized, year rendered smaller and lighter — §6). Changing month keeps focus on the activated chevron.

**Summary base.** A mixed paper/wall panel (§5.2) spanning the content width. The single row shows `Total du mois` left and the total right, in drawn numerals (§6.3). In the current month, assistive technology additionally hears ` en cours` appended to the label. In split mode two equally prominent rows, `À ce jour` then `À venir`, 4 dp apart, replace this row entirely. Announce each label and amount together once, including zero, with `Mois en cours` on the first row only for the current month. While loading, show one loading message instead of provisional zeros. Each amount shrinks independently for long values and wraps without truncation (§6). One note below reads `Précommandes du mois incluses.` or `Précommandes du mois exclues.` (§4, §3.6). At the right under the amounts sits the compact month-limit trailing or unset action (§3.12) — on that note's line for a single total, immediately beneath `À ce jour` in split mode — and the whole summary is the limit button, so a limit never adds a row of its own.

### 3.2 Calendar cabinet

The calendar occupies the season band below the month row. It is a group labelled `Total par jour`. The weekday header shows seven short Monday-first weekday labels (`lun.` … formatted by locale, trailing period removed), 12 px, weight 610, `--day` color, hidden from assistive technology. Days of the displayed month fill a 7-column grid; leading cells before the 1st are empty and non-interactive. Trailing cells after the last day are absent.

**Shelves.** Each week row is a *shelf*: a `--plank` board (7 px high, top corners inset — a trapezoid clipped at `2% 0, 98% 0, 100% 100%, 0 100%`, 6 px radius) with a 3 px `--depth` strip directly beneath it. Week rows are 5 px apart (2 px at compact width). Shelf boards sit behind the day contents (`z-index: -1`) and never receive taps.

**Day cells.** Every cell has a minimum height of 44 px and centers its content.

- A day **without entries** is plain text: the day number, 15 px, weight 520, `--day` color. It is not a button.
- A day **with entries** is a button (`slot`): the matte object for the day's **first** entry type (§8.4) with that day's number drawn over it in numerals (§6.3). If the day has more than one entry, a count badge shows the number of entries (ink background, paper text, 11 px, minimum width 18 px, 10 px radius, positioned 5 px above the top-right of the object). The button's accessible label is `<full date> · <Type · name>, … · <daily total>`, listing every entry that day in date order — same-day order is `Paiement` (preorders included), then `Abonnement`, then `Mensualité n/m`, ties broken by id; an installment entry is listed as `Mensualité n/m · <name>`. The daily total counts the day's entries, excluding preorders when the selected rule excludes them; when every entry that day is excluded, the label ends with `Hors total` instead of an amount. The object and badge are decorative (`aria-hidden`); the label carries the information.
- **Today** carries `aria-current="date"`: a `--lacquer` underline bar (19 × 6 px, 5 px radius, 4 px below the cell content, ringed by a 2 px `--plank` outline) and weight 780 in `--ink` on plain day numbers. The marker is the in-calendar current-day cue; it appears only when the displayed month contains today.

**Collapsed and expanded.** Collapsed, exactly one shelf is visible: the week containing today when the displayed month is the current month, otherwise the week of the first entry's due date, otherwise the week of the 1st. Expanded, every week of the month is visible. A centered fold button toggles the two states: `Voir tout le mois` collapsed, `Replier le mois` expanded, with a 17 px down chevron that rotates 180° when expanded (instantly, with no transition). The button exposes `aria-expanded` and controls the shelf container, keeps focus after activation, and scrolls the nearest edge into view. Expanding or collapsing never changes the displayed month, the pin, or any data.

**Selecting a day.** Activating a day with exactly one entry opens that entry's Detail directly. Activating a day with several entries opens the Day page (§3.3). Back from either restores focus to the day slot and the prior scroll position.

**Changing month.** The chevrons move one month at a time. A horizontal swipe on the cabinet does the same (§10): a swipe left goes to the next month, a swipe right to the previous month, when the horizontal displacement exceeds 55 px and at least twice the vertical displacement. Vertical scrolling and pinch zoom stay native and are never swallowed by the swipe. Swipe and chevrons are the same action, including focus behavior and bounds.

### 3.3 Month pinning and history

Home opens on the device's current month, collapsed to the current week. Browsing to another month **pins** it: the pin survives resume, clock changes, retries, Settings round-trips, and saves within the session. Stepping back onto the current month, or selecting `Mois en cours`, unpins and resumes following the device month; `Mois en cours` also collapses an expanded calendar and returns focus to the month heading. The pin and the expanded state are session state only — after relaunch, Home starts on the live month, collapsed.

Whether the shown month *is* the calendar month is decided by the device clock alone, never by the pin: a pinned future month that the clock reaches keeps its pin and its reset control in the header, and is then labelled as the current month to assistive technology (§3.1). A loading or failed read MUST NOT show rows, objects, or a total from another month. Add still defaults to the real local date, even while browsing another month.

### 3.4 Add FAB and its position

The add action is a floating button: 56 × 56 px, circular, fixed 20 px from the bottom edge and 20 px from the side edge (each plus the corresponding safe-area inset). The default side is **right**. Its background is `--lacquer` with a 32 px plus icon in `--gleam` (the pair inverts in dark theme, §5.1); shadow `0 4px 12px #11294029`. The accessible label is `Ajouter une dépense`. Activating it opens the Add wizard at the Type step.

The side is chosen in Settings — **Position du bouton d'ajout**: `Gauche` / `Droite` (§3.6). The choice is **persisted** with the other settings, survives relaunch, and takes effect when Home is shown again. On any write failure the segment reverts to the persisted value. The status announcement (§9) is offset beside the FAB on the side the FAB does not occupy, so the two never overlap.

### 3.5 Lists

**À recevoir.** One full-width row-button per preorder due in the displayed month, grid `44px minmax(0,1fr) 14px`, gap 10 px (7 px at compact width), minimum height 72 px, vertical padding 12 px, no horizontal padding of its own (the page gutter applies). Contents:

- left: the entry icon tile (§8.5) — the saved source logo when the entry has one, otherwise the preorder substitute icon;
- center: the name (wrap allowed, never truncated), below it the full release date (`Sortie le 8 décembre 2026`): assistive technology hears the complete string from a visually hidden span, while the visible text is hidden from assistive technology to avoid double reading and shows the long weekday form;
- the amount sits in the center column, right after the name block (it wraps with the name and is never pushed to a separate right column);
- right: a 15 px chevron in `--muted`, vertically centered.

**Dépenses.** The same row geometry for every non-preorder movement. Center contents: name, then one secondary line — the short date (`5 déc.`), then `·`, then the movement type (`Paiement` with the bag icon, `Abonnement` with the arrows icon, `Mensualité n/m` for an installment due in the displayed month, also with the bag icon). The amount follows the name block in the center column as above; for an installment row it is that month's installment amount, never the purchase total. The date is exposed to assistive technology in full. Exactly one row appears per installment purchase per month — the due falling in the displayed month (§4).

**Separators.** Consecutive rows are separated by a single 1 px `--line` top border on every row except the first of its list. There is no separator before the first row, after the last row, or across a section header — the section header itself sets the rhythm. Rows have 0 radius and no background at rest (§8.2 for hover/press).

**Empty states.** Plain text in the page flow, never a card: `Aucune précommande ce mois-ci.` under À recevoir, `Aucune ce mois-ci.` under Dépenses.

### 3.6 Settings, and the Sources entry

Dedicated screen reached from the header pill, with `Retour` at the top (§8.2). The sticky bar's right-hand context reads `Préférences`; the title is `Réglages`. Blocks in order, each separated by a 1 px `--line` rule:

1. **Thème** (fieldset legend): `Suivre le système ou forcer un mode.`, then a three-choice segment `Système` / `Clair` / `Sombre` (§8.3).
2. **Position du bouton d'ajout**: a two-choice segment `Gauche` / `Droite` (§3.4, §8.3).
3. **Affichage du total**: `Les précommandes restent visibles dans « À recevoir ».`, then three stacked radio choices: `Avec précommandes`, `Sans précommandes`, `À ce jour et à venir`. The first two set the inclusion rule. The third retains it and shows the corresponding live summary note followed by `Pour changer cette règle, choisissez d’abord le total avec ou sans précommandes.` Both choices survive relaunch. Keep the saved radio selected until a write succeeds; on failure announce the error and restore focus to that radio.
4. **Plafond mensuel par défaut**: a line row showing the saved amount or `Aucun plafond`, opening the default editor (§3.12).
5. **Devise** / **Currency**: a line row showing the active ISO code, opening the ledger currency selector (§3.13).
6. **Sources** row: a full-width line row (§8.2) opening the catalog (§3.11).
7. **Langue** / **Language**: `Système` / `Français` / `English`, without a description. Only `Système` becomes `System` in English.

New and upgraded installations start on System. Use the first French or English language in Android preference order, regardless of region, or French if none matches or the list is unavailable. Use `fr-FR` and `en-GB` respectively. Save the choice, not the resolved language. An explicit choice ignores device changes; returning to System uses the current list.

Switch languages on the current screen only after saving succeeds. A failed write keeps the previous choice and language and announces the error in the language block. Keep open dialogs, field contents, selections, and the current step. Never translate names, brands, or saved entries.

The theme applies immediately to every screen and the selected mode survives a normal close and relaunch. Système follows changes to the device theme; Clair and Sombre override it. The inclusion rule affects only the total, its note, and the daily totals in day labels (`Hors total`) — never the lists or counters. Retour returns to Home and restores focus to the Réglages pill.

### 3.7 Day page

Reached only from a calendar day with several entries (§3.2). Sticky bar with `Retour`; title is the full date (e.g. `8 décembre 2026`); below, one list row (§3.5) per entry due that day, in the same order as the day label. Back restores focus to the day slot. An installment row opens the installment Detail for that due (§3.8).

### 3.8 Detail

Structure: Retour, type eyebrow under the title, title, amount row, property panel, then the actions. The page background is the secondary gradient (§5.2); there is no content card around the title block.

| Element | Specification |
|---|---|
| Eyebrow (context) | `Précommande`, `Abonnement`, or `Paiement`; for an installment due, `Mensualité n/m` of the consulted due. |
| Title | Screen title token; wraps, long words break. |
| Amount | Entry icon tile (40 px) then the amount in drawn numerals, accent color, screen-amount size (§6). |
| Properties | One `--field` panel, 12 px radius, 16 px horizontal padding; rows separated by a 1 px `--line` rule (none after the last), 14 px vertical padding; label left in `--muted`, value right at weight 600, wrapping allowed. |
| Actions | Stacked full-width buttons, 14 px apart (§8.2). |

Property rows by type:

| Type | Rows in order |
|---|---|
| Précommande | `Récurrence · Ponctuelle`; `Date de sortie · 8 décembre 2026`. |
| Abonnement | `Récurrence`; `Date du premier prélèvement` (original start date); `Échéance` (date of the selected occurrence). |
| Paiement | `Récurrence`; `Date du paiement` (date of the one-off payment or selected recurring occurrence). |
| Paiement en plusieurs fois | `Échéance` (date of the consulted installment); `Total de l’achat`; `Nombre de mensualités`; `Date de la première mensualité`. |

If a saved source name differs from the title, show it as `Source` before the other properties. Removing a source from the catalog does not remove its name from existing fiches.

A saved one-off payment has a primary `Modifier` button (pencil icon) and a separate `Supprimer` danger button. A past recurring occurrence has `Corriger ce montant`. Recurring actions are grouped separately under a `Récurrence` section heading.

For a one-off payment, "Supprimer" opens a confirmation titled `Supprimer ce paiement ?` with the text `Ce paiement sera définitivement supprimé.` and `Annuler` focused initially. `Annuler`, Back, and tapping outside close the confirmation without changing the payment. Selecting `Supprimer` permanently removes this payment and returns to Home with the month's lists and total refreshed. If deletion fails, Detail stays open and announces `Impossible de supprimer le paiement.`; a retry requires confirmation again. Deleting a one-off payment is not how a recurring charge is stopped.

Recurring Detail shows the selected occurrence's amount and saved source. It shows `Fin de la récurrence` when an end is scheduled or already effective. `Changer le montant` is available when the series has a due date remaining; `Arrêter la récurrence` is available only if a due remains and no end is set.

- **Changer le montant** opens with an empty `Montant (<symbole>)` and a `Date d’effet` set to the next eligible due. The date may be today or later, but must be before a scheduled end. `Enregistrer le montant` applies the amount from that date until the next scheduled change.
- **Arrêter la récurrence** shows only `Date d’effet`, initially the next eligible due. `Confirmer l’arrêt` removes dues on and after the chosen date, preserving earlier ones.
- **Corriger ce montant** is available only on a due strictly before today. It shows a read-only `Échéance` and the current amount prefilled. `Enregistrer la correction` changes only that due and returns to Detail, which focuses the title and announces `Montant corrigé.` Home refreshes the month being browsed.

**Installment purchase Detail.** Reached from Home, from a Day page row, or directly from a one-entry calendar day. The eyebrow is `Mensualité n/m` for the consulted due; the title is the purchase name; the amount row shows that installment's amount (never the purchase total) with the entry icon tile (§8.5). The property panel shows, after `Source` when the saved source name differs from the title: `Échéance` (the consulted due's date), `Total de l’achat`, `Nombre de mensualités`, and `Date de la première mensualité`. Below the properties, the full schedule is headed `Échéancier` and lists every installment of the purchase (§3.9 for the shared schedule-row presentation): `Mensualité n/m`, its long date, and its exact amount, in order. The consulted due's row is distinguished by weight and by its selected semantics, never by color alone (§9). There is no `Modifier`, amount correction, stop, or single-installment deletion: an installment is never edited on its own.

The only action is a full-width danger button `Supprimer l’achat` (§8.2), placed outside the scrolling schedule so it stays reachable without scrolling through up to 120 rows. It opens a confirmation titled `Supprimer cet achat ?` with the text `Toutes les mensualités de cet achat seront définitivement supprimées, y compris les mensualités passées.` and `Annuler` focused initially. `Annuler`, Back, and tapping outside close the confirmation without writing and restore focus to the Detail title. Confirming deletes the whole purchase — every installment, past included; no installment contributes to any month afterwards (§4). While the deletion runs, a synchronous guard blocks any second activation and Back does not leave the page. If deletion fails, Detail stays open, shows and announces `Impossible de supprimer l’achat.`, and a retry requires a new confirmation. On success the browsed month's lists and total refresh (closing any now-stale Day page) and only this Detail page is popped, returning Home; a failure rereading Home is not reported as a deletion failure.

Retour or Back before saving makes no change and restores focus to the Detail title. A write failure keeps the draft intact and announces `Impossible d’enregistrer la modification.` A saved price change or stop returns to Home and refreshes the month being browsed. Closing Detail restores focus to the element that opened it (list row or day slot) and its scroll position.

### 3.9 Add wizard

Panel-by-panel wizard with one central decision per screen. Sticky bar: `Retour` left, `Étape 01 · Type` right (two-digit step number). Below the title, a composer row pairs a 24 px icon (the chosen type icon, or the draft entry icon once a source/logo is known) with the context text: the chosen type, the name entered from the amount step on, or — on the Type step only — `Nouvelle fiche`.

The screen title is `Quelle dépense ?` at Type and the step's own name afterwards (`Quel service ?`, `Nom`, `Montant`, `Récurrence`, `Mensualités`, the date label at Date, `Récapitulatif`).

| Step | Content | Advance |
|---|---|---|
| Type | Two full-width choice rows: `Abonnement` (arrows icon) and `Paiement` (bag icon). | Choice → Service or Name |
| Service | Two-column grid: `Autre`, then favorites, then remaining sources. | Choice → Name (`Autre`) or Amount (listed source) |
| Name | Name field; for a subscription a full-width `Créer une source` secondary button; for a payment, an optional source line control, then the `Précommande` toggle row (checkbox right). | `Suivant` |
| Montant | Prominent amount field, decimal keyboard, placeholder `0,00` or `0.00`; use a whole-number keyboard and `0` for JPY. | `Suivant` |
| Récurrence | Choice rows `Une seule fois`, `Tous les mois`, `Tous les ans`, and — for a non-preorder payment only — `Mensualités` (bag icon) after `Tous les ans`, according to type. | Choice → Date, Summary, or Mensualités |
| Mensualités | `Nombre de mensualités` field, prefilled `3`, numeric keyboard, with the formatted `Total de l’achat` shown at this step. Only on the installment branch. | `Suivant` |
| Date | Explicitly chosen `Date de sortie` (preorder), `Date du premier prélèvement` (recurring, defaults to today), or `Date de la première mensualité` (installments, defaults to today; past and future both allowed). | `Suivant` |
| Récapitulatif | Type, name, source (when it differs), amount, recurrence, date; date editable for a one-off payment. On the installment branch: Type, name, source (when it differs), `Total de l’achat`, `Récurrence · Mensualités`, `Nombre de mensualités`, non-editable `Date de la première mensualité`, then the full `Échéancier` preview; `Enregistrer` sits outside the scrolling schedule. | `Enregistrer` |

Branches:

- A subscription goes through Service; `Autre` opens the free-name field, and `Suivant` continues without a source. That Name step also offers `Créer une source`, which opens the Settings source editor prefilled with the draft name and an optional logo: an explicit `Créer` saves only the reusable source, selects it, and advances to Amount exactly as a listed source does, while `Annuler` or Back leaves the Name step and the draft unchanged. A listed source supplies the name and advances directly to Amount, skipping Name.
- For a payment, `Choisir une source` opens an optional picker shared with subscriptions; its first card is `Autre`, shown with the pencil substitute icon (§8.5). Selecting a source proposes its name only if the title is blank or still matches the previous source. `Autre` closes the picker, returns to Name and clears the selected source reference without altering the title. Retour or Back cancels the picker, keeps the current selection, and returns focus to its launcher. Removing the source leaves the title in place; the selected-source control then shows the source name, or `Choisir une source` when none is selected, with a `Retirer la source` text action under it while a source is set. The summary shows `Source` after `Nom` only when the two differ.
- The `Précommande` row is a toggle: switching it on makes the entry a preorder, forces recurrence to `Ponctuelle`, clears the default date (a release date must be chosen explicitly), resets any installment draft, and changes the date label to `Date de sortie`. The Récurrence step remains but offers only `Une seule fois`. Switching it off returns to a payment with today's date.
- A payment may be one-off, monthly, yearly, or paid in installments. A subscription may be monthly or yearly, never installments. The `Mensualités` choice appears only for a non-preorder payment; a preorder offers only `Une seule fois` at Récurrence. On the installment branch the Montant step value is the purchase total, and no recurring series is created.
- **Installments branch.** Récurrence → `Mensualités` inserts a count step before Date: `Nombre de mensualités`, prefilled `3`, in its own controller, numeric keyboard, first field focused on open (§8.8), `Suivant` and the validation key triggering the same advance. Only decimal digits are accepted after trimming: an integer from 2 to 120, and no more than the total in minor units so each installment is at least one minor unit. Otherwise the entered text and focus stay put and the field shows `Choisissez de 2 à 120 mensualités, avec un montant positif pour chacune.` The `Total de l’achat` is displayed formatted at this step, so going Back to Montant and changing the total recomputes the preview and revalidates the count. Then `Date de la première mensualité` uses the Date step above: today by default, a plain civil date with no timezone conversion, past allowed. The last installment must fall before the year 10000: the picker's initial selection is limited to the last admissible first date (the last day of December 9999 shifted back by count − 1 months), and if the draft date exceeds that bound after the count changes it is never silently altered — `Suivant` is blocked with `La dernière mensualité doit précéder l’an 10000.` until the user corrects it.
- Back from the summary retraces Date → Mensualités → Récurrence with no loss of the count, the first date, or the amount. The installment draft (count, first-payment date, preview) is its own state, distinct from the one-off and recurring dates: choosing another recurrence never consumes it, and toggling `Précommande` (or clearing the draft after a save) resets it, without touching the preserved one-off and recurring dates. Nothing is written before `Enregistrer` on the summary. There, the first-installment date is not editable — only Retour to Date changes it; the recap date editing stays one-off-only. The preview rows are exactly the Detail schedule rows (§3.8, schedule presentation below), computed from the validated schedule.
- A one-off payment has no Date step: its date is today and remains editable at the summary. To change the first-charge date of a recurring entry, use Retour from the summary to Date.
- When the Name, Amount, or Mensualités count step opens, its first field receives focus synchronously, requesting the appropriate keyboard (decimal for Amount; numeric for the count).
- Validation: name non-empty, amount strictly greater than zero, a valid chosen date where a date field is present, and — on the installment branch — the count rule (`Choisissez de 2 à 120 mensualités, avec un montant positif pour chacune.`) and the first-date bound (`La dernière mensualité doit précéder l’an 10000.`). On failure, mark the field invalid and show `Indiquez un nom.`, `Indiquez un montant supérieur à zéro.`, or `Choisissez une date valide.` on the field, with focus on it.
- The primary button reads `Suivant` until the summary, then `Enregistrer`.
- Saving a payment, subscription, or installment purchase returns directly to Home and announces `Fiche enregistrée.` through the status announcement (§9). If the entry — or any installment of the purchase — is due in the displayed month, that day's calendar object plays the placed animation (§10); an entry that starts in a later month is saved without changing the displayed lists or total. Home stays on the month being browsed. A synchronous pending guard blocks a second activation while saving; on failure the draft (including the installment count and first date) is kept intact, `Impossible d’enregistrer le paiement.` is shown and announced, and retrying from the same summary writes the purchase once only.

**Schedule presentation (shared by the wizard preview and Detail).** One scrolling list under the heading `Échéancier` — header content above it, the page action (`Enregistrer` at the summary, `Supprimer l’achat` in Detail) fixed outside the scroll so up to 120 rows never hide it, and no second nested vertical scroll. Each row is read-only and at least 44 px high: `Mensualité n/m`, the long-form date, and the exact amount (formatted long date and amount), wrapping allowed, separated by Shelf 1 px `--line` rules within the page gutter (§7), never a card. Each row's accessible reading groups its number, date, and amount in a single label with no duplicates (§9). In Detail the consulted due's row carries weight plus selected semantics; the preview has no selected row. The same schedule computed in the preview is the schedule shown and saved — preview and Detail rows for a given purchase are identical.

Presentation: choice rows and source cards follow §8.2. `Autre` comes first when available, followed by favorite sources and then remaining sources. Within each group, custom sources come first in alphabetical order, then built-in sources in their usual order. A small filled star marks each favorite card and its accessible label includes `source favorite`. The star is not a separate control: the card selects the source, and favorites are managed in Réglages → Sources. Every source card shares one size in the two-column grid (minimum height 102 px); long names wrap anywhere (the name area keeps at least two lines of height) while their full label stays announced. Short, field-free choice steps (Type, Récurrence) sit lower on the screen, within thumb reach: the visible content starts `clamp(24px, 38svh − 150px, 180px)` below the sticky bar.

Unsaved wizard input is guarded: leaving with a dirty draft prompts before discarding (browser `beforeunload` in the prototype; the Flutter equivalent is a Back confirmation when the draft differs from its initial state). Cancelling any confirmation leaves the draft untouched.

### 3.10 Edit

From Detail, "Modifier" opens a form titled "Modifier la fiche" with, in order: Nom field, `Montant (<symbole>)` field, a read-only property panel (`Type`, `Récurrence`), the Date field, then the primary button `Enregistrer les modifications`.

- Type (`Paiement` or `Précommande`) and `Récurrence · Ponctuelle` are read-only. Edit Nom, `Montant (<symbole>)`, or the date (`Date du paiement` or `Date de sortie`).
- Retour and system Back discard unsaved changes without writing.
- Saving updates the record, returns to Detail (title focused), and announces `Fiche enregistrée.`
- Home recalculates the displayed month. If the date moves outside that month, the updated Detail stays open and the payment no longer contributes to that month's lists or total.

### 3.11 Sources catalog, editor, logo picker, credits

Reached from Settings → **Sources**. Structure: title `Sources`, a full-width primary `Créer une source` button (plus icon), then the sections `Favoris` (when nonempty), `Mes sources`, and `Sources intégrées` (when any built-in sources are unpinned). Pinned sources appear only in `Favoris`. When every custom source is pinned, omit `Mes sources`; when none exists, show `Aucune source personnalisée.`. Built-in sources are read-only except for favorite status. Both Add pickers use the saved order after relaunch.

Each source row: logo tile (§8.5), wrapping name, and for custom sources two text actions under the name — `Modifier le logo` and `Supprimer` — each carrying the source name in its accessible label, shown even in `Favoris`. The star at the right is one toggle button (§8.3): filled accent when favorite, with `aria-pressed` and the action `Ajouter <nom> aux favoris` / `Retirer <nom> des favoris`. The existing star state stays visible until saved; success announces `Favoris mis à jour.` and moves focus to `Créer une source`; a write failure leaves the order unchanged, announces `Impossible de modifier les favoris.` on that row, and returns focus to its star for retry. Deleting a source also removes its favorite status; a newly created source starts unpinned.

Creating a source requires a nonblank name that does not match an existing source, ignoring surrounding whitespace and case; on conflict show `Cette source existe déjà. Choisissez un autre nom.` and do not save. `Supprimer` on a custom source requires confirmation (`Supprimer cette source ?` / `Les fiches existantes resteront inchangées.`, `Annuler` focused initially). Confirming removes it from the pickers but leaves existing fiches and totals unchanged; focus returns to `Créer une source`. Returning to Réglages restores focus to the `Sources` row. Changing favorites, logos, or deleting a source never affects saved fiches, their recorded source names, dates, or totals.

The source editor is titled `Créer une source` (name field shown) or `Modifier le logo` (existing name shown as text, name not editable). After the name, a `Choisir un logo` secondary button (shown logo tile + `Changer le logo` when a logo is set) opens the picker, and `Retirer le logo` clears only the draft. A logo whose image cannot be shown warns inline: `Logo indisponible. Choisissez un autre logo ou retirez-le.` The submit button reads `Créer` or `Enregistrer`; success announces `Source enregistrée.`; `Annuler` (danger button under the form) or Back discards the draft without writing and restores focus to the editor action that opened it.

The logo picker is titled `Choisir un logo`, with a `Rechercher` search field (focused on open), a polite status line (`n résultat(s)`, or `Aucun résultat. Vous pouvez créer la source sans logo.`), a `Crédits des logos` line, and result rows (logo tile + name), each a real logo image when one matches (§8.5). Behavior contract (unchanged from the existing app): opening the picker may download the Dashboard Icons catalog from jsDelivr; service names, slugs, and aliases are searched on the device. Visible online results show decorative previews when available; the CDN receives the identifiers of images requested for those previews, never the query or ledger data. Failed previews leave the result name usable; only a logo committed with its source is stored permanently. The bundled results remain available if the catalog cannot be loaded. A source may be saved by name alone. Selecting a result returns focus to the editor's logo control and marks the draft dirty; returning without a selection preserves the editor draft and the query.

`Crédits des logos` stays reachable from the picker and shows: logos identify their services and imply no affiliation with or endorsement of tana; the bundled original PNGs are reproduced without modification; and the per-mark credits with links (Debian Open Use Logo, © 1999 Software in the Public Interest, Inc., CC BY-SA 3.0; Jellyfin, CC BY-SA 4.0). Returning restores focus to the search field with the query intact. A saved logo is decorative and appears in the source catalog, both Add source pickers, the selected payment-source control, and entry rows. Downloaded images are kept on the device and shared by sources using the same logo. Removing the last reference deletes the image; displaying a saved logo never requires the network, and a source whose logo is unavailable remains usable by name.

### 3.12 Optional spending limits

Whenever the displayed month has loaded, even on an empty ledger with no limit, the summary amounts and note line form one `Plafond du mois` button with a minimum 44 px target and the standard visible focus ring; there is no separate limit row. A saved limit shows only a compact muted trailing `/ <limit>` in ordinary tabular text, right-aligned under the amount it compares with — `/ 1 500 €` in French, `/ €1,500` in English — with a zero fraction omitted and nonzero fractions kept exact. For a single total it shares the inclusion note's line when it fits and drops below the note, still right-aligned, when it does not; in split mode it sits immediately beneath the `À ce jour` amount, before `À venir`, and the inclusion note remains the last line. When that displayed amount differs from the eligible spend, the trailing instead names that spend with its qualifier, `À ce jour · <eligible> / <limit>`. At equality or above, `Plafond atteint` or `Plafond dépassé` follows on the same trailing line. Without a limit, a small muted `Plafond du mois` label and chevron sit in the trailing's place (on the note's line, in split mode included). This action edits only the displayed year and month, captured when opened, even if the device date changes.

Both entry points open a secondary screen with Retour, the scope (Réglages or the formatted month), the corresponding title, a short explanation, the standing amount if the month has one to fall back to, a focused `Montant (<symbole>)` field and `Enregistrer`. Prefill the applicable value when present. Require a positive amount in minor units (§4); a blank field is invalid, not a deletion. When this scope has a saved limit, also offer `Retirer le plafond`, or `Rétablir le plafond par défaut` for an override with a standing limit. Back discards the draft. A failed write keeps the draft for retry and announces `Impossible d’enregistrer la préférence.` Success returns to the opener and updates its value.

### 3.13 Ledger currency

**Réglages → Devise** opens a secondary page with Retour, a short explanation and four line choices: EUR (euro), USD (US dollar), GBP (pound sterling), JPY (Japanese yen). Mark the saved choice visually and in semantics. One currency applies across the ledger, independent of language. New and upgraded ledgers start in EUR. When no monetary values exist, selecting a new currency saves it immediately without requesting rates.

**Conversion preview.** Otherwise keep the saved currency while preparing a review. Show the source and destination codes, number of amounts affected, and the total of dated components before and after conversion, including preorders and installments but not recurring prices or limits. Explain that those prices and limits also change. Name the European Central Bank (ECB/BCE) and label the rates as published reference rates, not live quotes. List the actual publication dates with the exact decimal legs per euro (both legs for a cross), in a scrollable flat list. Keep `Annuler` and `Confirmer la conversion` reachable outside the list. Cancel or Back during loading or review discards the preview. Block double confirmation and Back during the write. Announce unavailable rates, unrepresentable amounts or a failed write without changing the saved amounts or currency; retry requires a fresh preview.

**Rate rule.** For dated expenses through today, use that civil date's publication or the last preceding it. For future expenses, recurring prices and spending limits use the latest publication. No expense records are sent to the provider. Confirm the exact reviewed rates and all amounts together, retaining their source and effective dates. Round each component once to the nearest destination minor unit, halves up; sum the converted dues for the purchase total instead of splitting it again. Keep converted past recurring dues independent of future prices. Recompute totals from those components. Refresh the settings limit and the browsed month without ever relabelling a stale amount. Relaunch and ordinary use require no rate fetch.

## 4. Total and preorder semantics

- The month total adds one-off expenses in the month, recurring dues, the single installment due in the month of each installment purchase (§3.9), and, **by default, preorders whose release date falls in the month**.
- The default is one total with preorders. Exclusion removes preorders from the calculation without removing them from "À recevoir" or changing its counter. A day with only excluded entries reads `Hors total` (§3.2).
- Split only the displayed month's included entries by civil date: through today inclusive, then strictly later. Use each dated amount, not the purchase price or current subscription rate. This does not indicate payment status. Reevaluate today at midnight and on resume, even for a pinned month.
- Spending limits start unset. A saved override takes precedence over the live default for that year and month only. Removing the override restores the current default, if any; changing or removing the default never changes overrides. Both scopes persist independently across relaunch.
- Compare the applicable limit with expenses dated in the displayed month **through today inclusive, always excluding preorders**, regardless of summary preferences. Use the same dated amounts as the split, including each due recurring occurrence and installment once; the numerator is zero in future months. The comparison is informational only: it never changes totals or prevents adding or editing any entry.
- A preorder from another month appears in neither the list nor the total.
- A monthly recurring item starts at its first charge and is then due every month, on the day of that first charge, clamped to the last day of the month when necessary.
- A yearly recurring item is due only in its anniversary month.
- Recurring dues before today retain their dated amount and saved source across relaunch. Dues today and later use the amount scheduled for the actual due date. A price or stop boundary applies on the selected date, including an end-of-month clamped due that falls on it. Correcting a past due changes only that date's amount and month total.
- A one-off expense counts only in its own month.
- An installment purchase adds exactly one due to each month from its first to its last installment — never the purchase total, never several dues in one month, and nothing outside the schedule. At entry, the total in minor units is split by integer division by the count; the whole remainder goes to the last installment only (e.g. 100,00 € in 3 from 31 January 2027: 33,33 € on 31 January, 33,33 € on 28 February, 33,34 € on 31 March, nothing in April). Each due's date is monthly from the first-payment date, its day clamped to the last day of the target month computed from the original anchor day (31 January → 28 February → 31 March). Past, current, and future dues all count in their own calendar month, whatever the browsed month or today's date, the preorder inclusion rule never affects them, and no catch-up materialization applies. Except for explicit currency changes (§3.13), dues retain their dates, amounts, name, and saved source name across relaunch and after the source leaves the catalog; only deleting the whole purchase (§3.8) removes them, from every month including past ones. No per-installment edit, correction, price change, or stop exists.
- Display exact minor units with tabular figures and the active symbol. EUR (€), USD ($) and GBP (£) have two decimals; JPY (¥) has none. For example, `1 234,56 €` in French, `€1,234.56` in English, or `1 234 ¥` and `¥1,234` for yen. A minus sign precedes the whole amount. Drawn numerals and assistive technology use the same string (§6.3). Changing language never converts or rounds amounts.
- In both languages only spaces may group input digits. Reject any decimal separator for JPY; otherwise accept comma or point with one or two fractional digits. `1 234,56` and `1234.56` mean 123456 minor units in EUR, USD or GBP; reject `1,234` and `1,234.56`. Prefill editable amounts without grouping or currency. Only untouched automatic values follow a locale change.

## 5. Tokens and materials

### 5.1 Shelf palette

1 rem = 16 px in the prototype; §11 maps these values to Flutter logical pixels 1:1.

| Role | Token | Light | Dark | Use |
|---|---|---|---|---|
| App background | `--paper` | `#f9fbfe` | `#101d2d` | page base, dialog surface |
| Text | `--ink` | `#142e49` | `#ecf4ff` | titles, amounts, names |
| Secondary text | `--muted` | `#4e647b` | `#b0c6df` | notes, dates, hints, icons |
| Rule | `--line` | `#dae3ee` | `#273c53` | row and block separators |
| Cardless control surface | `--shade` | `#e8eff7` | `#21354c` | secondary/choice buttons, segment track |
| Field surface | `--field` | `#ffffff` | `#192b41` | inputs, Detail property panel |
| Accent | `--accent` | `#164d7b` | `#a4d1ff` | primary buttons, links, checked states |
| On accent | `--on` | `#ffffff` | `#102a47` | text/icon on `--accent` |
| Danger | `--danger` | `#ac3241` | `#ffadb5` | destructive actions, field errors |
| Focus | `--focus` | `#8a3520` | `#ffbd75` | focus ring, caret, text selection |
| Press wash | `--wash` | `#cfdef0` | `#334e6b` | hover/pressed button background |
| Input rim | `--bound` | `#657d94` | `#839fbd` | field borders, scrollbar |
| Edge rail | `--rail` | `#bed1e3` | `#405d7b` | dormant token: reserved for sticky-bar edges; the current sticky bar has no border (§5.2) |
| Sky top | `--sky` | `#e9f2fc` | `#12243a` | season band and secondary gradient top; system-bar color |
| Season wall | `--wall` | `#b4d2ef` | `#254769` | season band gradient bottom; summary-base mix |
| Shelf plank | `--plank` | `#f9fcff` | `#94b4d3` | shelf boards, base top shadow, today-marker ring |
| Shelf depth | `--depth` | `#789bbd` | `#527499` | strip under each shelf board |
| Day ink | `--day` | `#254765` | `#d5e7ff` | day numbers, weekday labels, substitute icons, logo tiles |
| Lacquer | `--lacquer` | `#133756` | `#ffb36f` | FAB background (light), today marker (light); inverted in dark |
| Gleam | `--gleam` | `#ffb36f` | `#122c48` | FAB icon (light); inverted in dark |

`--desk` (`#cdd8e5` light / `#080f19` dark) is the prototype's desktop presentation background only and MUST NOT appear in the app.

**Calendar objects** are matte and theme-independent — the same fixed fills in light and dark:

| Object | Fixed colors |
|---|---|
| Payment receipt (`object-pay`) | body `#ffb571`, printed line `#98431d` |
| Preorder gift box (`object-pre`) | box `#ff9786`, lid `#eb725f`, ribbon `#813746` |
| Subscription card stack (`object-sub`) | back card `#4879aa`, middle card `#e1efff`, front card `#93c5fb`, spine `#497bac` |

### 5.2 Surfaces and gradients

- **Season band** (Home top): `linear-gradient(165deg, --sky, --wall 80%)`, bottom corners rounded 28 px, sides and top bleeding to the screen edges (negative page margins). It contains the header, month row, and cabinet. No motif passes in front of content.
- **Summary base**: inside the band, directly under the cabinet. Background is `--paper` at 81% mixed with 19% `--wall` (`color-mix(in srgb, --paper 81%, --wall)`; in Flutter, `Color.lerp(wall, paper, 0.81)`), radius 24 px on top corners and 28 px on bottom corners, with a 1 px top highlight `0 -1px 0 --plank`. Horizontal padding is the page gutter, vertical padding 16 px (13 px at compact width).
- **Secondary screens** (everything except Home): `linear-gradient(180deg, --sky, --paper 320px)` over the full height.
- **App base**: `--paper`. There are no opaque cards, no glass, and no card shadows; elevation exists only for the FAB (§3.4) and the dialog backdrop.
- The sticky wizard/settings bar is flat `--sky` with no border, minimum height 54 px, and spans edge to edge including the safe areas.
- Selection: text selection uses `--accent` background with `--on` text; the caret is `--accent`; tap highlight is `--accent` at 12%.

The Halo four-layer background, radial flares, seigaiha texture, and expense wave separators of the superseded spec are removed. Shelf boards (§3.2) replace them as the texture, and they sit strictly behind the day contents.

### 5.3 Shelf geometry

§7 gives the numeric layout. The visual identity of a shelf is exactly: a `--plank` trapezoid board 7 px high whose top edge is inset 2% on each side (giving a cut-corner plank look), 6 px radius, with a 3 px `--depth` strip attached at its bottom edge offset −2 px. Week rows advance 5 px (2 px compact). Boards are decorative background (`z-index: -1`, `pointer-events: none`).

## 6. Typography

Prototype stack: `"Avenir Next", "Adwaita Sans", Inter, system-ui, sans-serif`, root `100%/1.4`, `font-variant-numeric: tabular-nums` everywhere. §11 maps this to the platform system font; no font is bundled.

| Element | Size | Weight | Line height | Tracking | Color |
|---|---|---|---|---|---|
| Wordmark "tana" | 22 px (1.38 rem) | 760 | normal | `-0.04em` | `--ink` |
| Month title | 28.5 px (1.78 rem) | 715 | 1.2 (`h1`) | `-0.03em` | `--ink` |
| Month year span | 0.8em of title | 460 | — | — | `--day` |
| Screen title (`#screen`) | 31 px (1.95 rem) | 710 | 1.2 | `-0.04em` | `--ink` |
| Section title | 20.5 px (1.28 rem) | 690 | normal | `-0.03em` | `--ink` |
| Section counter | 15 px (0.94 rem) | 550 | normal | normal, tabular | `--muted` |
| Weekday label | 12 px (0.75 rem) | 610 | normal | normal | `--day` |
| Day number (plain) | 15 px (0.94 rem) | 520 (780 today) | 1 | normal, tabular | `--day` (`--ink` today) |
| Day count badge | 11 px (0.7 rem) | 650 | normal | normal | `--paper` on `--ink` |
| Month total (drawn) | 33 px (2.08 rem); wide 24 px; compact 29/21 px | 540 | 1.05 | normal | `--ink` |
| Summary note | 13 px (0.8125 rem) | 400 | normal | normal | `--muted` |
| Fold / reset labels | 14 px (0.875 rem) | 600 | normal | normal | `--ink` |
| Entry name | 15.7 px (0.98 rem) | 630 | 1.3 | `-0.016em` | `--ink` |
| Row secondary line | 13 px (0.8125 rem) | 465 | normal | normal | `--muted` |
| Row amount | 16 px (1 rem) | 650 | normal | `-0.02em` | `--ink` |
| Detail amount (drawn) | 32 px (2 rem) | 600 | 1.05 | `-0.035em` | `--accent` |
| Property label / value | 14.4 px (0.9 rem) / 15 px (0.94 rem) | 400 / 600 | normal | normal | `--muted` / `--ink` |
| Field label | 15 px (0.9375 rem) | 600 | normal | normal | `--ink` (accent while focused) |
| Field text | 17 px (1.0625 rem) | 450 | normal | normal | `--ink` |
| Amount field (large) | 32 px (2 rem) | 580 | normal | normal | `--ink` |
| Settings legend / block title | 16 px (1 rem) | 650 | normal | normal | `--ink` |
| Settings description | 14 px (0.875 rem) | 400 | normal | normal | `--muted` |
| Segment label | 14 px (0.875 rem); compact 13 px | 550 (680 checked) | normal | normal | `--muted` (`--on` checked) |
| Toggle label / hint | 15 px (0.9375 rem) / 12 px (0.75 rem) | 600 / 400 | normal | normal | `--ink` / `--muted` |
| Line-row note | 13–14 px | 500 | normal | normal | `--muted` |
| Source name (catalog) | 15 px inherited, strong | 700 (strong) | normal | normal | `--ink` |
| Bar context / step | 13.5 px (0.84375 rem) | 600 | normal | normal | `--day` / `--muted` |
| Context line | 14 px (0.875 rem) | 500 | normal | normal | `--muted` |
| Body/secondary text | 14 px (0.875 rem) | 400 | 1.4–1.55 | normal | `--muted` |

Compact width (≤365 px): the month title drops to 23.5 px (1.47 rem), the total to 29 px (wide 21 px), and item/price text to 15 px. Long titles never truncate with an ellipsis: they wrap (`text-wrap: balance` on headings, `pretty` on names), and `overflow-wrap: anywhere` applies to names and amounts.

### 6.1 Buttons and labels

Base button text is 15 px, weight 600, line height 1.3, centered flex with 9 px gap. *Primary* and FAB-adjacent actions use 16 px. The wordmark, headings, and counts keep the tracking in the table above. Quoted French labels specify the French interface. Resolve translated strings by locale (§3.6), and substitute the active ledger symbol for `<symbole>` in amount labels (§4).

### 6.2 Lists and figures in text

List prices, dates, counters, and property values are ordinary text in the system font with tabular figures. Format amounts in the active ledger currency as in §4. Use civil dates: `Décembre 2026` / `December 2026`, `12 déc.` / `12 Dec`, `12 décembre 2026` / `12 December 2026`, `samedi 12 décembre` / `Saturday 12 December`. Calendar columns run Monday to Sunday with localized abbreviations without trailing periods. The two-digit counters (`pad`) are text.

### 6.3 Drawn numerals ("figures")

The month total, the Detail amount, and the day numbers drawn over calendar objects use a custom hand-drawn numeral set instead of font glyphs:

- Each digit is one stroked path (round caps/joins) in a `21 × 27` view box starting at x = −1, rendered 0.68em wide × 0.88em high, baseline offset −0.03em, stroke width 3 (3.3 over calendar objects). Shapes: rounded shoulders, flat feet, one fixed advance for every digit. The ten paths are:

```text
0  M9 2Q2 2 2 10V16Q2 24 9 24T16 16V10Q16 2 9 2Z
1  M3 7L10 2V24M4 24H16
2  M2 8C2 0 16 0 16 8C16 14 2 16 2 24H16
3  M2 2H15L7 12H10C19 12 18 24 9 24Q4 24 2 20
4  M10 2L1 17H17M13 10V24
5  M15 2H4L3 12C9 9 16 11 16 17C16 25 6 26 2 21
6  M13 2C7 3 2 10 2 17C2 26 16 27 16 17C16 8 3 9 2 17
7  M2 2H16L6 24
8  M9 12C0 12 0 2 9 2S18 12 9 12C-1 12 -1 24 9 24S19 12 9 12
9  M5 24C11 23 16 16 16 9C16 0 2 -1 2 9C2 18 15 17 16 9
```

- Non-digit characters (currency symbol, decimal and grouping separators, spaces) use the inherited font at the same size, aligned with the drawn digits in either language.
- The localized plain-text string is always present in the DOM/screen-reader tree (visually hidden span) and the drawn glyphs are `aria-hidden`: copying, very large values, and assistive technology use the real string. The total switches to its wide size when the formatted string exceeds 9 characters, and drawn totals may wrap (`overflow-wrap: anywhere`) rather than clip.
- Drawn numerals are used **only** for the month total, the Detail amount, and calendar day objects. Every other amount is text (§6.2).

## 7. Spacing, radii, and density

| Layout | Value |
|---|---|
| Prototype content cap | 430 px (`--carnet`), centered — presentation only; the Flutter surface fills the device width (§11) |
| Page side padding (`--safe`) | `max(20px, safe-area left/right)`; 16 px at ≤365 px width |
| Main padding | top `max(12px, safe-area top)`; bottom `36px + safe-area bottom`, or the FAB clearance below when the FAB is present |
| FAB clearance | bottom offset (20 + safe-bottom) + 56 + 20; the last row must scroll fully clear of the FAB |
| Season band | bleeds to both edges; horizontal padding = page gutter |
| Header | min-height 48 px |
| Month row | margins `4px 12px 12px` (safe-area aware; `0 6px 6px` compact) |
| Cabinet | width `min(100% − 16px − 16px safe margins, 394px)`, centered; shelves padding-bottom 6 px |
| Summary base | padding `16px <gutter> 18px` (13 px vertical at compact width) |
| Sections | margin-top 25 px; header gap 9 px, baseline-aligned |
| Entry rows | grid `44px 1fr 14px`, gap 10 px (7 px compact), padding `12px 0`, min-height 72 px |
| Choice rows | min-height 78 px, padding `14px 16px`, gap 14 px; leading icon 24 px |
| Source grid | 2 columns, gap 10 px, cards min-height 102 px, padding `14px 16px` |
| Form stack | gap 14 px (13 px between choice rows) |
| Fields | label margin-bottom 5 px; input margin-top 7 px, min-height 54 px, padding `13px 15px` |
| Settings blocks | padding `20px 0`, 1 px `--line` bottom rule |
| Line rows | min-height 64 px, padding `9px 0` |
| Toggle rows | min-height 52 px |
| Sticky bar | min-height 54 px, top safe-area padding |
| Dialog | width `min(90%, 370px)`, padding 24 px |
| Status announcement | bottom `18px + safe-area bottom`, offset beside the FAB on Home (§3.4) |

Radii:

| Element | Radius |
|---|---|
| Season band bottom | 28 px |
| Summary base | 24 px top / 28 px bottom |
| Dialog | 16 px |
| Buttons (primary, secondary, choice, grid cards, line rows are square) | 12 px |
| Segment track and labels | 10 px |
| Inputs, Detail panel | 12 px |
| Logo tile | 10 px |
| Count badge | 10 px |
| Shelf board | 6 px |
| Today marker | 5 px |
| Switch track | 30 px (pill) |
| FAB | 50% (circle) |

Density: rows stay compact but every interactive target is at least 44 px high; the calendar relies on the 44 px cell height, not on the drawn object (44 × 44 px) alone.

## 8. Materials, controls, and states

### 8.1 Layers

Order back-to-front: app `--paper`; secondary-screen sky gradient or, on Home, the season band and summary base; shelf boards behind day contents; lists; sticky bar; bottom fade (prototype §11.2); FAB; dialog backdrop and dialog; status announcement. No glass (`backdrop-filter`) is used anywhere. Cards do not exist; panels are limited to the summary base, the Detail property panel, fields, and the dialog.

### 8.2 Buttons

All buttons are flexible, centered (9 px gap), 12 px radius unless stated, `touch-action: manipulation`, and disabled at 46% opacity with no state change. Interactive states:

- **Primary** (`Enregistrer`, `Suivant`, `Créer une source`, `Modifier`): `--accent` background, `--on` text, 16 px, full width, min-height 52 px, padding `14px 16px`.
- **Secondary**: `--shade` background, `--ink` text, no border; same geometry. Used for `Annuler` in dialogs, `Changer le montant`, `Corriger ce montant`, `Créer une source` in the wizard Name step, and source-grid cards.
- **Danger**: transparent background, `--danger` text; same geometry. Used for `Supprimer`, `Supprimer l’achat`, `Arrêter la récurrence`, editor `Annuler`. In dialogs it is the destructive action. The `Mensualités` choice row (§3.9) follows the Choice row geometry with the bag icon.
- **Accent text**: transparent background, `--accent` text (`Retirer la source`, source `Supprimer`, back arrow label).
- **Choice row**: `--shade`, left-aligned, min-height 78 px, 17 px font, 24 px leading `--day` icon, 17 px trailing chevron in `--muted` pushed to the right edge.
- **Line row**: full width, left-aligned, min-height 64 px, no radius, 1 px `--line` bottom border; label flexes, the small right-hand note (`--muted`, max-width 44%) sits before a 17 px chevron. Used for Settings rows and logo results. For a spending limit, the Home summary itself is the button (§3.12): muted compact trailing text on the summary surface shares the inclusion note's line when it fits, drops below it right-aligned when it does not, and in split mode sits immediately beneath `À ce jour`, with a 44 px minimum target from the summary it sits in.
- **Icon button**: minimum 44 × 44 px, icon only, with an explicit accessible label (Réglages pill, month chevrons, favorite stars).
- **Hover** (fine pointers only): background `--wash`, text to `--ink`. **Pressed/active**: background `--wash`, text to `--accent`. Calendar objects and the FAB scale instead (§10). List rows follow the same hover/press treatment with no radius change.

The month chevrons and the `Gauche`/`Droite` segment are symmetric pairs: equal 44 px targets, mirrored icons, and an unchanged layout when the side flips — only the FAB's screen side changes (§3.4).

### 8.3 Segments and switches

- **Segment** (theme, FAB position, total display, language): `--shade` track, 10 px radius, 4 px padding, margin-top 9 px. Each choice is `flex: 1` (equal widths), min-height 44 px, 10 px radius, 14 px (13 px compact), `--muted`. Always stack total display choices. Stack other choices when the labels no longer fit. The checked choice uses `--accent` background, `--on` text, weight 680. Each radio group has its own block title as its accessible name.
- **Switch** (Précommande toggle): the hit target is 50 × 44 px; the drawn track is inset 8 px vertically (28 px high, 30 px radius) in `--muted`, becoming `--accent` when on. The knob is 20 px, `--paper` off / `--on` on, resting 4 px from the left and translating 22 px right when on. Checked state is never conveyed by color alone (the native checkbox semantics carry it). On write failure the switch/segment reverts to the persisted value.

### 8.4 Calendar objects

Each object is a flat SVG-like drawing in a 44 × 44 view box, stroke-free except where noted, filling the day cell (the cell, not the drawing, is the 44 px target). The day number is drawn over it (§6.3) with a small vertical/horizontal optical offset per type (payment +5 px down, preorder +10 px down, subscription +4 px right) so the numerals sit in the object's blank area.

- **Payment** (`object-pay`): a receipt — rounded-top rectangle ending in a serrated bottom edge (zig-zag teeth), fill `#ffb571`, one printed line near the top stroked `#98431d` (width 2).
- **Preorder** (`object-pre`): a gift box — box `#ff9786`, lid `#eb725f` wider than the box, ribbon tail draped from the lid `#813746`.
- **Subscription** (`object-sub`): three stacked cards offset up-right — back `#4879aa`, middle `#e1efff`, front `#93c5fb` with a 5 px spine strip `#497bac`.

The object type follows the day's first entry (§3.2 for the same-day order). An installment due uses the **Payment** object — there is no installment-specific object — with the payment numeral offset. Objects are theme-independent (§5.1) and decorative; if a Flutter port renders them as images, the assets MUST be these flat shapes at these colors, with scaling that keeps strokes crisp.

### 8.5 Logo tiles, substitute icons, and real logos

**Logo tile.** A 40 × 40 px, 10 px-radius box, centered in its slot, `--day` colored. Content resolution, in order:

1. **Real logo**: a saved logo image (30 × 30 px, `contain`, decorative `alt=""`) when the source/entry references a committed logo. Only catalog IDs are stored on entries/sources; the image is resolved from the bundled catalog or the on-device downloaded store (§3.11).
2. **Substitute icon**: otherwise, a 23 px line icon (§8.6) chosen by role — never inferred from an entry's free-text name.

A saved image that fails to load is removed and the substitute icon shows; the source/entry remains usable by name. Bundled marks designed for light surfaces get a white tile background: any real logo in dark theme, and the `debian-open-logo` mark in both themes (the `jellyfin-mark` mark stays transparent on light). This rule is a property of the mark's artwork, keyed by catalog ID.

**Entry icons.** An entry shows its source's saved logo when it has a `sourceId` resolving to one; legacy or deleted source IDs fall back to the entry-type substitute (bag = payment and installment due, box = preorder, arrows = subscription). An installment due resolves exactly like a payment: its purchase's saved source logo when present, otherwise the bag. A source with no logo shows its own substitute: the tag icon for custom sources, and category substitutes for known built-ins — music note (Spotify, Apple Music, Deezer), video/play (Netflix, Disney+, Prime Video, YouTube Premium, Canal+), cloud (iCloud+), gamepad (Nintendo Switch Online). `Autre` in the pickers uses the pencil icon. Saved selected-source control, catalog rows, picker cards, Detail amount row, and list rows all use this same tile.

**Real bundled logos.** The two bundled marks are the original PNGs, reproduced without modification: `debian-open-logo` (Debian Open Use Logo, CC BY-SA 3.0) and `jellyfin-mark` (Jellyfin, CC BY-SA 4.0), credited on the credits screen (§3.11). Downloaded Dashboard Icons previews are decorative until committed with a source (§3.11).

### 8.6 Substitute icon set

24 px view box, stroke `currentColor`, width 1.7 (2 for month chevrons and the fold chevron, 2.8 for the wordmark mark, 3–3.3 for drawn numerals), round caps and joins, no fill (except the favorite star, filled). Rendered sizes: 15 px row chevrons, 16 px grid favorite star, 17 px fold/line chevrons, 20 px default, 22 px settings pill, 23 px month chevrons, 24 px choice/composer leading icons, 27 px wordmark mark, 32 px FAB plus.

| Icon | Role |
|---|---|
| sliders (`settings`) | Réglages pill |
| chevron-left / chevron-right | Month navigation (mirrored pair) |
| chevron-down | Fold toggle (rotates 180° expanded) |
| plus | FAB, `Créer une source` |
| arrow-left | Retour |
| calendar | `Mois en cours` reset |
| star (filled when favorite) | Favorite toggle and picker favorite mark |
| pencil (`edit`) | `Modifier` button, `Autre` card, `Modifier le logo` affordance |
| tag (`source`) | Custom source without a logo |
| music / video / cloud / gamepad | Built-in source category substitutes (§8.5) |
| bag (`pay`) | Payment type, `Mensualités` choice, installment entry fallback |
| box (`pre`) | Preorder type, gift object |
| arrows (`sub`) | Subscription type |
| shelf mark (27 px) | Wordmark — two shelf lines with brackets |

All icons are decorative (`aria-hidden`); their buttons carry explicit labels. No installment-bars icon is introduced (§8.4); the unset limit affordance uses the existing chevron rather than a flag.

### 8.7 Dialogs and announcements

- **Confirmation dialog**: width `min(90%, 370px)`, padding 24 px, 16 px radius, `--paper` surface, backdrop `#080d2488`; heading, message, then stacked `Annuler` (secondary, initially focused) and the destructive action (danger). Tapping outside, Back, or `Annuler` closes without writing. Body scroll locks while open.
- **Status announcement**: a fixed ink-on-paper pill (12 px radius, padding `12px 20px`, 14.4 px, max-width `min(390px, 90%)`, no pointer events), bottom-anchored `18px + safe-bottom`, auto-clearing after 2.9 s, announced politely. On Home it shifts beside the FAB (left/right aware, §3.4). Messages used: `Fiche enregistrée.`, `Montant corrigé.`, `Source enregistrée.`, `Favoris mis à jour.` Failure announcements (`Impossible de …`) keep their exact literals from §3.

### 8.8 Focus

On every screen change, focus moves to the screen's `h1` (heading, `tabindex="-1"`, no visible ring unless the keyboard modality is active), except: Name, Amount, the Mensualités count step, spending limit editors and the logo search focus their first field; dialogs focus `Annuler`. Back restores the opener's focus and scroll position. Month changes keep focus on the chevron; `Mois en cours` focuses the month heading; deleting a source or toggling a favorite focuses `Créer une source`; saving a correction returns focus to the Detail title; cancelling the purchase-deletion confirmation returns focus to the installment Detail title.

Visible focus is a 3 px `--focus` outline with 2 px offset on every control (and on segment labels via their radio). Focus MUST NOT be removed or replaced by a color change alone. The header Réglages pill, chevrons, stars, and switches are all keyboard-operable with visible rings, including inside the dialog.

### 8.9 Contrast

WCAG 2.x ratios on the final tokens; every text pair MUST reach 4.5:1 in both themes, including hover/pressed states, and focus indicators 3:1:

| Pair | Light | Dark |
|---|---|---|
| Text (`--ink`) / `--paper` | 13.4:1 | 15.3:1 |
| Secondary (`--muted`) / `--paper` | 5.9:1 | 9.7:1 |
| Secondary (`--muted`) / `--shade` | 5.3:1 | 7.1:1 |
| `--on` / `--accent` | 8.8:1 | 9.1:1 |
| `--accent` text / `--paper` | 9.2:1 | 10.6:1 |
| `--day` / `--sky` | 8.6:1 | 12.0:1 |
| `--day` / `--wall` | 6.2:1 | 7.7:1 |
| `--danger` / `--paper` | 6.3:1 | 9.5:1 |
| FAB icon (`--gleam`) / `--lacquer` | 7.0:1 | 8.1:1 |
| Focus (`--focus`) / `--paper` | 7.8:1 | 10.4:1 |

The summary base (`--paper` 81% + `--wall` 19%) keeps `--muted` at or above 5.5:1 (light) / 7.7:1 (dark). Hover/pressed wash backgrounds keep `--ink`/`--accent`/`--muted` above 4.5:1 in both themes; if a state would drop a secondary label below 4.5:1, the state MUST keep the resting text color on that label rather than fading it.

### 8.10 Motion

All animation is short and is removed entirely under reduced motion (§10 for the Flutter mapping).

| Motion | Specification | Guard |
|---|---|---|
| Month turn | Shelves slide in from ∓20 px (previous/next) with opacity 0→1, 0.32 s `cubic-bezier(.16,1,.3,1)`, staggered by week index × 28 ms when expanded | `prefers-reduced-motion: no-preference` only |
| Placed object | After a save whose entry is due in the displayed month, that day's object settles from −12 px / opacity 0, 0.32 s ease-out | no-preference only |
| Object hover lift | Day object rises 3 px on hover (fine pointers) | no-preference only |
| Press scale | Day slot and FAB scale to 0.92 on press, 0.18 s ease-out | no-preference only |
| Switch knob | Translates 22 px, 0.18 s ease-out | no-preference only |
| Fold chevron | Rotates 180° on expand/collapse, instantly (no transition) | always |

Under `prefers-reduced-motion: reduce`, month changes, expansion, saves, and toggles are instant state changes with no translation, scaling, or fading; the swipe (§3.2) and all state changes still work. The status announcement itself does not animate.

## 9. Accessibility and content

- Each preorder row exposes the full date to assistive technology (`Sortie le 8 décembre 2026`); the visible date text is hidden from it. Expense rows expose full dates in their labels. An installment row additionally exposes `Mensualité n/m` in place of the movement type, with the due's amount — the purchase total is never announced as the row amount.
- Calendar day buttons carry the composed label of §3.2 (date, every entry's `Type · name` — `Mensualité n/m · name` for an installment, in the §3.2 same-day order — daily total or `Hors total`); objects, numerals, and badges are decorative. Today is exposed as `aria-current="date"`. The weekday header is `aria-hidden`. The cabinet group is labelled `Total par jour`; the month nav is labelled `Mois`; the month heading is a polite live region.
- Each `Échéancier` row is read as one grouped label (`Mensualité n/m`, long date, amount) with no duplicated fragments; rows are read-only. In Detail, the consulted due's row carries selected semantics in addition to its weight — never color alone (§3.8–§3.9). The schedule heading is `Échéancier` in both the wizard preview and Detail.
- The month limit is one button over the whole summary. Its spoken label reads the displayed label and amount(s), the inclusion note, `Plafond du mois`, and, when set, the scope `À ce jour, hors précommandes` with both full amounts and any reached/exceeded status together, without relying on color. The visible trailing stays compact (zero fractions omitted), sits beneath `À ce jour` in split mode, and stays right-aligned when it wraps; amounts wrap without clipping at either reference width.
- Drawn numerals never replace text: the localized string is present for assistive technology and copying (§6.3).
- Chevrons and icons are decorative (`aria-hidden`). Source logos are decorative. Search status is announced politely without moving focus out of the query field. Source-row actions include the source name in their accessible labels. Each favorite star is one keyboard-operable toggle button with pressed state and the `Ajouter …` / `Retirer …` labels of §3.11.
- The icon-only settings pill has an explicit label (`Réglages` / `Settings`). Theme, FAB position and language are separate named radio groups, even when two choices read `System`. Switches carry their full label including the hint text.
- Screen changes are announced by focus on the title or, at Name, Amount, the Mensualités count step, and logo search, on the first field. Saving and failures are announced through the status region (§8.7), including `Impossible de supprimer l’achat.` (§3.8) and the kept-draft save failure `Impossible d’enregistrer le paiement.` (§3.9).
- Every touch target is at least 44 px. Bottom and side safe areas are respected everywhere (§7), especially for the FAB and the sticky bar.
- Long names are neither truncated nor reduced: the row grows, the amount wraps with the name, and the chevron stays right. At 320 px wide, no horizontal scrolling may appear.
- Preserve the quoted French wording in French. English labels, hints, errors, and announcements must convey the same information.
- Focus order matches visual order; focus is restored on Back exactly as specified in §8.8.

## 10. Motion and interaction mapping (summary)

Motion values are normative in §8.10. Gesture values are normative in §3.2 (55 px / 2:1 swipe). Nothing else in the prototype animates: there are no page transitions, no list insert animations, and no skeleton screens in the reference.

## 11. Flutter mobile surface translation

The target is the existing Flutter app on phones. The prototype is HTML; this section is the binding translation of its geometry and behavior to Flutter. It does not prescribe file layout or widget structure beyond the observable rules.

### 11.1 Units, type, and theme

- Prototype px and rem (1 rem = 16) map 1:1 to Flutter logical pixels (dp). Font sizes in §6 are dp values. The system font stack resolves to the platform default sans (Roboto on Android, SF on iOS); no font asset is bundled. Tabular figures use `FontFeature.tabularFigures()` on text styles that show amounts, dates, and counters.
- Light/dark themes are built from the §5.1 token table as exact `Color` values (including the 8-digit alpha where the prototype uses one, e.g. FAB shadow `#11294029`). The existing `ThemeMode` system/light/dark setting and its persistence carry over unchanged (§3.6). The platform system-bar color is `--sky` for the active theme, updating with the theme.
- The 430 px prototype content cap is presentation only: on a phone the app fills the width; the cabinet centers with a 394 dp maximum (§7). No desktop frame is reproduced.

### 11.2 Layout, FAB, and overlays

- Page padding and safe areas come from `MediaQuery.padding`: side padding `max(20, left, right)` (§7), 16 when the layout width is ≤365 dp (compact rules of §6/§7 apply there).
- The season band is a full-bleed gradient container (165° linear, `--sky` → `--wall` at 80%) with 28 dp bottom radius, clipped so the summary base and cabinet never spill square corners. The secondary-screen gradient is a 180° fill from `--sky` to `--paper` at 320 dp.
- The add FAB is a 56 dp circular button in a `Stack`: positioned 20 dp from the right (or left, per the persisted setting) and `20 + safe-bottom` from the bottom, elevated with the §3.4 shadow. The scroll content gets bottom clearance of `bottom + 56 + 20` so the last row clears it. A non-interactive bottom fade gradient (`--paper` transparent → opaque at 65%, height `bottom + 56 + 4`) MAY be drawn under the FAB as in the prototype, but it MUST NOT absorb taps or gestures. The FAB's tag/semantics label is `Ajouter une dépense`.
- The status announcement is an overlay pill (not a default `SnackBar`, whose placement would fight the FAB): bottom `18 + safe-bottom`, horizontally offset to the side opposite the FAB on Home, auto-dismissing after 2.9 s, with a live-region semantics announcement. It never blocks scrolling.
- The sticky bar is a pinned app bar / sliver with flat `--sky`, no elevation border, and safe-area top padding.
- The cabinet is a 7-column grid of equal fractions of the available width. The prototype's `min-width: 308px` shelf floor is a demo artifact and MUST NOT be reproduced where it would force horizontal overflow at 320 dp; cells shrink proportionally and keep the 44 dp height. Weekday headers, shelves (plank + depth strip), and the fold button render exactly as §3.2/§5.3 describe, at any width.
- Dialogs use a 16 dp-radius surface, 24 dp padding, width capped at 370 dp / 90%, with a dimmed scrim; `Annuler` takes initial focus.

### 11.3 Drawing: numerals, objects, icons, logos

- Drawn numerals are custom-painted paths (§6.3 path data) at the specified em sizes and stroke widths, inside a `Semantics(label: <localized string>)` wrapper with the glyphs excluded from semantics. Non-digit characters are text runs behind/inside the same wrapper so alignment and wrapping match §6.3.
- Calendar objects are custom painters (or equivalent vector assets) built from §8.4 geometry and fixed colors — identical in light and dark. The day number is painted over the object, not beside it.
- Substitute icons are stroke icons at the §8.6 sizes/weights (e.g. `Icon` with custom paths or an SVG-equivalent painter); the favorite star is filled in `--accent` when active. The wordmark mark is the 27 dp shelf path in `--accent`.
- Real logos load as images (bundled asset or downloaded bytes) at 30 × 30 dp, `BoxFit.contain`, inside the 40 dp tile; load failure swaps in the substitute icon (§8.5). The white-tile rule (dark theme, or `debian-open-logo`) applies by catalog ID.
- The today marker, shelf boards, and summary-base top highlight are drawn rectangles with the §3.2/§5.2 geometry and radii; the board's trapezoid clip is reproduced (top edge inset 2%).

### 11.4 Interaction and motion

- Month chevrons are 44 dp symmetric buttons; the reset control appears in the header only while pinned (§3.3). Focus retention follows §8.8 via explicit `FocusNode`s: route changes focus the heading (or first field at Name/Amount/search), Back restores the opener node's focus and the scroll offset.
- The cabinet swipe is a horizontal drag recognizer scoped to the cabinet only: fire next/prev when `|dx| > 55` and `|dx| > 2·|dy|`; let vertical drags and pinch pass through to the scroll/zoom handling untouched. It must not wrap the whole page or compete with list scrolling.
- Hover states apply only with a fine pointer (mouse/trackpad); on touch devices, press states use the §8.2 wash/accent treatment.
- All §8.10 animations run only when animations are enabled; with `MediaQuery.disableAnimations` (system reduced motion) every duration becomes zero and transforms are dropped, while state changes and the swipe keep working. The fold chevron rotation is instant in all modes.
- Focus rings are drawn as 3 dp `--focus` borders offset 2 dp when focus arrives from the keyboard, and are absent for pointer-initiated focus on headings (§8.8). Headings take programmatic focus without showing a ring.

### 11.5 What does not change

Existing entries, sources, recurrence math, totals and saved preferences survive upgrades. Keep limits (§3.12) separate from the inclusion rule, date split and FAB side (`Gauche`/`Droite`, default right, §3.4). Demo data, the demo storage key, and prototype URL state (§12) never enter the app.

## 12. Prototype vs target

Reproduce:

- The complete Shelf Home — season band, symmetric month row, calendar cabinet with shelves/objects/fold/swipe, summary base, FAB — in both themes;
- Day, Detail, Add, Edit, recurring actions, Settings (including FAB position and currency conversion), Sources, logo picker, and credits with the §3 flows and the §8 controls;
- The monthly summary, including same-month preorders by default, the three display choices (§3.6) and optional spending limits (§3.12).

Do not reproduce (prototype-only):

- The demo dataset (Atlas-style names, fixed amounts/dates), the in-memory/localStorage demo store (`tana:carnet-mobile:demo:1`), and the loss of state on reload — the target uses real stored data and real user sources;
- The `?month=` / `?view=month` URL synchronization, the skip-link element (its job is done by heading focus, §8.8), `content-visibility` hints, and the 430 px desktop presentation frame with `--desk` background;
- The bundled-only logo picker subset (two PNGs): the target keeps the real Dashboard Icons download + bundled fallback contract (§3.11);
- The cabinet's 308 px minimum-width floor where it would overflow a 320 dp screen (§11.2);
- Any `Thème` selector floating outside Settings: theme is set only in Settings (§3.6).

## 13. Prototype exclusions

Use the limit editors in §3.12 and the currency controls and published rates in §3.13, not the prototype dialogs, simulated rates or demo history. An installment due uses the Payment object (§8.4), not the prototype's installment day-object.

## 14. Acceptance checklist

| Area | MUST pass |
|---|---|
| Spending limits | From an unset ledger open the month action, then set and change a default in Settings. Override a browsed month, relaunch, change and remove the default, and verify isolation across months and years. Clear an override with and without a default. Check the comparison through today, including recurring and installment dues once and excluding preorders and future dates in every display mode. Verify empty and future months, midnight, resume, invalid input, write failure and retry. Reach and exceed a limit and still add and edit entries. |
| Split by date | Select each inclusion rule, then split and relaunch. Verify the retained rule, unchanged cards and count, two amounts summing to the previous total, no visible or announced grand total. Check past, future and empty months, midnight, resume, large amounts and both languages. |
| Total and data | Default total = month one-offs + recurring dues + the single installment due in the month of each installment purchase + preorders releasing in the month. An installment purchase never adds its purchase total or several dues to one month: 100,00 € in 3 from 31 January 2027 contributes 33,33 €, then 33,33 €, then 33,34 € (whole remainder cents on the last only), nothing in April, and month-end clamping is from the original anchor (31 Jan → 28 Feb → 31 Mar). The inclusion rule never changes installment dues. Turning inclusion off removes preorders from the total and changes the note; "À recevoir" and its counter do not change; day labels switch affected totals to `Hors total`; turning it on restores the exact previous total. Other-month preorders appear in neither the list nor the total. Monthly items are counted every month from their first charge with end-of-month clamping; yearly items only in their anniversary month. Drawn and accessible totals match in both languages (§4). |
| Language | Verify §3.6 after relaunch and on device language changes. Test both languages at both reference sizes in light and dark modes, including larger text, keyboard navigation, validation, failed saves, and retries. Names, icons, dates and amounts must survive the switch unchanged. |
| Home and calendar | Order is season band (header, month, cabinet), summary base, À recevoir, Dépenses. Header shows the shelf mark, "tana", the icon-only Réglages pill, and — only while pinned — `Mois en cours`. Month chevrons are symmetric 44 px targets; the year span is smaller/lighter; ` en cours` is heard only on the calendar month. Shelves show plank + depth strip behind every week; plain days are text, entry days are object buttons with the correct first-entry object, drawn day number, count badge, today marker, and composed accessible label. Collapsed shows exactly one week (today's, else first entry's, else the 1st's); the fold toggle expands/collapses with correct `aria-expanded` and labels. One-entry days open Detail; multi-entry days open the Day page. Same-day order is `Paiement` (preorders included), then `Abonnement`, then `Mensualité n/m`, ties by id, in rows and day labels alike; an installment-first day shows the Payment object (§8.4). Dépenses shows exactly one `Mensualité n/m` row per purchase for the displayed month with that due's amount and full date to assistive technology. The total sits in the summary base with the exact note literals. |
| FAB and Settings | FAB is 56 dp, 20 dp from the bottom and its side (+ safe areas), label `Ajouter une dépense`, and content scrolls clear of it. `Gauche`/`Droite` persists across relaunch, applies on the next Home display, and flips neither the layout nor any other control. `Système`/`Clair`/`Sombre` apply immediately to every screen and persist after relaunch; `Système` follows device theme changes; manual modes override them. Inclusion is on by default and understandable without color alone. Retour returns Home and focuses the Réglages pill. A failed position/theme/include write reverts the control to the persisted value. |
| Detail, Add, Edit, Delete | Detail shows the correct eyebrow, title, drawn amount with entry icon, and dates. A subscription shows both its first-charge date and the selected occurrence's due date. An installment Detail shows the `Mensualité n/m` eyebrow, the consulted due's amount (never the total), `Échéance`, `Total de l’achat`, `Nombre de mensualités`, `Date de la première mensualité`, the full `Échéancier` with the consulted row weighted and selected, and no edit, correction, stop, or single-installment deletion. Add follows Type → Service (subscription) / Name (payment or `Autre`) → Amount → Recurrence → conditional Date → Summary; the installment branch inserts Mensualités (count) between Recurrence and Date for a non-preorder payment only: `Mensualités` sits after `Tous les ans` with the bag icon, is absent for subscriptions and preorders, the Montant value is the purchase total, the count defaults to `3`, shows `Total de l’achat`, and accepts only trimmed digits forming 2–120 and ≤ total minor units otherwise keeping input and focus with `Choisissez de 2 à 120 mensualités, avec un montant positif pour chacune.`; `Date de la première mensualité` defaults to today, allows past/future, and blocks `Suivant` past the year-10000 bound with `La dernière mensualité doit précéder l’an 10000.` without silently changing the date. Back retraces summary → date → count → recurrence without loss; another recurrence never consumes the separate installment draft, and toggling `Précommande` resets it. The summary preview rows are identical to the Detail schedule, `Enregistrer` stays outside the scroll, nothing is written before it, a save failure keeps the draft with `Impossible d’enregistrer le paiement.` and a retry writes once. `Autre` opens the free name; `Suivant` there continues without a source, whereas `Créer une source` optionally saves a reusable source prefilled from the draft, selects it, and advances to Amount. `Annuler` or Back changes nothing. In the payment picker `Autre` comes first, clears the selected source but keeps the title, whereas Retour or Back keeps both. A preorder forces one-off recurrence and an explicitly chosen release date. A one-off payment has no Date step and stays editable at the summary. Validation blocks empty names, amounts ≤ 0, and invalid dates with the French field messages. Step numbers are two digits; the primary label is `Suivant` then `Enregistrer`. Saving either type returns to Home, announces `Fiche enregistrée.`, and settles the placed object when the entry is due in the displayed month. Editing a one-off payment changes only its name, amount, or date, returns to Detail, and announces `Fiche enregistrée.` In the delete confirmation, `Annuler` has initial focus; cancelling preserves the payment. Confirming removes only that payment permanently and returns to Home with the lists and total refreshed. For `Supprimer l’achat`, the confirmation (`Supprimer cet achat ?` / `Toutes les mensualités de cet achat seront définitivement supprimées, y compris les mensualités passées.`) focuses `Annuler`; cancelling (Annuler, Back, outside) writes nothing and refocuses the Detail title; confirming deletes every installment including past ones, refreshes the browsed month, and pops only the Detail; a failure stays on Detail with `Impossible de supprimer l’achat.` shown and announced and requires re-confirmation, while a second activation or Back during the delete writes nothing twice. |
| History, pin, and swipe | Previous/next show only the selected month's rows and total, including future preorders. The heading announces changes, the arrows keep focus, and `Mois en cours` resets to the live month from the header row, collapses the calendar, and focuses the heading. The calendar month is labelled current to assistive technology even while pinned (clock decides, not the pin). Editing a future preorder's date refreshes its original displayed month. Recurring price changes and stops apply from the chosen date without rewriting past amounts. Correction changes only the selected past due and announces success; cancel does not write, and a failure can be retried with the same draft. A cabinet swipe (\|dx\| > 55 dp, dominant axis) acts exactly like the chevrons; vertical scroll and pinch are untouched. After relaunch Home starts on the live month, collapsed, and earlier months retain their dates, amounts, and saved source names. Installment dues likewise retain dates, amounts, name, and saved source across relaunch and source removal, contribute in past, current, and future months alike, and disappear from every month only when the whole purchase is deleted. |
| Sources and logos | Opening the logo picker may fetch the Dashboard Icons catalog. Matching logos appear beside their names before selection; offscreen results are not all downloaded up front. The search text stays on-device, and viewing saved sources or choosing a source for an expense does not make network requests. Custom sources, chosen logos, and favorites survive relaunch in airplane mode, and a downloaded image is deleted only after its last reference is removed. Real logos render 30 dp in a 40 dp tile with the white-background rule (dark theme, or `debian-open-logo`); failures fall back to the §8.5 substitute icon and the source stays usable. Names and actions wrap at both reference widths with no horizontal scrolling. The star works without a logo and moves the row between sections without duplicating it. Both pickers show `Autre` first when available, then favorites, then remaining sources; custom alphabetical order and built-in order are retained within each group. Source cards share one size and retain full accessible labels for wrapped names. An empty query shows a prompt; a miss, catalog failure, or image download failure still permits saving without a logo. Credits remain reachable with the bundled-mark attributions. Cancelling the editor does not write; returning from the picker without a selection preserves the draft. Changing favorites, replacing or removing a logo, or deleting a source does not change saved fiches, source labels, dates, or totals. |
| Visual, motion, and Flutter surface | Light and dark tokens from §5.1 are used without substitution; calendar objects use their fixed fills in both themes. The season gradient, summary base mix, shelf boards, and secondary gradient are reproduced; no motif sits in front of content and there is no glass or card shadow. Buttons have resting, hover (fine pointer), pressed, disabled (46%), and focus states; the FAB press scale, month-turn slide, placed settle, and switch transition vanish under reduced motion while swipe and fold keep working. Every touch target is at least 44 dp and safe areas are respected. Text contrast reaches 4.5:1 including hover/pressed, focus reaches 3:1 (in practice ≥7:1). At 320 dp and 390 dp there is no horizontal scrolling; the ≤365 dp compact rules apply. The Flutter surface matches this document dp-for-dp (§11): symmetric chevrons, scoped cabinet swipe, heading-focus navigation, custom-painted numerals/objects/icons, and dynamic system-bar color. Demo data, URL state, the desktop frame, and the bundled-only picker subset are absent from the target. |
| Currency | Verify an empty offline switch and the populated preview (§3.13) in both languages. Check historical fallback dates, future and undated rates, JPY input, rounding, cancellation, unavailable data, interrupted writes and offline relaunch. Check that the pinned month, limits and all entry points show converted amounts, never previous units with a new symbol. |
| Prototype exclusions | No simulated rates, demo history, installment day-object or bars icon (§13). |
