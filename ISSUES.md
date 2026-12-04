# Constats sur le code de mByte

Relevés lors de l'analyse du code pour la préparation du cours (décembre 2026).
Chaque constat indique s'il a été **vérifié** (reproduit par un test ou une exécution) ou seulement **lu** dans le code.

Plusieurs sont de bons supports de TP ou de projet : ils ne sont pas forcément à corriger avant le cours.

## Fonctionnel

### F1 — Impossible de supprimer ou de remplacer un fichier (vérifié)

`DataStoreBean.delete()` lève `DataStoreException("NOT IMPLEMENTED")` (`store/.../data/DataStoreBean.java:158`).

- `DELETE /api/nodes/{id}/{name}` échoue pour un fichier ; seul un dossier vide peut être supprimé.
- `PUT /api/nodes/{id}/{name}` échoue aussi : la mise à jour supprime puis recrée (`NodesResource.java:150`).

Les contenus sont adressés par leur empreinte SHA-256 et donc partagés entre fichiers identiques : supprimer un contenu suppose de vérifier qu'aucun autre nœud ne le référence.

### F2 — `decMetric` ne décrémente pas correctement (lu)

`MetricsServiceBean.decMetric` utilise `Math.min(valeur - 1, 0L)` (`store/.../metrics/MetricsServiceBean.java:77`). Le résultat est toujours inférieur ou égal à zéro ; l'intention était sans doute `Math.max` pour ne pas descendre sous zéro. Aucune méthode n'utilise `DECREMENT` aujourd'hui.

### F3 — Pas de reprise des process interrompus dans le Manager (lu)

`ProcessEngineBean.init()` contient un `TODO` : les process non terminés ne sont pas rechargés au démarrage (`manager/.../process/ProcessEngineBean.java:55`). Le retour arrière en cas d'échec d'une tâche n'est pas implémenté non plus (ligne 160). Le comportement réel quand un Manager est tué pendant une création de store est à observer (c'est l'objet d'une étape du TP 2).

### F4 — `locateApp` n'est jamais appelé (lu)

`CoreServiceBean.locateApp` interroge Consul mais n'a aucun appelant (`manager/.../core/CoreServiceBean.java:206`). Le Manager n'exploite donc pas l'annuaire.

## Performance

### P1 — Pagination des enfants d'un dossier faite en Java (lu)

`NodesResource.children` charge **tous** les enfants puis applique `skip` / `limit` en mémoire (`store/.../api/resources/NodesResource.java:112`). À faire en base (`setFirstResult` / `setMaxResults`).

### P2 — Une requête par niveau pour le chemin d'un nœud (lu)

`FileServiceBean.path` remonte les ancêtres un par un (`store/.../files/FileServiceBean.java:97`). Conséquence directe du stockage de l'arbre en liste d'adjacence. Pistes : requête récursive, chemin stocké, cache.

### P3 — Les index déclarés sur `Node` existent-ils en base ? (à vérifier)

L'entité déclare deux index (`store/.../files/entity/Node.java:34-35`), mais le schéma est créé par Liquibase, dont le `changeLog.xml` ne contient aucun `createIndex`. Si Hibernate ne génère pas le schéma, ces index n'existent pas. À contrôler avec `\d node`.

### P4 — `findAll` charge tous les nœuds et recalcule chaque chemin (lu)

`FileServiceBean.findAll` (`FileServiceBean.java:117`) combine un chargement complet de la table et le problème P2 pour chaque nœud. Méthode de test restée dans le service.

## Concurrence

### C1 — L'unicité du nom dans un dossier n'est garantie par rien (lu)

`add` vérifie l'absence du nom puis insère (`FileServiceBean.java:154` et `177`). Deux requêtes simultanées peuvent créer deux nœuds de même nom dans le même dossier. Il manque une contrainte `UNIQUE (parent, name)` ; l'index `parent_name` n'est pas unique.

### C2 — La ligne du dossier parent est un point de contention (lu)

Chaque ajout ou suppression modifie le compteur et la date du parent (`FileServiceBean.java:161`, `187`, `217`). Avec `@Version` sur `Node`, des dépôts simultanés dans un même dossier entrent en conflit : l'un échoue avec une `OptimisticLockException`, sans nouvelle tentative.

### C3 — `loadNodeWithLock` n'est pas utilisé (lu)

Le verrou pessimiste est écrit (`FileServiceBean.java:238`) mais aucun appel ne s'en sert.

### C4 — Initialisation de la racine protégée seulement dans la JVM (lu)

`init()` s'appuie sur `synchronized` et une variable `static` (`FileServiceBean.java:53`). Sans effet entre deux instances d'un même store. L'initialisation exige par ailleurs une transaction active au premier appel du service, ce qui n'est pas garanti (constaté en écrivant `FileServiceTest`).

## Passage à l'échelle

Ce qui empêche aujourd'hui de lancer deux instances d'un même store, et ce qui limite le Manager.

| # | Constat | Où |
|---|---|---|
| S1 | Contenu des fichiers sur le disque du conteneur | `store/.../data/DataStoreBean.java` |
| S2 | Index Lucene sur le disque local, un seul écrivain possible | `store/.../index/IndexStoreServiceBean.java` |
| S3 | Bus d'événements interne à la JVM : un événement n'atteint que les listeners de l'instance qui l'émet | `store/.../notification/NotificationServiceBean.java` |
| S4 | Compteurs de métriques dans des `Map` statiques | `store/.../metrics/MetricsServiceBean.java:35` |
| S5 | Identifiant d'instance Consul fixé à `.1` | `store/.../topology/TopologyServiceBean.java:60` |
| S6 | Nom de conteneur et nom de routeur Traefik fixes par store | `manager/.../task/store/CreateDockerStoreTask.java` |
| S7 | Connexions WebSocket et bus de notification du Manager en mémoire : avec deux Managers, une notification peut ne pas atteindre l'utilisateur | `manager/.../api/websocket/EventSocket.java:48` |
| S8 | Événement perdu si la JVM s'arrête entre le commit et la publication | `store/.../notification/NotificationServiceBean.java:64` |
| S9 | `container_name` et adresses IP fixes dans le compose : `--scale` impossible | `docker-compose.yml` |
| S10 | Aucune limite de mémoire ou de processeur sur les conteneurs des stores | `manager/.../task/store/CreateDockerStoreTask.java` |
| S11 | Vérification de chaque jeton par appel à Keycloak (`verify-access-token-with-user-info=true`) : Keycloak est sur le chemin de toutes les requêtes | `application.properties` (store et manager) |

## Sécurité

| # | Constat | Où |
|---|---|---|
| X1 | Mot de passe de la base des stores en dur, identique pour tous | `manager/.../descriptor/DockerStoreDescriptor.java:70` |
| X2 | Secret du client OIDC dans le dépôt | `store/src/main/resources/application.properties:32`, idem manager |
| X3 | `quarkus.tls.trust-all=true` : aucun certificat n'est vérifié | `application.properties` (store et manager) |
| X4 | Clé privée de l'autorité de certification locale dans le dépôt | `provisioning/certs/ca.key` |
| X5 | Le Manager et (en TP) Portainer ont accès au `docker.sock` de l'hôte, donc un contrôle total de la machine | `docker-compose.yml` |

Ces choix sont acceptables pour un projet pédagogique en local. X1 est proposé comme exercice dans l'ouverture du level 4.

## Tests et outillage

| # | Constat |
|---|---|
| T1 | Les tests du store ont besoin d'un PostgreSQL joignable : pas de base de test embarquée, contrairement au Manager (H2). Sans le compose, aucun test ne démarre. |
| T2 | `StatusResourceTest` du store échoue hors compose (Keycloak injoignable, réponse 500). |
| T3 | `StartDockerStoreTaskTest` référence l'image `jerome/store` au lieu de `mbyte/store` (`StartDockerStoreTaskTest.java:64`). |
| T4 | `StartDockerStoreTaskTest` et `CoreServiceCreateStoreTest` exigent l'image du store construite en local. |
| T5 | `postgres:latest` dans le compose : la version change d'une installation à l'autre (`docker-compose.yml:46`). |
| T6 | Le tableau de bord Traefik est activé sans `api.insecure` ni route (`provisioning/traefik.yml:13`) : accessibilité à vérifier. |

## Documentation

| # | Constat |
|---|---|
| D1 | Le README mentionne Dokku, Solr et le domaine `stores.mbyte.fr`, alors que le code utilise Docker, Lucene et `s.mbyte.fr`. |
| D2 | Pas de guide pour lancer le **store** en mode dev (il en existe un pour le Manager et la GUI). La commande du TP 1 est déduite du guide du Manager et n'a pas été exécutée. |
| D3 | La colonne `owner` de la table `node` (changeSet 3) n'est pas utilisée par l'entité : reste probable de la version multi-tenant, à confirmer. |

## Déjà corrigé

- `FileServiceBean.remove()` échouait dans tous les cas (type du comptage, enfants comptés sur le parent, nœud absent non géré). Couvert par `FileServiceTest`.
- `CreateDockerStoreTask` ne reconnaissait pas un conteneur qu'il avait lui-même créé : le redémarrage d'un store arrêté échouait. Couvert par `CreateDockerStoreTaskIdempotenceTest`.
- `IndexStoreServiceWorkerBean` : noms d'événements alignés sur ceux émis (constante non utilisée, sans effet fonctionnel).
- Configuration de test du Manager : clés `manager.store.image` et `manager.store.domain` remises en phase avec `CoreConfig` (aucun test ne démarrait).
