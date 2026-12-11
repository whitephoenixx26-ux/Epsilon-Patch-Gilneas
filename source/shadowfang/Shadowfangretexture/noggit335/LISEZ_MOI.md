# Shadowfang Keep - Gilneas | Pack de travail

Fichiers de textures recolores en BLP2/DXT1 (256x256, 1 mipmap), avec copies PNG pour retouches et WMO d'origine conserves sans modification.

- 14 textures BLP reencodees, noms conserves, organisees dans `textures_blp/`.
- 14 PNG recolores dans `textures_png/`.
- 1 WMO racine et groupes _000 a _009 dans `wmo_original/` (une copie alternative ld_shadowfang(1).wmo incluse).
- Le fichier racine annonce 10 groupes ; les 10 fichiers correspondants sont presents.

## IMPORTANT : limite d'integration
Les 14 BLP envoyes sont des atlas `ld_shadowfanginterior_*_lod*`. Le manifeste fourni pour `ld_shadowfang.wmo` liste 26 autres textures `bm_shdwfang_*` et similaires, via des IDs. Il n'est donc pas etabli que ce WMO utilise directement ces 14 atlas. Le WMO n'a pas ete re-ecrit et le remplacement en jeu n'est PAS valide. Ces BLP sont un export techniquement lisible, mais pas une garantie de rendu dans Noggit ou le client cible.

Pour completer : obtenir les 26 BLP du manifeste, confirmer quel WMO/interior emploie les atlas LOD, ainsi que la version exacte du client WoW et le mecanisme de remplacement de fichiers. Conserver une sauvegarde des originaux.

## Controle
Tous les BLP generes ont ete reouverts avec Pillow et verifies a la dimension 256x256. Compression DXT1 32768 octets par image ; pas de mipmaps additionnels, comme les fichiers BLP fournis.
