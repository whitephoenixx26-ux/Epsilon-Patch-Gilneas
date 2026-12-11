---
title: Journal de bord - Patch Epsilon
type: journal
projet: patch-epsilon
tags: [wow, epsilon, mapping, noggit]
created: 2026-12-11
---

# Journal de bord - Patch Epsilon

## Sommaire

- [[#État actuel]]
- [[#Journal]]

## État actuel

> [!note] État au 2026-12-11
> Établi par analyse des fichiers : `patch/`, `E:\noggit`, et la production en lecture seule. **Rien n'a été testé en jeu.**
> Référence de comparaison : l'export retail de la carte (`E:\noggit\downported`, ADT 3.3.5 non modifiées).
> Notation des tuiles : `X_Y` (ex. `28_34` = `gilneas2_28_34.adt`).

### Vue d'ensemble

| Dossier du patch | Contenu | Origine |
|---|---|---|
| `patch/gilneas2` | 60 tuiles ADT de la carte retail **Gilneas2** (X 24 à 32, Y 31 à 37), au format split (racine, obj0, obj1, tex0) = 240 fichiers. Pas de WDT ni de WDL : ce sont ceux du client qui sont utilisés. | MapUpconverter (`MU-1`) depuis le projet Noggit `E:\noggit\RelWithDebInfo\projects\gilneas2` |
| `patch/shadowfang` | 26 textures BLP retexturées : 23 de Shadowfang (`bm_shdwfang_*`) et 3 génériques (`mm_duskwood_roof_02`, `stormwindbarrel`, `stormwindcrate01`) | retexture manuelle, 23-24/10 |
| `patch/ShadowfangVenn` | WMO Shadowfang : racine `ld_shadowfang.wmo` + groupes `_004` et `_008` | `patches venn.zip` |

- `patch/` est **identique octet pour octet à la production** (hashs MD5 des 272 fichiers).
- Les `patch.json` sont cohérents : aucun fichier manquant ni orphelin, aucun ID en double.
- `scripts/validate.ps1` : 0 erreur, 0 avertissement.

### Fait, par zone

- **Gilneas City** (`28_34`, `28_35`, `29_34`, `29_35` : cathédrale, quartier marchand, place, quartier de la prison). Retouches du 09/12 : terrain repeint (la couche `tcb_sicklysky` a disparu des 4 tuiles), un pont du quartier industriel et des segments du mur de Greymane ajoutés en `28_34`, 11 doodads retirés.
- **Mur de Greymane** (`28_32` → `30_34`). Segments `gilneas_greymane_wall.wmo` ajoutés sur 8 tuiles (24/10). Tours de garde M2 ajoutées en `30_34` et `31_34`. En `31_34`, 27 doodads et 1 WMO retirés.
- **Côte ouest / port** (`26_34` à `27_36`) :
  - second Shadowfang Keep placé, à cheval sur `26_34`, `26_35`, `27_34`, `27_35` ;
  - phare brisé ajouté en `26_35` ;
  - gros nettoyage de `27_35` : −278 doodads, −1 WMO, texture de rivage `gn_shoreb` retirée ;
  - 4 WMO retirés en `26_34`, 2 en `27_36`.
- **Nord de la ville** : −98 doodads en `29_33`, −6 en `28_33`.
- **Bordure ouest** (`25_34`, `25_35`, `26_36`) : 4 WMO supprimés, retouches du terrain (23/10).
- **Shadowfang Keep (WMO)** :
  - 26 textures retexturées (256×256 DXT1 avec mipmaps) ;
  - dans le WMO livré, la racine ne diffère que de 20 octets dans `MODD` (placement de doodads) ;
  - les groupes `_004` et `_008` ne gagnent qu'un chunk `MOBS` de 24 octets. **Aucune modification de géométrie n'est en production.**
- **Tuiles strictement identiques à l'original** (14) : `24_33` à `24_36`, `25_31` à `25_33`, `25_36`, `25_37`, `26_37`, `28_37`, `30_37`, `31_37`, `32_37`.
- **Autres tuiles** : environ 30 tuiles ont été re-sauvées en masse le 24/10 vers 04:27, sans changement d'objets. Il peut y avoir eu des retouches de terrain ou de peinture, mais ce n'est pas vérifiable sans comparer les hauteurs et les alphamaps.

### Inachevé ou incohérent

1. **Shadowfang : Noggit et le jeu n'affichent pas le même WMO.** Le projet Noggit contient une version exportée de Blender au format 3.3.5 : 9 groupes, 11 doodads, datée du 24/10 06:31, et jamais livrée. En jeu, c'est le WMO retail (10 groupes, 16 doodads) qui s'affiche, avec seulement `_004` et `_008` patchés. La « remodélisation » visible dans Noggit n'est donc pas celle du jeu, et les numéros de groupes ne correspondent pas entre les deux versions.
2. **Deux Shadowfang Keep sur la carte** : l'original (`28_32`/`29_32`, uid 5922034) et la copie de la côte (uid 24). Il faut confirmer que c'est voulu.
3. **`E:\noggit\exporttextures`** (24/10, 01:38 à 01:43) contient les 26 mêmes noms de fichiers que `patch/shadowfang` (00:34), mais leur contenu diffère pour les 26. Soit c'est une itération plus récente qui n'a pas été livrée, soit ce sont les originaux : à trancher.
4. **`E:\noggit\Shadowfangretexture\noggit335`** : 14 atlas `ld_shadowfanginterior_*_lod*` sans mipmaps, non intégrés. Son `LISEZ_MOI` indique « remplacement en jeu non validé ». Le nom du dossier est trompeur : `wmo_original` est au format moderne, pas 3.3.5.
5. **Conversion peut-être incomplète** : en `26_34` et `27_34`, l'ADT Noggit date du 09/12 14:47 alors que la racine et le tex0 du patch datent du 25/10. Même cas pour `28_34` (Noggit 14:55, patch 14:52). Les objets correspondent ; le terrain ou la peinture restent à confirmer par une reconversion.
6. **Ambiance (ciel, brouillard, lumière)** : rien dans `patch/` ne la porte. Le `Light.dbc` et le `Map.dbc` du projet Noggit ne servent qu'à Noggit. En jeu, l'ambiance est celle du retail.
7. **La carte de base est la Gilneas2 retail, c'est-à-dire l'état après l'invasion** : architecture réprouvée (`29_31`), égout de Dalaran (`31_31`), navire elfe (`27_34`/`28_34`), maisons détruites. Elle réutilise aussi des bâtiments de Duskwood, de Westfall et d'Arathi (`29_31` à `32_33`). L'ajout du phare brisé va dans le sens « ville en ruine » : l'époque visée reste à fixer avec le MJ.
8. **`CHANGELOG.md` 0.1.0** : le contenu est très résumé et ne permet pas de savoir ce qui a été livré, tuile par tuile.

### Risques

> [!warning] MapUpconverter écrit directement en production (choix assumé)
> `outputDir` = `E:\Epsilon927\Epsilon\_retail_\Patches\gilneas2`, avec `convertOnSave` : chaque sauvegarde Noggit est visible en jeu tout de suite. Contrepartie : pas de sauvegarde automatique de la production. Parade : lancer `scripts/snapshot.ps1` puis committer régulièrement (au moins en fin de session).

> [!warning] Goudrongue : terrain noir en jeu, normal dans Noggit (corrigé le 12/12, commit `15ebc92`)
> Le Swap de `tcb_sicklysky` vers `gn_dirtb` a gardé le flag `0x400` (réflexion cubemap) sur 137 calques : `28_34` (20), `28_35` (18), `29_34` (44), `29_35` (55). Noggit l'ignore, le client moderne non. Correctif : `scripts/fix-cubemap-flags.ps1 -Apply` (Noggit fermé), puis re-sauvegarde des 4 tuiles dans Noggit. Il reste du `tcb_sicklysky` en `27_35` et `29_33` : ne pas faire de Swap dessus, ou relancer le script après.

1. **Retextures à portée globale.** Le remplacement se fait par FileDataID (l'identifiant de fichier du client), donc il touche tout le jeu :
   - `stormwindbarrel` et `stormwindcrate01` : tonneaux et caisses présents partout ;
   - `mm_duskwood_roof_02` : toits de Duskwood, y compris sur les bâtiments Duskwood de Gilneas2 ;
   - textures `bm_shdwfang_*` : également le donjon de la Forêt des Pins-Argentés.
2. **Production** : `gilneas-azra` a été supprimé par Mehdi le 11/12. Restent des zips dans `Patches` (`gilneas.zip`, `gilneas2.zip`, `gilneas2old*.zip`, `patches venn.zip`).
3. **Aller-retour de format sur toute la carte.** Les 60 tuiles passent du retail au 3.3.5 puis reviennent au retail, y compris les 14 tuiles non modifiées, qui remplacent ainsi le retail sans raison. Une perte de données propres au format moderne est possible : à vérifier en jeu sur une tuile non touchée.
4. **Source d'édition** : versionnée depuis le 11/12 dans `source/` via `scripts/snapshot.ps1`. Le quota Git LFS du compte GitHub est à surveiller (environ 110 Mo par snapshot complet au départ, puis seules les tuiles modifiées s'ajoutent).
5. **WDL non régénéré** (`generateWDTWDL: false`) : le relief vu de loin reste celui du retail. C'est acceptable tant que les hauteurs changent peu.
6. **uniqueId bas** (24 à 126) attribués par Noggit : aucune collision aujourd'hui (vérifié sur les 60 obj0), à surveiller lors d'imports d'objets.
7. **Textures en 256×256** : à comparer avec la résolution des originaux, sous peine d'une perte de netteté.

## Journal

### 2026-12-11 - Mise en place du projet

- Création du dossier de pilotage `Epsilon-Patch` (contexte Claude Code, commandes `/etat` et `/pre-publication`, script de déploiement).
- Prochaine étape : compléter `CLAUDE.md` (chemins, commandes des convertisseurs) et renseigner la destination dans `scripts/deploy.ps1`.

### 2026-12-11 - Audit, versioning, Goudrongue

- Audit complet de `patch/`, de Noggit et de la production : voir [[#État actuel]].
- Direction artistique fixée : **Gilnéas intacte** (avant l'invasion).
- `gilneas-azra` supprimé de la production (Mehdi).
- Versioning : `scripts/snapshot.ps1` copie la production vers `patch/` et les sources Noggit vers `source/` ; `.dbc`, `.db2` et `.zip` ajoutés à Git LFS.
- Goudrongue diagnostiquée (flag cubemap 0x400 resté après Swap) ; correctif `scripts/fix-cubemap-flags.ps1`.
- Prochaine étape : fermer Noggit, `fix-cubemap-flags.ps1 -Apply`, re-sauvegarder `28_34`, `28_35`, `29_34` et `29_35`, vérifier en jeu, puis `snapshot.ps1` et commit.

### 2026-12-12 - Goudrongue corrigée, zone sud

- Goudrongue corrigée et vérifiée en jeu (commit `15ebc92`). Le script ne trouve plus aucun calque à corriger.
- Zone sud (`26_35`, `27_35`, `27_36`) : terrain aplani et retexturé, 58 doodads retirés (commit `b279c0f`).
- Première utilisation de la routine `snapshot.ps1`, `validate.ps1`, puis commits par sujet.
- À vérifier : le relief vu de loin au-dessus de la zone aplanie. Le WDL retail n'est pas régénéré (`generateWDTWDL: false`).
- Il reste du `tcb_sicklysky` en `27_35` (2 calques) et en `29_33` (7 calques).
- Prochaine étape : poursuivre la zone sud ; retirer les éléments post-invasion selon la direction artistique « Gilnéas intacte ».
