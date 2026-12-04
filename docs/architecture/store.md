# Architecture du store

Le store est un assemblage de composants. Chaque composant est un paquet de `fr.jayblanc.mbyte.store`, avec une **interface** et son **implémentation** (`...Bean`).

## Les composants

| Paquet | Interface | Rôle | État |
|---|---|---|---|
| `api` | — | Ressources REST (JAX-RS), DTO, filtres, traduction des exceptions | Aucun |
| `auth` | `AuthenticationService` | Qui est connecté, est-ce le propriétaire | Aucun |
| `files` | `FileService` | L'arborescence : nœuds, dossiers, noms | PostgreSQL, table `node` |
| `data` | `DataStore` | Le contenu binaire des fichiers | Disque |
| `notification` | `NotificationService` | Publication des événements | Mémoire |
| `index` | `IndexStoreService` | Indexation plein texte (Lucene) | Disque |
| `search` | `SearchService` | Recherche | Aucun |
| `metrics` | `MetricsService` | Compteurs d'usage | Mémoire |
| `topology` | `TopologyService` | Enregistrement dans Consul | Aucun |

## Dépendances autorisées

```text
api  ──►  files, search, metrics, topology, auth
files ──►  data, notification, auth
search ──►  index, auth
index, <tout nouveau composant>  ◄──  événements (aucune dépendance depuis files)
```

- `api` ne contient aucune règle métier.
- `files` ne connaît **aucun** composant qui réagit à ses événements.
- Un composant ne dépend que des **interfaces** des autres, jamais de leurs `...Bean`.

## Le modèle de données

Un nœud (`Node`) est un dossier (`TREE`) ou un fichier (`BLOB`). L'arbre est stocké en **liste d'adjacence** : chaque nœud porte l'identifiant de son parent, dans un simple champ `String`. Il n'y a pas de relation JPA entre nœuds : c'est `FileService` qui garantit la cohérence.

Le contenu d'un fichier est stocké par `DataStore` sous son empreinte **SHA-256**. Deux fichiers identiques partagent le même contenu.

## Les événements

`FileService` signale ce qui s'est passé :

| Événement | Quand | Source |
|---|---|---|
| `file.create` | Fichier déposé | Identifiant du fichier |
| `file.remove` | Fichier supprimé | Identifiant du fichier |
| `folder.create` | Dossier créé | Identifiant du dossier |
| `folder.remove` | Dossier supprimé | Identifiant du dossier |
| `folder.update` | Contenu d'un dossier modifié | Identifiant du dossier |

Trajet : `notification.notify(type, id)` met l'événement en attente → la transaction est validée → `NotificationServiceBean` le publie sur l'`EventBus` (sujet `notification`) → chaque listener `@ConsumeEvent` le reçoit.

Conséquences à connaître :

- Un listener s'exécute **hors** de la transaction et **hors** de la requête HTTP : pas d'utilisateur connecté.
- Un listener en erreur ne fait pas échouer l'opération d'origine.
- Un événement peut être perdu si la JVM s'arrête entre le commit et la publication : un listener ne doit pas être la seule source de vérité.
- Le bus est interne à la JVM.

## Étendre le store

**Un nouveau besoin transverse = un nouveau composant + un listener.** On n'ajoute pas de code dans `FileServiceBean`.

La procédure détaillée est dans `.claude/skills/ajouter-composant-store/SKILL.md`. En résumé : un paquet, une interface et son bean, éventuellement une entité avec un nouveau `changeSet` Liquibase, un listener `@ConsumeEvent(blocking = true)`, une ressource REST `@OnlyOwner`, un test.

Si le traitement est long ou appelle un service externe, le listener se contente d'**enregistrer une tâche en base** ; un traitement planifié la reprend, de façon rejouable.

Si le besoin n'est **pas** transverse (il doit pouvoir **refuser** une opération, par exemple un quota), il ne passe pas par un événement : en discuter avant de modifier `FileService`.
