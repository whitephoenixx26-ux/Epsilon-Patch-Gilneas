---
description: Checklist de validation du patch Epsilon avant publication
---

Fais une revue de pré-publication du patch dans `/patch` (et de sa source dans `/projet_noggit`). Vérifie, sans rien modifier, et présente un rapport avec statut OK / À corriger / Impossible à vérifier pour chaque point :

1. Arborescence du patch cohérente et nommage des fichiers uniforme.
2. Fichiers de carte attendus présents pour chaque tuile modifiée (ADT, WDT, et fichiers associés selon la cible d'export).
3. Assets custom référencés (modèles, textures) tous présents dans le patch ; pas de fichier orphelin.
4. Sortie de conversion à jour par rapport aux sources (dates de modification).
5. Points à tester en jeu (liste concrète : éclairage, collisions, navigation, textures, objets).
6. Changelog et crédits des assets tiers à jour.

Termine par les 3 actions prioritaires. Pour tout ce qui ne peut être vérifié que dans le jeu, dis-le clairement au lieu de supposer.
