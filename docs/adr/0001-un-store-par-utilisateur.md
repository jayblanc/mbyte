# ADR 0001 — Un store par utilisateur

## Contexte
La première version du store était multi-tenant : une seule instance, un dossier racine par utilisateur.

## Décision
Chaque utilisateur obtient sa propre instance du store, avec sa base PostgreSQL et son volume. Le Manager crée ces instances à la demande.

## Pourquoi
- La croissance du nombre d'utilisateurs se règle en lançant des stores, sans toucher au code.
- La taille d'une base est bornée par un seul utilisateur.
- Les données sont isolées par construction, pas par un filtre dans le code.
- Une panne ou une mise à jour ne touche qu'un utilisateur.

## Conséquences
- Un coût fixe par utilisateur : une JVM et un PostgreSQL.
- Il faut créer, router et retrouver les stores : rôle du Manager, de Traefik et de Consul.
- Le code du store ne filtre pas par propriétaire : il vérifie seulement que l'utilisateur connecté est le propriétaire du store (`@OnlyOwner`).
- Le partage entre utilisateurs devient un échange entre stores.
