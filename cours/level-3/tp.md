# TP 3 — Un nouveau composant dans le store (2h)

**Objectif** : ajouter au store un **journal d'activité** (qui garde la trace de chaque création et suppression), branché uniquement par un listener d'événements.

**Contrainte** : aucune ligne de `FileServiceBean` ne doit être modifiée.

**Problématique à garder en tête** : comment évaluer la scalabilité du store, et comment augmenter sa résilience ?

## Étape 1 — Suivre un dépôt de fichier (25 min)

Store lancé en mode dev avec le débogueur attaché (voir TP 1).

1. Poser un point d'arrêt dans `NodesResource.create`, `FileServiceBean.add`, `NotificationServiceBean.notify`, `NotificationServiceBean.onBeforeEndTransaction` et `LoggerEventListener.onMessage`.
2. Déposer un fichier et noter l'**ordre** dans lequel les points d'arrêt sont atteints.
3. À chaque arrêt, noter le **nom du fil d'exécution** (thread).

Activer l'affichage du SQL (`-Dquarkus.hibernate-orm.log.sql=true`) pour cette étape.

**À noter**
- Combien de requêtes SQL pour afficher un dossier situé à cinq niveaux de profondeur ? Laquelle se répète ?
- Les index `parent` et `parent_name` déclarés sur l'entité `Node` existent-ils dans la base (`\d node` dans `psql`) ? Qui crée le schéma ?
- À quel moment le fichier est-il visible dans la base ? Vérifier avec une requête SQL pendant un arrêt.
- Le listener s'exécute-t-il sur le même fil que la requête HTTP ?
- Combien de listeners reçoivent l'événement ?

## Étape 2 — Le composant journal (60 min)

Créer un paquet `fr.jayblanc.mbyte.store.activity` contenant :

1. **Une entité JPA** `ActivityEntry` : identifiant, date, type d'événement, identifiant du nœud concerné.
2. **Une migration Liquibase** : un nouveau `changeSet` dans `db/changeLog.xml` qui crée la table. Ne pas modifier les `changeSet` existants.
3. **Une interface** `ActivityService` et son bean, avec deux opérations : enregistrer une entrée, lister les dernières entrées.
4. **Un listener** qui reçoit les événements et appelle le service.
5. **Un point d'accès REST** `GET /api/activity` réservé au propriétaire du store (voir l'annotation `@OnlyOwner`).

Indications :

- Le listener accède à la base : relire la slide « Écrire un listener : deux pièges ».
- Il n'y a pas d'utilisateur connecté dans un listener.
- S'inspirer de `IndexStoreListenerBean` pour la forme, de `FileServiceBean` pour l'accès à la base.

## Étape 3 — Le test (20 min)

Écrire un test `ActivityServiceTest` qui vérifie :

1. qu'une création de dossier produit une entrée dans le journal ;
2. qu'une création **annulée** (transaction en rollback) n'en produit pas.

Le listener est asynchrone : le test doit attendre un court instant avant de vérifier. `FileServiceTest` et `NotificationServiceTest` montrent comment démarrer et annuler une transaction dans un test.

Les tests du store ont besoin d'une base. Utiliser celle du compose :

```bash
QUARKUS_DATASOURCE_JDBC_URL=jdbc:postgresql://172.25.0.4:5432/storedev \
STORE_TOPOLOGY_ENABLED=false \
./mvnw -f store test -Dtest=ActivityServiceTest
```

## Étape 4 — Vérification (15 min)

1. `git diff --stat` : `FileServiceBean.java` ne doit pas apparaître.
2. Répondre :
   - Si le journal tombe en erreur, le dépôt de fichier échoue-t-il ? Le vérifier en levant volontairement une exception dans le listener.
   - Si le store redémarre juste après un dépôt, l'entrée de journal peut-elle manquer ? Pourquoi ?
   - Avec deux instances du store sur la même base, le journal serait-il complet ? Et l'index de recherche ?
   - Déposer deux fichiers **en même temps** dans le même dossier (deux commandes `curl` lancées en parallèle, plusieurs fois). Les deux réussissent-ils toujours ? Que vaut le compteur du dossier ? Expliquer avec `@Version`.

## Volet agentique (15 min, en groupe autour d'un poste équipé)

1. Ajouter au dépôt un ADR « Les événements sont publiés après le commit » (modèle dans les slides) et une doc d'architecture d'une page pour le store : la liste des paquets et la règle « un nouveau besoin transverse = un nouveau composant + un listener ».
2. Sur une branche propre, demander à l'agent de réaliser l'étape 2, en lui indiquant de lancer les tests.
3. Comparer avec votre version : a-t-il modifié `FileServiceBean` ? A-t-il pensé au fil d'exécution ? À la migration ?

## Bilan (à rendre)

Le code du composant et son test, plus cinq lignes : qu'auriez-vous dû modifier dans le store si la communication par événements n'existait pas ?
