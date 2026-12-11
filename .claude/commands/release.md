---
description: Prépare une livraison du patch (version, changelog, validation, tag local)
argument-hint: "[patch|minor|major]"
---

Prépare une livraison du patch. Type d'incrément demandé : $ARGUMENTS (si vide, propose-le d'après les changements).

1. Vérifie que l'arbre Git est propre ou que seuls des fichiers liés à la livraison sont modifiés (`git status`). Sinon, arrête-toi et liste ce qui traîne.
2. Lis les commits depuis le dernier tag (`git log <dernier-tag>..HEAD --oneline`) et la section `## [Unreleased]` de `CHANGELOG.md`.
3. Propose le nouveau numéro de version (règles de `CLAUDE.md`, section Versioning) et **attends mon accord**.
4. Après accord :
   - mets à jour `VERSION` ;
   - déplace le contenu de `[Unreleased]` sous `## [x.y.z] - AAAA-MM-JJ` dans `CHANGELOG.md`, en reformulant en puces claires pour des joueurs/MJ (pas de jargon de commit) ;
   - lance `scripts/validate.ps1` et, s'il y a des erreurs, arrête-toi ;
   - crée un commit `chore(release): vX.Y.Z` et le tag local `vX.Y.Z`.
5. **Ne pousse rien.** Termine en me donnant la commande à lancer moi-même : `git push --follow-tags`, et rappelle que le workflow GitHub construira alors la Release.

Ne lance ni `deploy.ps1` ni `rollback.ps1`.
