# Architecture d'ensemble

mByte propose un service de stockage de fichiers en ligne. Sa particularité : **un store par utilisateur**. Le Manager fabrique les stores à la demande, comme une petite plateforme d'hébergement.

## Les conteneurs

| Conteneur | Rôle | Défini dans |
|---|---|---|
| Traefik (`mbyte.proxy`) | Reverse proxy, seul point d'entrée HTTP(S). Route selon le nom de domaine. Termine TLS. | `docker-compose.yml` |
| Keycloak (`mbyte.auth`) | Fournisseur d'identité OIDC. | `docker-compose.yml` |
| PostgreSQL (`mbyte.db`) | Bases `keycloak` et `manager`. | `docker-compose.yml` |
| Consul (`mbyte.registry`) | Registre de services : chaque store s'y enregistre. | `docker-compose.yml` |
| Manager (`mbyte.manager`) | Gère les applications (stores) des utilisateurs, pilote Docker. | `docker-compose.yml` |
| GUI (`mbyte.gui`) | Application web. | `docker-compose.yml` |
| Store + sa base PostgreSQL | Un couple par utilisateur. | **Créés par le Manager**, absents du compose |

Tous sont sur le réseau Docker `mbyte.fr` (172.25.0.0/16).

## Les noms

| Nom | Vers |
|---|---|
| `www.mbyte.fr` | GUI |
| `manager.mbyte.fr` | Manager |
| `auth.mbyte.fr` | Keycloak |
| `registry.mbyte.fr` | Consul |
| `<nom>.s.mbyte.fr` | Le store nommé `<nom>` |

Traefik découvre les conteneurs par leurs **labels Docker**. Un store créé à l'instant est routé sans aucune modification de configuration.

## L'authentification

Aucun service ne gère de compte ni de session. La GUI obtient un jeton auprès de Keycloak (flux par code avec PKCE) et le présente au Manager et au store (`Authorization: Bearer`). Un store vérifie en plus que l'utilisateur du jeton est son propriétaire (`store.auth.owner`, annotation `@OnlyOwner`).

## La création d'un store

1. La GUI envoie la commande `START` au Manager.
2. Le Manager enregistre un **process** (liste ordonnée de tâches) en base et répond aussitôt.
3. Chaque tâche est mise en file (JobRunr) **après le commit** et exécutée par un worker : réseau, volumes, conteneur PostgreSQL, conteneur store, démarrage, mise à jour du statut.
4. Les tâches sont **rejouables** : elles vérifient ce qui existe avant de créer.
5. La GUI est prévenue de l'avancement par WebSocket.

Code : `manager/.../core/descriptor`, `manager/.../core/runtime`, `manager/.../process`.

## Ce qui est sans état, ce qui ne l'est pas

| Composant | État | Où |
|---|---|---|
| GUI | Aucun | — |
| Manager | Applications, process, tâches | PostgreSQL |
| Manager | Connexions WebSocket, bus de notification | Mémoire de la JVM |
| Store | Arborescence | PostgreSQL du store |
| Store | Contenu des fichiers, index de recherche | Disque du conteneur (volume) |
| Store | Bus d'événements, compteurs | Mémoire de la JVM |

Un store ne peut pas, aujourd'hui, tourner en plusieurs instances : son contenu, son index et son bus d'événements sont locaux au conteneur.
