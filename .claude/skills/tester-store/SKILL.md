---
name: tester-store
description: À utiliser pour lancer les tests du module store de mByte, ou quand un test du store échoue avec « UnknownHostException db » ou une erreur de connexion à PostgreSQL. Les tests du store ont besoin d'une base que ce script fournit.
---

# Lancer les tests du store

Les tests du store démarrent Quarkus, qui exige un PostgreSQL joignable. Sans le compose, l'hôte `db` n'existe pas et aucun test ne démarre.

Le script `test-store.sh` de ce dossier crée un PostgreSQL jetable, lance les tests, puis supprime le conteneur.

```bash
.claude/skills/tester-store/test-store.sh                          # tous les tests
.claude/skills/tester-store/test-store.sh -Dtest=FileServiceTest   # une classe
```

## À savoir

- Docker doit tourner. Le port 55432 est utilisé par défaut ; en cas de conflit : `MBYTE_TEST_PG_PORT=55433 .../test-store.sh`.
- La base est vide à chaque lancement : Liquibase recrée le schéma au démarrage.
- `StatusResourceTest` échoue hors du compose (il a besoin de Keycloak). Ce n'est pas une régression : cibler les autres tests avec `-Dtest=...`.
- Le Manager n'a pas besoin de ce script : ses tests utilisent une base H2 embarquée (`./mvnw -f manager test`).
