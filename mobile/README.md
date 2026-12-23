# Diwan · application mobile (Flutter)

Application Android et iOS de la plateforme Diwan. Elle lit les diwans et les khassaïdes depuis **la même API Django**
que le site web : un poème importé dans la base apparaît en même temps sur le site et dans l'application.

## Écrans et fonctionnalités

| Écran | Contenu | API |
|---|---|---|
| Accueil | Cheikh Ahmadou Bamba, corpus en chiffres, biographie complète, chronologie, projet & xidma | `/api/v1/corpus/` |
| Les diwans | Les 7 diwans et le nombre de khassaïdes en ligne | `/api/v1/diwans/` |
| Un diwan | Khassaïdes (pagination 50 par page), recherche arabe sans harakat, favoris | `/api/v1/diwans/diwan-01/` |
| Recherche | Recherche globale (titres, codes, vers arabes, transcription phonétique), filtres par périmètre et diwan | `/api/v1/search/` |
| Favoris | Liste locale persistante des khassaïdes enregistrées, filtre, partage de liste | — |
| Une khassida | Texte vocalisé, acrostiche en rouge, écriture Classique/Wolofal, transcription, thèmes (Clair/Sépia/Sombre), taille A-/A+, PDF, partage, poèmes voisins | `/api/v1/diwans/diwan-01/poems/008/` + `.../pdf/` |
| Paramètres | Langue (FR, EN, AR avec RTL, Wolof), lecture & apparence, cache hors-ligne, adresse du serveur | — |

## Installation (une seule fois)

```bash
cd diwan-platform/mobile
flutter create --org sn.diwan --project-name diwan_app --platforms android,ios .
python tool/setup_platforms.py        # python3 sous macOS / Linux
flutter pub get
flutter test
flutter run
```

## Adresse de l'API

1. Lancer le backend : `python manage.py runserver` (ou `runserver 0.0.0.0:8000` pour un téléphone réel).
2. L'application choisit toute seule : `http://10.0.2.2:8000/api/v1` sur l'émulateur Android, `http://127.0.0.1:8000/api/v1` sur le simulateur iOS.
3. Téléphone réel : ouvrir **Paramètres** dans l'application et saisir `http://<adresse IP de l'ordinateur>:8000/api/v1`
   (l'adresse IP doit aussi figurer dans `DJANGO_ALLOWED_HOSTS`).
4. Version publiée : `flutter build apk --dart-define=API_URL=https://<domaine>/api/v1`.

## Style d'écriture : classique ou wolofal

Sur la page d'une khassida ou dans **Paramètres**, le lecteur choisit entre les lettres arabes classiques (Amiri) et le **style wolofal**,
la police développée pour ce projet par Abdou Khadre Mbacké. Le choix est enregistré sur le téléphone et
s'applique à toutes les pages.

## Organisation du code

```
lib/
├── main.dart, app.dart           démarrage, scopes, thème dynamique, i18n et direction RTL/LTR
├── core/
│   ├── config.dart               adresse de l'API par défaut
│   ├── settings.dart             paramètres enregistrés (API, langue, thème, taille, script, transcription)
│   ├── favorites.dart            stockage local des favoris
│   ├── offline_cache.dart        cache hors-ligne LRU (corpus, diwans, 40 khassaïdes)
│   ├── i18n.dart                 dictionnaire FR / EN / AR / WO
│   ├── api_client.dart           appels à l'API, recherche et téléchargement PDF
│   ├── arabic.dart               recherche sans harakat, lettres d'acrostiche
│   ├── format.dart               nombres à la française
│   └── theme.dart                palettes Clair / Sépia / Sombre et polices
├── data/
│   ├── corpus_static.dart        titres et chiffres des 7 diwans (disponibles hors connexion)
│   └── models/                   corpus.dart, diwan.dart, poem.dart, search.dart, favorite.dart
├── features/
│   ├── shell/                    navigation principale à 4 onglets
│   ├── home/                     accueil
│   ├── diwans/                   liste des diwans, page d'un diwan (paginée 50/page)
│   ├── search/                   recherche globale dans le corpus
│   ├── favorites/                khassaïdes favorites
│   ├── poem/                     lecteur de khassida (thèmes, taille, PDF, partage, favoris)
│   └── settings/                 langue, lecture, cache hors-ligne, adresse du serveur
└── shared/widgets/               bayt, texte arabe, sélecteur de langue, messages, numéro
assets/
├── images/cheikh-ahmadou-bamba.jpg, logo.png
└── fonts/                        Amiri, Wolofal, Source Sans 3
```
