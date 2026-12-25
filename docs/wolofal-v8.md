# Police Wolofal v8 — résumé et intégration dans Diwaan

## 1. Ce que contient la v8 (par rapport à `wolofal-regular.ttf`)

| Changement | Effet visible |
|---|---|
| **Finales courtes** (س ش ص ض ق ل ن ي, formes isolées et finales) | la queue longue disparaît en fin de mot (avant un espace) ; la jonction est renforcée (le « cou » entre la lettre et la finale n'est plus aminci) |
| **Règle ے** | ي/ى final → ے, y compris avant une hamza (مُضِيءُ) |
| **Encre normalisée** | les glyphes courts (trop gras) sont ramenés à l'épaisseur médiane (≈ 953 unités) ; le tatweel a la même épaisseur que les jonctions |
| **Diacritiques** | ancres des harakat repositionnées par lettre (collisions diacritique ↔ lettre : 1032→767 mots sur 29 596 ; diacritique ↔ sa propre lettre : 1452→627) |
| **Espace après lettres non-joignantes** | règle `mark` : 89 paires (ex. ر/و + ى) reçoivent l'espace nécessaire pour ne plus se toucher |
| **Série de 5 largeurs** : 128 · 144 · 160 · 176 · 192 | même dessin, de plus en plus condensé en largeur (×1, 0,89, 0,80, 0,73, 0,67), traits un peu plus gras ; sert à **garder la taille des lettres** sur les lignes longues |
| **Métriques verticales** | ascendante 0,99 em, descendante 0,41 em → hauteur de ligne « simple » = 1,40 em (aucune ligne ne se touche) |
| UPM | 16384 (comme `wolofal-regular.ttf` corrigé) |

Fichiers : `wolofal-128/144/160/176/192` en `.woff2` (≈ 300 Ko chacun) pour le site, `.ttf` pour l'application et le PDF.
Cadre de réglage identique à avant : taille × 1,28, espace entre mots 0,18 em ; **seul l'interligne change** (1,7 → 1,5).

## 2. Comportement voulu

1. Le style Wolofal n'est **jamais choisi automatiquement** (décision du 23 décembre 2026, qui remplace le mode automatique ≤ 1100 px proposé au départ) : il s'affiche seulement quand le lecteur le choisit. Le style classique ne change pas.
2. Chaque sadr occupe sa propre ligne sous 768 px ; entre 768 et 1100 px, en Wolofal, le poème passe à un hémistiche par ligne si deux ne tiennent pas côte à côte même en largeur 192.
3. Un sadr trop long **change de largeur de police (144 → 192) avant de rétrécir**, pour que toutes les lignes gardent la même taille de lettres. Si même la 192 ne suffit pas, on réduit la taille comme avant (minimum 11 px).

## 3. Site (Angular) — fichiers modifiés dans la branche `wolofal-v8`

- `frontend/public/fonts/` : 5 `.woff2` (l'ancien `wolofal-regular.ttf` est supprimé).
- `frontend/src/styles/_base.scss` : 5 `@font-face` (`Wolofal`, `Wolofal 144` … `Wolofal 192`) ; `.script-wolofal .ar` : interligne 1,5, `letter-spacing: 0`, `font-feature-settings: "ccmp","calt","liga","kern","mark","mkmk"`.
- `frontend/src/app/core/services/reading.service.ts` : inchangé (le choix du lecteur, clé `diwan.script`, classique par défaut).
- `frontend/src/app/features/poem/poem-page/poem-page.ts` : `fitHemistichs()` essaie d'abord `Wolofal 144, 160, 176, 192` (largeur `scrollWidth` ≤ `clientWidth`), puis seulement réduit `font-size`.

Points d'attention :
- Ne jamais mettre de `letter-spacing` ni de `text-align: justify` sur le texte Wolofal (casse les jonctions).
- Les 5 familles sont chargées seulement si utilisées (`font-display: swap`) ; `document.fonts.ready` relance déjà `fitHemistichs`. Pas de préchargement : un lecteur en style classique ne télécharge pas la police Wolofal.

## 4. Application Flutter

`pubspec.yaml` : familles `Wolofal` (128), `Wolofal144` … `Wolofal192` (déjà modifié). Dans `bayt_view.dart`, remplacer le `FittedBox(scaleDown)` pour le style wolofal par un choix de famille mesuré :

```dart
/// First family (normal → most condensed) in which [text] fits [maxWidth] at [size]; null if none does.
String? fitWolofalFamily(String text, double size, double maxWidth, TextStyle base) {
  for (final family in const ['Wolofal', 'Wolofal144', 'Wolofal160', 'Wolofal176', 'Wolofal192']) {
    final tp = TextPainter(
      text: TextSpan(text: text, style: base.copyWith(fontFamily: family)),
      textDirection: TextDirection.rtl,
      maxLines: 1,
    )..layout();
    if (tp.width <= maxWidth) return family;
  }
  return null; // keep FittedBox(scaleDown) as the last resort
}
```

Largeur disponible d'un hémistiche : `constraints.maxWidth - _numberWidth` (téléphone, un sadr par ligne) ou `(constraints.maxWidth - _numberWidth - 28) / 2` (large). Le style par défaut reste classique, sur téléphone aussi.
(Intégré dans `bayt_view.dart` le 23 décembre 2026, avec `TextPainter` et l'échelle de texte du téléphone ; à essayer sur un appareil.)

## 5. Export PDF (backend)

`poem.html` déclare les 5 familles (fichiers `.ttf` dans `static/exports/fonts/`). Même règle de repli : utiliser `font-family: "Wolofal 160", "Wolofal"` sur les lignes longues si besoin.

## 6. Régénérer la police

Le pipeline n'est pas dans le dépôt (comme les autres outils de recherche) : il est dans `wolofal-v8.zip` > `wolofal-v8.patch`, dossier `tools/font/v8/`, qui contient le pipeline (`fontlib.py`, `buildall7.py`, `pairs.py`, `optimize.py`, tables `offsets_total.json`, `pairs128.json`, `ctx128.json`) et le générateur de livres `khassida_book.py`. Source de départ : `docs/fonts-source/wolofal-short-source.ttf` (ta version avec finales courtes).

## 7. Limites connues

- Collisions diacritique ↔ lettre voisine : 785 mots sur 29 596 (police 128) encore concernés, surtout la kasra après و/ر/ز/ا et devant ے.
- Non testé : le build Angular et l'application Flutter (aucun `node_modules`/SDK ici), le rendu dans Safari/iOS, et Word pour les DOCX.
