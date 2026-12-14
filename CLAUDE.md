# Patch Epsilon — [GILNEAS]

## Objectif

Produire et maintenir un ensemble de patchs visant à améliorer l'immersion et la qualité du RP du projet "Gilnéas", leadé par mon MJ. Les patchs ont pour objectif de correspondre un maximum à la direction artistique initiale de la zone Gilnéas existant depuis l'extension WoW Cataclysm.

Le patch est déjà bien avancé (mapping, légères retextures et remodélisation de Shadowfang Keep/Donjon d'Ombrecroc). **Ne repars jamais de zéro** : lis d'abord `docs/journal.md` et l'arborescence réelle avant de proposer quoi que ce soit.

## Profil de l'utilisateur

Mehdi, développeur / data engineer. À l'aise avec scripts, Git, ligne de commande. Pas besoin d'explications de programmation, mais explique le vocabulaire WoW (ADT, WDT, WMO, M2, BLP…) quand c'est utile. Réponses en français, directes, pratiques.

## Emplacements

Ce dossier (`Epsilon-Patch`) est le **dossier de pilotage**. Il est versionné avec Git (dépôt GitHub privé). Deux autres dossiers existent hors de celui-ci :

| Rôle | Chemin | Règle pour Claude |
|---|---|---|
| Projet (ici) | `E:\Epsilon-Patch` | Lecture et écriture |
| Noggit et outils | `E:\noggit` | Lecture ; écriture seulement dans les sorties de conversion, sur demande |
| Epsilon (**PRODUCTION**) | `E:\Epsilon927\Epsilon` | **Lecture seule. Ne jamais y écrire.** |

Le dossier Noggit contient : Noggit, multiconverter, mapupconverter, wow.export, convertisseur BLP/PNG, et des exports et tests qui sont des **brouillons**. Seul `patch/` (ici) fait foi.

Les dossiers hors projet s'ajoutent à la session avec `claude --add-dir "<chemin>"` ou `/add-dir`.

### Contenu de ce dossier

```
CLAUDE.md               ce fichier
VERSION                 version courante du patch (x.y.z)
CHANGELOG.md            historique des versions
.gitattributes          règles Git LFS pour les binaires
.claude/                skill et commandes (/etat, /pre-publication, /release)
.github/workflows/      validation et publication automatiques
docs/journal.md         journal de bord et état du projet
scripts/validate.ps1    contrôles de cohérence de patch/
scripts/snapshot.ps1    copie prod -> patch/ et sources Noggit -> source/ (lecture seule sur prod et Noggit)
scripts/fix-cubemap-flags.ps1  corrige la « Goudrongue » (flag cubemap resté sur un calque après Swap)
scripts/package.ps1     construit le zip de livraison dans dist/
scripts/deploy.ps1      déploiement vers Epsilon (lancé par Mehdi uniquement)
scripts/rollback.ps1    annule le dernier déploiement (lancé par Mehdi uniquement)
patch/                  version finale du patch (source de vérité)
source/                 sources d'édition : projet Noggit 3.3.5, settings MapUpconverter, travail Shadowfang
dist/                   zips générés (non versionnés)
backups/                sauvegardes automatiques de deploy.ps1 (non versionnées)
```

## Outils

- Éditeur de cartes : Noggit Red
- multiconverter : E:\noggit\EnsureFilenamesMulticonverter
- mapupconverter : E:\noggit\MapUpconverter
- convertisseur BLP/PNG : E:\noggit\BLPNG Converter.exe
- wow.export : usage manuel (interface graphique)
- Blender 5.2 et 3.4 + WoW Blender Studio (WBS)
- Shell : PowerShell sous Windows. Utilise des chemins Windows.

## Chaîne de travail

1. Édition de la carte dans Noggit (terrain, textures, eau, objets, éclairage).
2. Création ou modification de modèles (M2 / WMO) dans Blender avec WBS si nécessaire.
3. **Carte : MapUpconverter écrit directement dans la production à chaque sauvegarde Noggit** (`convertOnSave`, choix assumé de Mehdi pour tester en direct). Assets hors carte : multiconverter, convertisseur BLP, puis `scripts/deploy.ps1` (lancé par Mehdi).
4. Test en jeu, itération.
5. Versionnement : `scripts/snapshot.ps1` (prod -> `patch/`, Noggit -> `source/`), `scripts/validate.ps1`, puis commit.
6. Livraison : `/release` (version, changelog, tag), puis publication GitHub.

## Direction artistique

**Gilnéas intacte** (zone de départ worgen de Cataclysm, avant l'invasion). La carte de base (Gilneas2 retail) est l'état post-invasion : les éléments réprouvés, le navire elfe et les ruines sont à retirer ou remplacer.

## Pièges connus

- **Goudrongue** (terrain noir en jeu, normal dans Noggit) : un Swap depuis une texture `tileset/terrain cube maps/tcb_*` laisse le flag 0x400 (réflexion cubemap) sur le calque. Correction : `scripts/fix-cubemap-flags.ps1` (Noggit fermé), puis re-sauvegarde dans Noggit.
- **Sodague** (ground effects étrangers en jeu, par exemple des canettes, invisibles dans Noggit) : MapUpconverter remplace l'effectId de chaque calque par un ID tiré de `meta\GroundEffectIDsByTextureFileID.json`, table prévue pour des cartes 3.3.5. Nos ADT ont déjà les IDs retail. Correction : `scripts/build-groundeffect-map.ps1` génère `source/mapupconverter/GroundEffectIDsByTextureFileID.json`, à installer dans `MapUpconverter\meta`, puis reconversion complète. À relancer si on peint une texture qui n'était pas encore utilisée sur la carte.
- **Rafraîchissement en jeu bloqué** après un crash : un `Wow.exe` sans fenêtre reste actif et garde le port d'Arbiter (38415). Le tuer dans le Gestionnaire des tâches.

## Versioning et livraison

- **Version** dans `VERSION`, format `MAJOR.MINOR.PATCH`. `0.x.y` tant que le RP n'est pas lancé. MINOR = nouvelle zone ou changement visible ; PATCH = correctif.
- **Commits** courts et préfixés : `feat:` (nouveau contenu), `fix:` (correctif), `asset:` (modèle, texture), `chore:`, `docs:`.
- **CHANGELOG.md** : toute modification notable est notée sous `## [Unreleased]`, puis déplacée sous le numéro de version à la livraison.
- **Tags** `vX.Y.Z` = livraisons. Un tag poussé sur GitHub déclenche le workflow de publication (validation, zip, Release).
- **Binaires** (ADT, BLP, M2, WMO, etc.) via Git LFS. `.gitattributes` doit être committé avant tout ajout de binaire.
- **Règle** : commits locaux autorisés quand je le demande ou via `/release`. **`git push` de `main` autorisé automatiquement après chaque passage de la pipeline** (snapshot, validation, commit), accord donné le 2026-12-12. **Jamais de push de tag** (c'est une livraison aux joueurs), **ni de `deploy.ps1` ou `rollback.ps1`, sans que je le demande explicitement.**

## Règles de fonctionnement

- **Production** : n'écris, ne supprime et ne déplace jamais rien dans le dossier Epsilon. Ne lance pas `scripts/deploy.ps1` ni `scripts/rollback.ps1` : prépare `patch/`, puis dis-moi de les lancer (avec `-WhatIf` d'abord).
- **Sauvegarde avant conversion** : jamais de conversion sans copie ou commit préalable.
- **Ne supprime et n'écrase aucun fichier** du dossier Noggit ou de `patch/` sans l'annoncer et obtenir mon accord.
- Les sorties de conversion se régénèrent : ne les édite pas à la main.
- **N'invente pas** de chemin, d'option d'export ni de version d'outil. Si tu n'es pas sûr, dis-le et propose un test à faire.
- Vérifie par recherche web les versions récentes des outils avant de recommander un téléchargement.
- Pas de redistribution d'assets Blizzard ou tiers sans droit ; garde la trace des crédits pour les assets communautaires réutilisés.
- Pour diagnostiquer, demande : message d'erreur exact, versions des outils, cible d'export, et ce qui diffère entre « fonctionne dans Noggit » et « casse en jeu ».
- Pour automatiser (vérification de l'arborescence, assets référencés vs présents, renommage en lot, packaging), propose des scripts PowerShell ou Python rangés dans `scripts/`.
- Scripts PowerShell : messages en ASCII (sans accents), pour rester compatibles avec Windows PowerShell 5.1.

## Fin de session

Mets à jour `docs/journal.md` : ce qui a été fait, problèmes rencontrés, prochaine étape. Commande dédiée : `/etat`. Avant publication : `/pre-publication`, puis `/release`.

## Documentation

Les notes destinées à Obsidian (dans `docs/`) suivent ce format : frontmatter YAML, table des matières avec liens internes, callouts natifs (`> [!note]`, `> [!warning]`), hiérarchie de titres propre.
