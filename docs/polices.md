# Polices du projet

| Police | Usage | Origine |
|---|---|---|
| **Wolofal v8** (`wolofal-128` … `wolofal-192`) | Style wolof, au choix du lecteur | Développée par Abdou Khadre Mbacké (XIDMA-AI) |
| Amiri | Style arabe classique (par défaut) | Open Font License |
| Source Sans 3 | Textes en français | Open Font License |

## La police wolofal

Le fichier livré (`wolof-font.ttf`, « SN V8 1ST ») déclarait un cadratin (unitsPerEm) de 2048 alors que
les lettres sont dessinées environ huit fois plus grand : à taille égale, le texte s'affichait démesuré.

Le fichier utilisé dans le projet est le **même dessin**, avec une seule valeur corrigée :

```python
from fontTools.ttLib import TTFont
f = TTFont('wolof-font.ttf')
f['head'].unitsPerEm = 16384      # aucun contour n'est modifié
f.save('wolofal-regular.ttf')
```

Aucun glyphe, aucune table de liaison (GSUB/GPOS) n'a été touché : seule la taille de référence change.
Les lettres occupent alors une hauteur normale, et l'ascendante vaut 0,99 cadratin.

Comme ce dessin reste un peu plus petit qu'Amiri et que son espace est étroit, le site et l'application
appliquent, uniquement pour cette police : taille × 1,28 et un espace entre les mots de 0,18 em
(l'interligne a changé avec la v8, voir plus bas).
Ces valeurs sont écrites à un seul endroit — `src/styles/_base.scss` pour le site, `lib/core/theme.dart` (enum `ArabicScript`) pour l'application.

Le fichier d'origine est conservé tel quel dans `docs/fonts-source/wolof-font.ttf`.

## XIDMA-AI

La police wolofal porte le nom de **XIDMA-AI**, la communauté fondée par son auteur : mettre l'intelligence
artificielle et le numérique au service du *xidma* de Cheikh Ahmadou Bamba. Le *xidma* est ce principe mouride
de travailler et d'aider sans rien attendre en retour, pour l'amour de Dieu. C'est l'esprit dans lequel
cette plateforme est construite.

## Wolofal v8 (23 décembre 2026)

La v8 remplace `wolofal-regular.ttf` partout (site, application, PDF). C'est une **série de 5 largeurs du même
dessin** : `wolofal-128` (normale), puis 144, 160, 176 et 192, de plus en plus condensées (largeur × 0,89,
0,80, 0,73, 0,67), avec la même hauteur de lettres. Site : `.woff2` ; application et PDF : `.ttf`.

Ce qui change dans le dessin (les tables de la police ne sont pas retouchées par le projet) :
- **finales courtes** : س ش ص ض ق ل ن ي perdent leur longue queue en fin de mot ;
- **règle ے** : ي/ى final s'écrit ے, y compris devant une hamza ;
- **diacritiques repositionnés** lettre par lettre, et espace ajouté entre lettres non liantes qui se touchaient ;
- métriques verticales réglées : ascendante 0,99 em, descendante 0,41 em.

Règles d'affichage :
- **Interligne minimum 1,40 em** (hauteur d'une ligne de la v8) : le site utilise 1,5 ; l'application
  multiplie la hauteur par 0,82 au lieu de 0,9.
- **Changer de largeur avant de réduire** : un hémistiche trop long pour sa colonne passe à 144, puis 160,
  176, 192, et seulement si la 192 déborde encore, la taille des lettres diminue (minimum 11 px sur le site).
  Ainsi toutes les lignes gardent la même taille de lettres. Site : `fitHemistichs()` dans `poem-page.ts` ;
  application : `BaytView.fitWolofalFamily` ; PDF : `apps/exports/builders/wolofal_fit.py` (largeur estimée
  d'après la police, calibrée sur le navigateur, car WeasyPrint ne peut pas mesurer).
- **Jamais de `letter-spacing` ni de `text-align: justify`** sur le texte Wolofal : cela casse les liaisons.
- **Jamais automatique** (décision du 23 décembre 2026) : le style Wolofal n'est affiché que si le lecteur
  le choisit, sur le site comme dans l'application, quelle que soit la taille de l'écran ou le zoom. Toutes
  ces règles ne concernent que le style Wolofal ; le style classique est inchangé.
- **Site, entre 768 et 1100 px** (style Wolofal choisi) : si deux hémistiches ne tiennent pas côte à côte
  même dans la largeur 192, le poème passe à un hémistiche par ligne avant de réduire les lettres.

Détails et limites connues : `docs/wolofal-v8.md`.
