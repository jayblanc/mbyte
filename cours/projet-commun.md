# Projet commun — mByte redondé et multi-machines

**Toute la promotion travaille sur un seul projet.** La note est **globale** : chacun reçoit la note du résultat d'ensemble.

## Objectif

Transformer le déploiement actuel de mByte, qui tient en un seul `docker-compose.yml` sur une seule machine, en une infrastructure où :

- la **partie contrôle** (Traefik, Consul, Keycloak, Manager, la messagerie et leurs bases) est **redondée sur 3 nœuds** ;
- les **stores** tournent dans des **fermes**, isolées du plan de contrôle et hébergées sur **d'autres machines** ;
- le Manager choisit la ferme qui accueille un nouveau store, et un store peut **déménager** d'une ferme à l'autre ;
- **la panne d'un nœud du plan de contrôle ne se voit pas** de l'utilisateur, même en pleine création de store.

## Architecture cible

![Architecture cible du projet commun](schemas/projet-architecture-cible.png)

Schéma interactif : `schemas/projet-architecture-cible.html`.

### Pourquoi 3 nœuds et pas 2

Consul et Patroni (bascule PostgreSQL) décident **à la majorité**. Avec 2 nœuds, la perte d'un seul empêche toute majorité et bloque le système. Avec 3 nœuds, le système survit à la perte d'un nœud.

### Consul, colonne vertébrale du projet

Consul répond à presque toutes les questions du sujet. Utilisez-le plutôt que d'inventer un mécanisme par équipe :

| Question | Réponse attendue avec Consul |
|---|---|
| Où sont les stores, comment les router ? | Chaque store s'enregistre auprès de l'**agent Consul de sa ferme**, avec une adresse que Traefik peut joindre (IP de la ferme et port publié) et des tags `traefik.*`. Traefik lit le catalogue (provider `consulCatalog`) au lieu des labels Docker. |
| Quelles fermes existent, laquelle choisir ? | Chaque ferme s'enregistre comme service `mbyte.farm`, avec en métadonnées son point d'accès Docker, sa capacité et son nombre de stores. Une ferme en panne disparaît d'elle-même du choix. |
| Quel Manager exécute un process ? | Un **verrou Consul** (session et clé KV) par process. Si le Manager qui le tient meurt, sa session expire, le verrou se libère et un autre Manager reprend le process. |
| Où est le primaire PostgreSQL ? | Patroni élit le primaire en s'appuyant sur Consul. |
| Comment le routage suit un store qui déménage ? | Le store s'enregistre depuis sa nouvelle ferme et l'ancienne instance se retire : Traefik suit le catalogue tout seul. |

Topologie Consul : **3 serveurs** dans le plan de contrôle, **un agent client par ferme** qui rejoint les serveurs (`retry_join`). Les stores ne parlent qu'à l'agent de leur ferme.

### Simuler plusieurs machines sur un poste

Une ferme est **un conteneur `docker:dind`** : il a son propre démon Docker, sa propre adresse IP et son agent Consul. Du point de vue de l'architecture, c'est une machine distincte. Tout le projet doit pouvoir tourner sur un seul poste. Le même compose « ferme » doit aussi pouvoir tourner sur une vraie seconde machine, en ne changeant que des variables d'environnement (adresse des serveurs Consul, adresse de Traefik).

Trois répliques sur un même poste ne sont pas de la haute disponibilité réelle : c'est une **simulation de la topologie**. Ce qui compte, c'est le comportement de chaque composant quand un de ses pairs disparaît.

## Les chantiers

Le projet est découpé en cinq chantiers. Une équipe par chantier : c'est vous qui constituez les équipes. Les effectifs indiqués sont pour une promotion de 16.

### A. Socle du plan de contrôle (4 personnes)

- Consul en 3 serveurs.
- PostgreSQL en 1 primaire et 2 réplicas avec Patroni. Les clients (Keycloak, Manager) doivent toujours atteindre le primaire : HAProxy, ou nom DNS Consul du primaire.
- Keycloak en 3 instances qui partagent leurs sessions (cache Infinispan distribué).
- Traefik qui lit Consul (`consulCatalog`) en plus de Docker.
- Un compose « contrôle » qui démarre l'ensemble.

*C'est fini quand* : on arrête n'importe quel conteneur du plan de contrôle et on peut toujours se connecter, et le primaire PostgreSQL bascule seul.

### B. Messagerie (3 personnes)

- ActiveMQ Artemis en paire primaire / secours.
- Réécrire `NotificationServiceBean` du Manager et ses listeners pour publier et consommer en **JMS** au lieu de l'`EventBus` interne à la JVM (`@ConsumeEvent`).
- Un événement ne part qu'**après le commit** de la transaction qui l'a produit, et **ne se perd pas** si la JVM s'arrête entre les deux. Pistes : session JMS transactionnelle, ou table *outbox* relayée.

*C'est fini quand* : un événement produit par un Manager est reçu par tous les Managers, et la bascule d'Artemis vers son secours ne perd aucun événement.

### C. Manager en cluster (3 personnes)

- **WebSockets** : une connexion utilisateur arrive sur un seul Manager (`EventSocket.java`, map en mémoire), mais le process peut tourner sur un autre. Les événements passent donc par un topic JMS que chaque Manager écoute, et chacun pousse vers les connexions qu'il détient.
- **Process** : un seul Manager exécute un process donné (verrou Consul). Au démarrage et quand un verrou se libère, les process non terminés sont repris (le `TODO` de `ProcessEngineBean.init()`).
- **Idempotence** : relancer une tâche déjà commencée ne doit rien casser. Vérifier chaque tâche de `core/runtime/task/`.

*C'est fini quand* : on tue le Manager qui exécute une création de store, un autre la termine, et la GUI affiche la progression jusqu'au bout.

### D. Fermes (4 personnes)

- Le compose « ferme » : `docker:dind`, agent Consul, réseau privé des stores.
- Les **images** : le démon Docker d'une ferme ne voit pas les images construites sur le poste. Il faut un registre d'images (`registry:2`) d'où chaque ferme tire l'image du store et celle de PostgreSQL.
- Le pilotage par le Manager : API Docker de la ferme en TCP+TLS (`DockerClientProducer` gère déjà le TLS). Le Manager ne connaît plus *un* Docker mais la **liste des fermes**, lue dans Consul.
- Le **placement** : une règle pour choisir la ferme d'un nouveau store (la moins chargée, par exemple), à justifier.
- L'enregistrement des stores : l'adresse annoncée est joignable depuis le plan de contrôle, l'identifiant d'instance est unique (aujourd'hui figé à `.1`), le health check est un check HTTP sur `/q/health`. Retirer les labels Traefik et l'adresse `172.25.0.2` codée en dur dans `CreateDockerStoreTask`, et rendre `trusted-proxies` paramétrable côté store.

*C'est fini quand* : on ajoute une ferme sans rien arrêter, les nouveaux stores s'y répartissent et sont joignables par `https://<utilisateur>.s.mbyte.fr`.

### E. Déménagement et intégration (2 personnes)

- **Déménager un store** d'une ferme à l'autre : que faut-il copier (fichiers, base, index) ? Dans quel ordre ? Combien de temps le store est-il indisponible ? Comment le routage bascule-t-il ? À implémenter comme un nouveau process du Manager.
- **Intégration** : faire tourner l'ensemble des chantiers ensemble, tenir le scénario de démonstration et le schéma d'architecture à jour.

*C'est fini quand* : un store déménage pendant la démonstration et l'utilisateur retrouve ses fichiers à la même adresse.

## À fixer en premier : les contrats

Avant tout code, les équipes se mettent d'accord par écrit, dans le dépôt, sur :

- **les messages JMS** : noms des topics et des files, format d'un événement (reprendre les champs de `Event`) ;
- **l'annonce d'un store** dans Consul : nom du service, identifiant d'instance, adresse, port, tags ;
- **l'annonce d'une ferme** : nom du service et métadonnées ;
- **les clés de verrou** des process dans le KV de Consul ;
- **les variables d'environnement** des deux composes.

Un contrat modifié en cours de route est annoncé à toute la promotion.

## Programmation agentique

Le projet se fait **en programmation agentique**. Les agents écrivent vite, mais chacun ne voit qu'une partie du système : la difficulté sera la cohérence entre les chantiers. Mettez les contrats et les commandes de lancement dans un `AGENTS.md` partagé (voir level 2), et faites relire par un humain toute modification d'un contrat.

## Livrables

1. Le code sur une branche du dépôt, intégrée et qui démarre.
2. Un compose « contrôle » et un compose « ferme ».
3. Le schéma d'architecture mis à jour avec ce qui a vraiment été fait.
4. Les contrats (fichier dans le dépôt).
5. Une présentation commune et une **démonstration en direct**, sur ce scénario :
   1. démarrer le plan de contrôle et deux fermes ;
   2. créer plusieurs stores : ils se répartissent sur les deux fermes ;
   3. **tuer le Manager qui exécute une création de store** : un autre la termine et la GUI affiche la fin ;
   4. tuer un Keycloak et le primaire PostgreSQL : on reste connecté, la base bascule ;
   5. ajouter une troisième ferme sans rien arrêter ;
   6. déménager un store vers la nouvelle ferme.

## Évaluation

La note est **commune à toute la promotion**. Elle porte sur :

- le résultat intégré et la démonstration ;
- la justification des choix (placement, verrous, publication après commit, déménagement) ;
- la cohérence entre le schéma, les contrats et le code.

Une brique qui marche seule mais n'est pas intégrée compte peu : l'intégration fait partie du travail de chacun.

## Repères dans le code

| Sujet | Où |
|---|---|
| Bus d'événements du Manager | `manager/.../notification/NotificationServiceBean.java` |
| Connexions WebSocket en mémoire | `manager/.../api/websocket/EventSocket.java:48` |
| Reprise des process absente | `manager/.../process/ProcessEngineBean.java:55` |
| Tâches de création d'un store | `manager/.../core/runtime/task/` |
| Adresse de Traefik en dur, labels Traefik | `manager/.../task/store/CreateDockerStoreTask.java` |
| Client Docker et TLS | `manager/.../core/runtime/docker/DockerClientProducer.java` |
| Enregistrement d'un store dans Consul | `store/.../topology/TopologyServiceBean.java` |
| Proxy de confiance du store | `store/src/main/resources/application.properties` |
| Constats sur le passage à l'échelle | `ISSUES.md`, section « Passage à l'échelle » (S3, S5 à S9, S11) |
