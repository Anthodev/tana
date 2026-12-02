# Tana — langage visuel Halo

Document de référence pour reproduire la direction **Halo** (variante I) dans la future application mobile Dart. Il décrit le rendu accepté, ses tokens, sa structure et ses états. La source de vérité visuelle est le prototype `tana-prototype.html` ; ce document en fige les décisions pour l’implémentation.

- Statut : direction retenue et validée visuellement (clair et sombre).
- Périmètre : accueil et réglages Halo ; les écrans de détail, d’ajout et d’édition partagent encore l’enveloppe Nacre indigo du prototype.
- Hors périmètre : architecture logicielle, stockage, synchronisation, nouvelles fonctionnalités.

## 1. Référence rapide

Le prototype s’ouvre sur l’accueil Halo. Les liens suivants fixent le thème et le nombre de précommandes de démonstration ; `preorders=6` est le jeu qui contient les noms longs.

| Thème | 0 précommande | 1 précommande | 6 précommandes (noms longs) |
|---|---|---|---|
| Clair | [ouvrir](tana-prototype.html?variant=I&theme=light&preorders=0) | [ouvrir](tana-prototype.html?variant=I&theme=light&preorders=1) | [ouvrir](tana-prototype.html?variant=I&theme=light&preorders=6) |
| Sombre | [ouvrir](tana-prototype.html?variant=I&theme=dark&preorders=0) | [ouvrir](tana-prototype.html?variant=I&theme=dark&preorders=1) | [ouvrir](tana-prototype.html?variant=I&theme=dark&preorders=6) |

Les écrans détail, ajout et réglages s’atteignent depuis l’accueil (carte, bouton d’ajout, bouton Réglages). Le prototype ne propose pas de lien profond vers ces écrans.

## 2. Intention

Halo est un carnet de dépenses lumineux et compact :

- une **lumière diffuse** bleue en haut de l’écran, sans image ni illustration ;
- des **cartes opaques** très douces, posées par une ombre légère, sans bordure lourde ;
- du **verre dépoli ponctuel** réservé aux commandes secondaires, jamais aux cartes ;
- une **densité de carnet** : dates compactes, montants alignés, séparateurs discrets ;
- le sceau 棚 comme signature, sans décor japonais littéral.

La lisibilité prime sur la matière : le verre et les dégradés ne doivent jamais réduire le contraste du texte.

## 3. Structure et navigation

### 3.1 Accueil

Ordre vertical, sans navigation supplémentaire :

1. **En-tête** : sceau 棚 + « Tana » à gauche ; pastille « Réglages » à droite.
2. **Mois** : titre « Décembre 2026 » (mois capitalisé à l’affichage), puis bloc résumé.
3. **Résumé** : eyebrow « Total du mois », grand total, note d’inclusion, bouton « Ajouter une dépense ».
4. **Section « À recevoir »** : compteur à deux chiffres, puis une carte par précommande du mois.
5. **Section « Dépenses »** : compteur, puis un panneau continu listant les mouvements du mois.

L’ordre est fixe. Le total et l’ajout restent visibles sans défilement sur un écran de 390 × 844 ; les listes prennent la suite.

**En-tête.** Fond transparent sur le dégradé. Le sceau mesure 25 px et prend la couleur indigo du thème (`#425786` clair, `#647cab` sombre). Le nom « Tana » est en 23 px / 720, interlettrage `-0.07em`. La pastille Réglages est en verre, avec icône 17 px, texte 13 px / 650, hauteur minimale 44 px. Aucun trait de séparation sous l’en-tête.

**Bloc mensuel.** Titre 20–25 px / 550, interligne 1,13, interlettrage `-0.04em`. Le résumé commence 15 px plus bas. Le total est le point le plus fort de l’écran : 40–54 px / 630, interligne 1,05, chiffres tabulaires. La note est en 12 px / 1,55, couleur secondaire.

**Ajout.** Bouton pilule à la largeur de son contenu (non étiré), hauteur minimale 46 px, dégradé tonal, icône + dans un disque clair de 24 px. Marge supérieure 14 px. C’est l’action primaire de l’écran.

**À recevoir.** Chaque précommande est une carte-bouton pleine largeur :

- grille `3.3rem minmax(0,1fr) auto`, gouttière 13 px ;
- tuile de date 3.3rem de large, fond `date-face`, rayon 12 px, jour 20 px / 650 tabulaire, mois abrégé 11 px / 625 ;
- nom 16 px / 650, interligne 1,25, interlettrage `-0.024em`, retour à la ligne autorisé ;
- montant sous le nom, 12 px / 500, couleur secondaire (le prix n’est pas poussé à droite) ;
- chevron 15 px, couleur secondaire, aligné au centre ;
- carte `panel`, rayon 18 px, ombre `panel-shadow`, padding `10px 15px 10px 10px` ;
- cartes espacées de 6 px, sans séparateur.

**Dépenses.** Un seul panneau `panel` (rayon 18 px, padding `5px 12px`) contient les lignes. Chaque ligne est un bouton pleine largeur :

- grille `3.8em minmax(0,1fr) auto`, gouttière 8 px, padding `9px 0` ;
- date courte à gauche, 12 px / 600 tabulaire, couleur secondaire ;
- nom 14 px / 650, interligne 1,25 ; sous le nom, type de mouvement avec icône 14 px (sac pour un paiement, flèches pour un abonnement), 12 px / 1,4, couleur secondaire ;
- montant à droite, 13 px / 700, largeur maximale 7em, retour à la ligne autorisé ;
- séparateur en vague entre deux lignes consécutives (voir § 5.5), jamais avant la première ni après la dernière ;
- coins arrondis 13 px en haut de la première ligne et en bas de la dernière, pour suivre le panneau au survol.

**États vides.** « Aucune précommande ce mois-ci. » s’affiche dans une carte `panel` de la section À recevoir. « Aucune ce mois-ci. » s’affiche en texte simple dans le panneau Dépenses.

**Survol.** Les cartes de précommande et les lignes de dépense prennent `date-face` en fond. En sombre, ce survol éclaircit le fond et fait tomber le montant secondaire sous 4,5:1 : la cible doit conserver le contraste du texte en survol (voir § 8.5).

### 3.2 Détail d’une fiche

Structure : Retour, eyebrow du type, titre, montant, liste de propriétés, bouton « Modifier ».

- Eyebrow : « Précommande », « Abonnement » ou « Paiement ».
- Titre : jusqu’à 37 px / 680, interligne 1,13, retour à la ligne et coupure des mots longs autorisés.
- Montant : même échelle que le total, couleur `night`, marges `14px 0 26px`.
- Propriétés : lignes `dt`/`dd` séparées par un filet, padding vertical 14 px ; libellé à gauche en couleur secondaire, valeur à droite en 600, retour à la ligne autorisé.
  - Précommande : « Récurrence · Ponctuelle », « Date de sortie · 8 décembre 2026 ».
  - Abonnement : « Récurrence », « Date du premier prélèvement », puis « Échéance ce mois-ci » si applicable.
  - Paiement : « Récurrence », « Date du paiement ».
- Action : bouton primaire pleine largeur « Modifier » avec icône crayon.

Le détail n’utilise pas de carte de contenu : il repose directement sur la lumière de l’application.

### 3.3 Ajout d’une fiche

Assistant panneau par panneau, une décision centrale par écran. Barre de navigation collante en haut : « Retour » à gauche, « Étape 01 · Type » à droite (numéro sur deux chiffres). L’eyebrow de contexte indique « Nouvelle fiche », le type choisi, ou le nom saisi à partir du montant.

Ordre des étapes :

| Étape | Contenu | Passage |
|---|---|---|
| Type | Deux cartes : « Abonnement » (icône flèches) et « Paiement » (icône sac). | Choix → Service ou Nom |
| Service | Grille : Autre, Netflix, Spotify, YouTube Premium. | Choix → Nom (Autre) ou Montant (service connu) |
| Nom | Champ nom ; pour un paiement, rangée « Précommande » pleine largeur avec case à cocher à droite. | Suivant |
| Montant | Champ montant proéminent, `inputmode="decimal"`, placeholder « 0,00 ». | Suivant |
| Récurrence | « Une seule fois », « Tous les mois », « Tous les ans » selon le type. | Choix → Date ou Récapitulatif |
| Date | Date de sortie (précommande) ou date du premier prélèvement (récurrent). | Suivant |
| Récapitulatif | Type, nom, montant, récurrence, date ; date modifiable pour un paiement ponctuel. | « Enregistrer » |

Règles de parcours :

- Un abonnement passe par le choix du service ; « Autre » ouvre le champ nom libre. Un service connu fournit directement le nom et enchaîne sur Montant, sans étape Nom.
- Une précommande est un paiement ponctuel : la case « Précommande » force la récurrence à « Ponctuelle » et transforme la date en « Date de sortie ». L’étape Récurrence reste présente mais ne propose que « Une seule fois ».
- Un paiement peut être ponctuel, mensuel ou annuel. Un abonnement est mensuel ou annuel.
- Un paiement ponctuel n’a pas d’étape Date : la date vaut aujourd’hui et reste modifiable au récapitulatif.
- À l’ouverture de l’étape Montant, le champ reçoit le focus automatiquement (focus synchrone au rendu), ce qui demande le clavier décimal. L’étape Nom fait de même avec son premier champ.
- Validation : nom non vide, montant strictement supérieur à zéro. Messages en français, affichés sur le champ.
- Le bouton principal affiche « Suivant » jusqu’au récapitulatif, puis « Enregistrer ».

Présentation : cartes de choix sur deux colonnes, gouttière 10 px, hauteur minimale 92 px, padding 14 px, rayon 13 px, icône 26 px au-dessus du libellé. La rangée Précommande est une seule cible tactile de 52 px minimum, avec la case à droite. Les champs font 50 px de haut, rayon 11 px, texte 16 px.

### 3.4 Édition

Depuis le détail, « Modifier » ouvre un formulaire intitulé « Modifier la fiche » avec, dans l’ordre : Nom, Montant (€), Type, Récurrence, Date, puis « Enregistrer les modifications ».

- Changer le type réinitialise les choix de récurrence autorisés.
- Choisir « Précommande » désactive la récurrence.
- Le libellé de date suit le type et la récurrence.
- L’enregistrement met à jour la fiche, revient au détail et annonce « Fiche enregistrée. » via la région de statut.
- Le prototype ne propose pas de suppression.

### 3.5 Réglages

Écran dédié accessible depuis la pastille de l’accueil, avec Retour en haut.

1. Eyebrow « Préférences », titre « Réglages ».
2. Bloc « Thème » : « Suivre le système ou forcer un mode. », puis segment à trois choix Système / Clair / Sombre. Chaque choix fait 44 px de haut ; le choix actif utilise le fond `panel`, le texte `date-ink` et un liseré clair interne.
3. Bloc « Inclure les précommandes dans le total », description « Les précommandes restent visibles dans « À recevoir ». », interrupteur à droite (50 × 30 px, rayon 99 px, bouton 18 px).

Le thème s’applique à tous les écrans. Le réglage d’inclusion agit sur le total et sa note uniquement. Retour ramène à l’accueil et rend le focus à la pastille Réglages.

## 4. Total et précommandes

Comportement de référence :

- Le total du mois additionne les dépenses ponctuelles du mois, les échéances des récurrentes et, **par défaut, les précommandes dont la date de sortie tombe dans le mois**.
- L’interrupteur des réglages est actif par défaut. Le désactiver retire les précommandes du total sans les retirer de « À recevoir » ni modifier le compteur.
- La note du résumé affiche « Précommandes du mois incluses. » ou « Précommandes du mois exclues. » selon l’état.
- Une précommande d’un autre mois n’apparaît ni dans la liste ni dans le total.
- Une récurrente mensuelle est due chaque mois, au jour du premier prélèvement, ramené au dernier jour du mois si nécessaire.
- Une récurrente annuelle n’est due que le mois anniversaire.
- Une dépense ponctuelle n’est comptée que dans son mois.

Le total est toujours formaté en euros, locale `fr-FR`, deux décimales, chiffres tabulaires.

## 5. Tokens et matières

### 5.1 Palette Halo (accueil et réglages)

| Rôle | Token | Clair | Sombre | Usage |
|---|---|---|---|---|
| Fond | `--paper` | `#edf1f8` | `#2b3752` | base de l’application, fond mobile |
| Carte | `--panel` | `#fafbff` | `#42506f` | précommandes, dépenses, blocs réglages |
| Texte | `--ink` | `#212e49`* | `#edf2ff` | titres, montants, libellés |
| Texte secondaire | `--soft` | `#465471` | `#c9d5ef` | notes, montants secondaires, métadonnées |
| Filet | `--line` | `#c2ccdb`* | `#57658a` | vagues de séparation |
| Haut du fond | `--upper` | `#cfddff` | `#3a4763` | dégradé vertical |
| Lueur droite | `--flare` | `#789cff` | `#4d68d6` | halo supérieur droit ; interrupteur actif en sombre |
| Lueur médiane | `--mist` | `#adadff` | `#5d61a8` | halo central |
| Lueur gauche | `--light` | `#effaff` | `#4f6994` | halo supérieur gauche |
| Date | `--date-face` | `#e7edfc` | `#5b6b92` | tuiles de date, piste du segment, piste de l’interrupteur |
| Date, texte | `--date-ink` | `#344d81` | `#f0f4ff` | chiffres de date, icône +, bord d’interrupteur |
| Verre | `--control` | `#ffffff65` | `#ffffff24` | fond de la pastille Réglages |
| Bord de verre | `--control-rim` | `#ffffffc9` | `#ffffff70` | liseré du verre |
| Ombre carte | `--panel-shadow` | `0 3px 14px #253c6810` | `inset 0 1px 0 #ffffff1f, 0 3px 14px #0e1b3a70` | élévation des cartes |
| Action primaire, haut | `--halo-top` | `#4a5e8f` | `#5c70a3` | dégradé du bouton primaire |
| Action primaire, bas | `--halo-bottom` | `#33456e` | `#465a88` | dégradé du bouton primaire |
| Action primaire, bord | `--halo-rim` | `#8ea3ce` | `#a3b6dd` | liseré du bouton primaire |
| Focus | `--focus` | `#4c6aa8` | `#c3d4ff` | anneau de focus |
| Barre système | `theme-color` | `#cbd8f7` | `#3a4763` | couleur de la barre du navigateur |

\* `--ink` et `--line` clairs sont hérités de l’enveloppe indigo (`#212e49`, `#c2ccdb`) ; Halo ne les redéfinit qu’en sombre. Les conserver tels quels.

### 5.2 Écrans secondaires (détail, ajout, édition)

Ces écrans utilisent encore l’enveloppe Nacre indigo. Pour une implémentation cohérente, reprendre la structure et les composants, puis appliquer le langage Halo ; en attendant, les tokens exacts du prototype sont :

| Rôle | Token | Clair | Sombre |
|---|---|---|---|
| Fond | `--paper` | `#edf2f8` | `#34445c` |
| Texte | `--ink` | `#212e49` | `#f4f7ff` |
| Secondaire | `--soft` | `#465873` | `#d1dff2` |
| Filet | `--line` | `#c2ccdb` | `#60738d` |
| Accent | `--accent` | `#485491` | `#cbd5ff` |
| Profond | `--night` | `#354673` | `#dce6ff` |
| Lavis | `--wash` | `#dbe4f3` | `#526683` |
| Champ | `--input-face` | `#f9fbff` | `#455a78` |
| Bord de champ | `--input-rim` | `#7e91af` | `#91a5c1` |
| Touche | `--key-face` | `linear-gradient(165deg,#fbfdff,#dce6f4)` | `linear-gradient(160deg,#58708f,#4a5d7b)` |
| Bord de touche | `--rim` | `#aabbd1` | `#8397b4` |
| Semelle | `--foot` | `#97aac5` | `#27374f` |
| Ombre portée | `--key-foot` | `#222e51` | `#223047` |
| Focus | `--focus` | `#3b4fa5` | `#dee9ff` |
| Primaire | fond | `#354673` | `#55699b` |

L’enveloppe Nacre utilise `--gutter: clamp(16px, 5vw, 25px)`, un rayon d’application de 22 px sur desktop, et la formule d’ombre de touche `inset 0 1px 0 var(--glint), 0 2px 0 var(--foot), 0 5px 9px -3px var(--shadow)`. Le fond de l’application est un dégradé radial opalin ; la cible Halo doit le remplacer par le fond lumineux du § 5.3.

### 5.3 Fond lumineux Halo

Quatre couches, dans cet ordre, sur l’application :

```css
background:
  radial-gradient(ellipse 75% 150px at 100% 96px, var(--flare), transparent 90%),
  radial-gradient(ellipse 62% 115px at 74% 184px, var(--mist), transparent),
  radial-gradient(ellipse 85% 180px at 0 170px, var(--light), transparent),
  linear-gradient(var(--upper), var(--paper) 330px);
```

Le dégradé vertical part du haut et atteint `--paper` à 330 px. Les halos se superposent sans bord visible. Aucun motif ne doit passer devant le contenu.

### 5.4 Seigaiha derrière le mois

Un seigaiha gravé, très discret, est placé derrière le bloc mensuel (titre + résumé). Il est plus dense en haut à droite, puis s’efface vers le total et les bords.

- Deux réseaux de vagues décalés : tuile 26 × 13 px, second réseau décalé de 13 px / 6,5 px.
- Motif : anneaux concentriques découpés en `radial-gradient(circle at 50% 100%, ...)` avec des rayons successifs de 4–5,5 px, 9–10,5 px et 12–13 px.
- Couleur : `#31456f` à 14 % en clair ; `#e9efff` à 12 % en sombre.
- Zone : `inset: -16px 0 -12px` par rapport au bloc mensuel, derrière le contenu (`z-index: -1`).
- Masque : intersection d’un fondu horizontal à 100°, d’un fondu vertical et d’une ellipse placée à `88% 4%`. Le motif est donc fort derrière le titre, puis se dissout avant le total.

Formule du motif :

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

Le seigaiha est une texture de fond, jamais un cadre ni un séparateur de section.

### 5.5 Rythme de vague des dépenses

Entre deux lignes de dépense, un séparateur en dents de vague de 4 px de haut, placé à `top: -2px`, avec des cercles de 2,4–3,2 px espacés de 9 px :

```css
background:
  radial-gradient(circle at 50% 100%,
    #0000 0 2.4px, currentColor 2.4px 3.2px, #0000 3.2px)
    0 0 / 9px 4px repeat-x;
```

La couleur est `--line`. Le séparateur ne figure qu’entre deux lignes, pas aux extrémités du panneau. Il rappelle le seigaiha sans le répéter.

## 6. Typographie

Pile système : `system-ui, -apple-system, BlinkMacSystemFont, "Segoe UI", sans-serif`.

| Élément | Taille | Graisse | Interligne | Interlettrage |
|---|---|---|---|---|
| Nom Tana | 23 px | 720 | 1 | `-0.07em` |
| Titre du mois | `clamp(20px, 5vw, 25px)` | 550 | 1,13 | `-0.04em` |
| Total du mois | `clamp(40px, 11vw, 54px)` | 630 | 1,05 | `-0.05em` |
| Eyebrow du résumé | 12 px | 640 | 1,45 | `0.025em` |
| Note | 12 px | 400 | 1,55 | normal |
| Titre de section | 19 px | 650 | 1,25 | `-0.045em` |
| Compteur | 11 px | 640 | 1,45 | `0.025em`, tabulaire |
| Nom de précommande | 16 px | 650 | 1,25 | `-0.024em` |
| Montant de précommande | 12 px | 500 | normal | normal |
| Jour de date | 20 px | 650 | 1,04 | tabulaire |
| Mois abrégé | 11 px | 625 | normal | normal |
| Nom de dépense | 14 px | 650 | 1,25 | normal |
| Date de dépense | 12 px | 600 | 1,4 | tabulaire |
| Type de mouvement | 12 px | 400 | 1,4 | normal |
| Montant de dépense | 13 px | 700 | normal | `-0.012em` |
| Titre Réglages | `clamp(29px, 7vw, 36px)` | 650 | 1,1 | `-0.055em` |
| Titre de bloc Réglages | 15 px | 680 | normal | `-0.02em` |
| Description Réglages | 12 px | 400 | 1,5 | normal |
| Libellé d’interrupteur | 14 px | 660 | normal | `-0.012em` |
| Aide d’interrupteur | 12 px | 500 | 1,5 | normal |
| Segment de thème | 13 px | 620 | normal | normal |
| Titre détail / assistant | `clamp(29px, 7vw, 37px)` | 680 | 1,13 | `-0.055em` |
| Total détail | `clamp(37px, 10vw, 50px)` | 590 | 1,05 | `-0.065em`, tabulaire |
| Champs | 16 px | 400 | normal | normal |

Le total et les montants utilisent `font-variant-numeric: tabular-nums`. Les titres longs ne sont jamais tronqués par ellipsis : ils passent à la ligne et `overflow-wrap: anywhere` s’applique aux noms et aux montants.

## 7. Espacement, rayons et densité

| Élément | Valeur |
|---|---|
| Largeur maximale de l’application | 458 px, centrée ; pleine largeur à ≤ 500 px |
| Marge latérale interne | `clamp(16px, 5vw, 25px)` |
| Padding de page | `10px clamp(16px, 5vw, 25px) 32px` |
| En-tête | marge latérale = gouttière ; padding `17px 0 14px` ; Halo réduit à `14px 0 6px` |
| Bloc mensuel | padding `10px 0 4px` |
| Résumé | marge supérieure 15 px |
| Bouton d’ajout | marge supérieure 14 px |
| Sections | marge supérieure 24 px |
| En-tête de section | marge inférieure 9 px |
| Liste À recevoir | gouttière 6 px |
| Panneau Dépenses | padding `5px 12px` |
| Ligne de dépense | padding `9px 0` |
| Cartes de choix | 2 colonnes, gouttière 10 px, hauteur minimale 92 px |
| Champs de formulaire | gouttière 17 px |
| Blocs Réglages | padding 16 px, espacement 12 px |

Rayons :

| Élément | Rayon |
|---|---|
| Pilule (Ajouter, Réglages) | 100 px |
| Application | 22 px desktop, 0 en mobile |
| Cartes, panneaux, blocs Réglages | 18 px |
| Bouton primaire long | 14 px |
| Touches (retour, choix, précommande) | 13 px |
| Extrémités de la liste Dépenses | 13 px |
| Tuile de date | 12 px |
| Champs, libellé de segment | 11 px |
| Segment de thème | 15 px |
| Interrupteur | 99 px |

Densité : les cartes de précommande ont 10 px de padding vertical et 6 px entre elles ; les lignes de dépense sont plus serrées (9 px) et partagent un seul panneau. L’ensemble doit rester compact mais laisser au moins 44 px de hauteur tactile à chaque cible.

## 8. Matières, commandes et états

### 8.1 Couches

- Fond lumineux du § 5.3 ; aucun bord d’application en mobile.
- Cartes opaques `--panel`, rayon 18 px, ombre douce. En clair, la carte ne se distingue du fond que par 1,1:1 de luminance et l’ombre ; ne pas ajouter de bordure. En sombre, l’écart est de 1,47:1 et un liseré interne clair renforce l’élévation.
- Le verre (`backdrop-filter: blur(14px)`, fond `--control`, bord `--control-rim`) est réservé à la pastille Réglages. Les cartes ne sont jamais en verre.
- Le bouton d’ajout et les actions principales ne sont pas en verre : ils utilisent le dégradé tonal `--halo-top` → `--halo-bottom`.

### 8.2 Bouton primaire

- Dégradé vertical, bord 1 px `--halo-rim`, rayon 14 px (100 px pour la pilule d’ajout), hauteur minimale 46 px.
- Relief : `inset 0 1px 0 #ffffffb8`, `inset 0 -1px 0 #1a27458a`, `0 2px 7px #2032524d` en clair ; équivalents atténués en sombre.
- Survol : `filter: brightness(1.06)`.
- Appui : translation de 1 px vers le bas, ombre interne `inset 0 2px 5px #101c3399`.
- Focus : anneau 3 px `--focus`, décalage 3 px.
- Transition 0,1 s ; supprimée sous `prefers-reduced-motion`.

### 8.3 Commandes secondaires

- Pastille Réglages : verre, icône 17 px, texte 13 px / 650, hauteur minimale 44 px, focus 3 px, appui avec enfoncement de 1 px.
- Touches Nacre (Retour, cartes de choix, rangée Précommande) : `--key-face`, bord `--rim`, ombre de touche ; survol/choix actif sur `--wash` avec bord `--accent` ; appui translation 2 px et ombre interne.
- Segment de thème : piste `date-face`, rayon 15 px, choix 44 px ; choix actif sur `panel` avec liseré interne blanc et petite ombre.
- Interrupteur : 50 × 30 px, piste `date-face` bordée `date-ink`, bouton 18 px. Actif en clair : piste `date-ink`, bouton blanc. Actif en sombre : piste `flare`, bouton blanc. Changement de fond en 0,15 s.

### 8.4 Focus

À chaque changement d’écran, le focus est placé sur le titre (`tabindex="-1"`), sauf aux étapes Nom et Montant de l’assistant où il va au premier champ (le champ Montant est donc focus et le clavier décimal demandé dès l’ouverture de l’étape). Les commandes reçoivent un anneau de 3 px, décalé de 3 px :

- Halo : `#4c6aa8` en clair, `#c3d4ff` en sombre.
- Écrans secondaires : `#3b4fa5` en clair, `#dee9ff` en sombre.
- La rangée Précommande entoure toute la ligne quand la case interne a le focus.
- Ne jamais supprimer l’anneau ; ne pas le remplacer par un simple changement de couleur.

### 8.5 Contraste

Ratios calculés sur les tokens finaux (WCAG 2.x) :

| Paire | Clair | Sombre |
|---|---|---|
| Texte / fond | 12,0:1 | 10,6:1 |
| Secondaire / carte | 7,3:1 | 5,5:1 |
| Date / tuile de date | 7,1:1 | 4,8:1 |
| Blanc / primaire (haut → bas) | 6,4 → 9,5:1 | 4,9 → 6,8:1 |
| Focus / fond | 4,7:1 | 8,0:1 |
| Carte / fond (non textuel) | 1,1:1 | 1,47:1 |

Le minimum textuel observé est 4,8:1 en sombre. En sombre, le survol des cartes et des lignes remplace le fond par `date-face` ; le texte secondaire tombe alors à 3,6:1. La cible doit préserver 4,5:1 en survol, sans modifier les couleurs de repos. Le contraste carte/fond ne doit pas être compensé par un bord : l’ombre et la lumière suffisent.

### 8.6 Mouvement

Transitions courtes (0,1–0,15 s) sur les boutons, l’interrupteur et les couleurs. Sous `prefers-reduced-motion: reduce`, supprimer les translations et les transitions ; conserver les changements d’état immédiats.

## 9. Accessibilité et contenus

- Chaque carte de précommande expose la date complète aux lecteurs d’écran (« Sortie le 8 décembre 2026 ») ; le jour et le mois visibles sont masqués aux technologies d’assistance pour éviter la double lecture.
- Les chevrons et icônes sont décoratifs (`aria-hidden`).
- La pastille Réglages a un libellé explicite ; la case d’inclusion est portée par un libellé complet ; le segment de thème est un groupe de radios.
- Le changement d’écran est signalé par le focus placé sur le titre ou, aux étapes Nom et Montant, sur le premier champ ; l’enregistrement est annoncé par une région de statut (`role="status"`).
- Toute cible tactile mesure au moins 44 px ; les marges de sécurité basse (`safe-area-inset-bottom`) sont respectées, en particulier sur l’écran d’ajout.
- Les noms longs ne sont ni tronqués ni réduits : la carte grandit, le montant se place sous le nom, le chevron reste à droite. À 320 px de large, aucun défilement horizontal ne doit apparaître.
- Libellés fixes à conserver : « Total du mois », « Précommandes du mois incluses. », « Précommandes du mois exclues. », « À recevoir », « Dépenses », « Ajouter une dépense », « Réglages », « Préférences », « Inclure les précommandes dans le total », « Les précommandes restent visibles dans « À recevoir ». », « Aucune précommande ce mois-ci. », « Aucune ce mois-ci. ».

## 10. Prototype et cible

Ce qui est accepté et doit être reproduit :

- l’accueil Halo et l’écran Réglages, dans les deux thèmes ;
- l’ordre, la densité, les cartes, le rythme des dépenses, le seigaiha et les tokens ci-dessus ;
- le total incluant les précommandes du mois par défaut, et la sémantique de l’interrupteur.

Ce qui est propre au prototype et ne doit pas être repris :

- le sélecteur de variantes, sa barre flottante « PROTOTYPE · I / I » et ses flèches ;
- le sélecteur « Thème » visible dans l’en-tête des écrans détail, ajout et édition : le thème se règle dans Réglages ;
- les paramètres d’URL `variant`, `theme`, `preorders`, `includePreorders` et le repli par fragment `file://` ;
- les données de démonstration fixes (Atlas des îles oubliées, Marché des Halles, etc.) et le nombre de précommandes piloté par `preorders` ;
- les modifications en mémoire : le prototype perd les ajouts au rechargement ;
- le cadre de présentation desktop et la couleur de fond extérieure.

Point d’écart assumé : détail, ajout et édition empruntent encore l’enveloppe Nacre indigo. La cible doit y appliquer le fond lumineux, les cartes et les touches Halo sans changer le parcours ni la hiérarchie décrits ici.

## 11. Checklist d’acceptation

### Total et données

- [ ] Le total par défaut inclut les dépenses du mois, les échéances récurrentes et les précommandes dont la sortie tombe dans le mois.
- [ ] Désactiver l’inclusion retire les précommandes du total et change la note ; « À recevoir » et son compteur restent identiques.
- [ ] Réactiver l’inclusion restaure exactement le total précédent.
- [ ] Une précommande d’un autre mois n’apparaît ni dans la liste ni dans le total.
- [ ] Une mensuelle est comptée chaque mois, avec repli sur le dernier jour du mois ; une annuelle seulement au mois anniversaire.
- [ ] Le total est formaté en euros `fr-FR`, avec chiffres tabulaires.

### Accueil

- [ ] Ordre respecté : en-tête, mois, total + note, ajout, À recevoir, Dépenses.
- [ ] L’en-tête affiche le sceau, « Tana » et la pastille Réglages ; aucun trait de séparation.
- [ ] Le total est l’élément typographique dominant ; le seigaiha reste derrière et ne gêne pas sa lecture.
- [ ] Les cartes À recevoir affichent la tuile de date, le nom, le montant sous le nom et le chevron.
- [ ] Les dépenses partagent un seul panneau, avec date à gauche, nom + type au centre, montant à droite et séparateurs en vague uniquement entre les lignes.
- [ ] Les états vides utilisent les textes exacts du § 9.

### Détail, ajout et édition

- [ ] Le détail affiche le bon eyebrow, le titre, le montant, les propriétés et « Modifier ».
- [ ] Le parcours d’ajout suit l’ordre Type → Service (abonnement) / Nom (paiement ou service Autre) → Montant → Récurrence → Date conditionnelle → Récapitulatif.
- [ ] « Autre » ouvre le nom libre ; une précommande force la récurrence ponctuelle et la date de sortie.
- [ ] Un paiement ponctuel n’a pas d’étape Date et reste modifiable au récapitulatif.
- [ ] Les validations nom non vide et montant > 0 bloquent l’enregistrement avec un message en français.
- [ ] Le numéro d’étape est sur deux chiffres ; le bouton principal dit « Suivant » puis « Enregistrer ».
- [ ] L’édition met à jour le type, la récurrence et la date, puis revient au détail avec « Fiche enregistrée. ».

### Réglages et thème

- [ ] Système / Clair / Sombre s’appliquent immédiatement à tous les écrans.
- [ ] Le mode Système suit le réglage de l’appareil.
- [ ] L’interrupteur d’inclusion est actif par défaut et son état est compréhensible sans couleur seule.
- [ ] Retour ramène à l’accueil et rend le focus à la pastille Réglages.

### Visuel et robustesse

- [ ] Les tokens clairs et sombres du § 5.1 sont utilisés sans substitution.
- [ ] Le fond à quatre couches et le seigaiha masqué sont reproduits ; aucun motif devant le contenu.
- [ ] Le verre est limité aux commandes secondaires ; les cartes restent opaques.
- [ ] Les boutons ont leurs états repos, survol, appui et focus ; les translations sont supprimées en mouvement réduit.
- [ ] Chaque cible tactile fait au moins 44 px ; les zones de sécurité sont respectées.
- [ ] Les contrastes de texte atteignent 4,5:1, y compris en survol ; le focus atteint 3:1.
- [ ] À 320 px et 390 px, aucun défilement horizontal ; les noms longs (jeu à 6 précommandes) passent à la ligne sans écraser le montant ni le chevron.
- [ ] La barre de variantes, les paramètres d’URL, les données de démonstration et le sélecteur de thème d’en-tête sont absents de la cible.
