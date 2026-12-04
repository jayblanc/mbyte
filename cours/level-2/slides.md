---
marp: true
theme: default
paginate: true
size: 16:9
lang: fr
title: Architecture à Composants — Level 2
footer: 'Architecture à Composants · Scalabilité et Passage à l''échelle · Level 2'
style: |
  section { font-size: 26px; }
  section.lead h1 { font-size: 54px; }
  section.lead { justify-content: center; }
  h1 { color: #0f4c81; }
  h2 { color: #0f4c81; }
  pre { font-size: 18px; }
  table { font-size: 22px; }
  .cols { display: grid; grid-template-columns: 1fr 1fr; gap: 28px; }
  .small { font-size: 20px; }
  blockquote { border-left: 6px solid #0f4c81; color: #333; }
---

<!-- _class: lead -->
<!-- _paginate: false -->

# Architecture à Composants
## Scalabilité et Passage à l'échelle

**Level 2 — Infrastructure, passage à l'échelle et Manager**

M2 MIAGE · Systèmes d'Information Distribués

---

## Où on en est

**Level 1** : mByte tourne en local, vous savez lire son assemblage et déboguer un store.

**Aujourd'hui** : on reste au niveau des conteneurs, mais on en veut **plusieurs du même**.

> **Problématique** : comment identifier les goulets d'étranglement d'une application au passage à l'échelle ?

---

<!-- _class: lead -->

# 1. Du serveur physique au conteneur

---

## Au départ : un serveur, une application

Une machine physique, un système d'exploitation, une application.

- **Gaspillage** : un serveur utilisé à 10 % coûte autant qu'un serveur utilisé à 90 %
- **Lenteur** : commander, installer, câbler prend des semaines
- **Conflits** : deux applications sur la même machine se disputent les bibliothèques, les ports, la mémoire
- **Fragilité** : la machine tombe, l'application tombe

Toute l'histoire qui suit cherche à **partager une machine sans que les occupants se gênent**.

---

## La virtualisation

Un **hyperviseur** fait croire à plusieurs systèmes d'exploitation qu'ils ont chacun leur machine.

Chaque **machine virtuelle** a son propre noyau, ses pilotes, son système complet.

L'idée date des grands systèmes IBM des années 1960. Elle arrive sur les serveurs x86 à la fin des années 1990 (VMware), puis en libre avec Xen (2003) et KVM (2007).

C'est la virtualisation qui a rendu le cloud possible : louer une machine en quelques secondes suppose qu'elle soit **logicielle**.

---

## Deux types d'hyperviseurs

<div class="cols">
<div>

**Type 1 — natif** (*bare metal*)

L'hyperviseur s'exécute **directement sur le matériel**.

- VMware ESXi, Xen, Hyper-V, KVM
- Performances proches du matériel
- Ce qu'on trouve dans les centres de données

</div>
<div>

**Type 2 — hébergé** (*hosted*)

L'hyperviseur est une **application** d'un système existant.

- VirtualBox, VMware Workstation
- Simple à installer
- Ce qu'on trouve sur un poste de développeur

</div>
</div>

Dans les deux cas, chaque machine virtuelle embarque **un système d'exploitation complet**.

---

## Ce que la virtualisation apporte, ce qu'elle coûte

**Apporte**
- Une isolation forte : chaque VM a son noyau
- La consolidation : dix serveurs logiques sur une machine
- L'instantané, le clonage, le déplacement d'une VM d'une machine à l'autre

**Coûte**
- Un système complet par VM : des **gigaoctets** de disque et de mémoire
- Un démarrage en **dizaines de secondes**
- Autant de systèmes à maintenir et à mettre à jour que de VM

Pour lancer cent petites applications, c'est beaucoup.

---

## Le conteneur : partager le noyau

Un conteneur n'est **pas** une petite machine virtuelle.

C'est un **processus ordinaire** du système hôte, auquel le noyau Linux présente une vue restreinte de la machine.

| | Machine virtuelle | Conteneur |
|---|---|---|
| Isole | Une machine | Un processus |
| Noyau | Un par VM | Celui de l'hôte, partagé |
| Taille | Gigaoctets | Mégaoctets |
| Démarrage | Dizaines de secondes | Moins d'une seconde |
| Isolation | Forte | Plus faible |
| Densité | Dizaines par machine | Centaines par machine |

---

## Les briques du noyau Linux

Docker n'a rien inventé de tout cela : il l'a **assemblé**.

| Brique | Rôle |
|---|---|
| **Namespaces** | Ce que le processus **voit** : ses processus, son réseau, ses fichiers, son nom d'hôte, ses utilisateurs |
| **Cgroups** | Ce que le processus peut **consommer** : processeur, mémoire, entrées-sorties |
| **Système de fichiers en couches** | Des images empilées en lecture seule, plus une couche inscriptible par conteneur |
| **Capacités, seccomp** | Ce que le processus a le **droit** de demander au noyau |

Un conteneur = des namespaces + des cgroups + un système de fichiers en couches.

---

## Une histoire plus longue qu'on ne croit

| Année | Étape |
|---|---|
| 1979 | `chroot` : changer la racine du système de fichiers d'un processus |
| 2000 | Jails de FreeBSD |
| 2002 | Premiers namespaces dans Linux |
| 2004 | Zones de Solaris |
| 2008 | Cgroups dans Linux, puis LXC qui combine le tout |
| **2013** | **Docker** : une image portable et une commande simple |
| 2015 | Standardisation (Open Container Initiative), première version de Kubernetes |

Ce que Docker a apporté, ce n'est pas l'isolation : c'est le **format d'image** et la **facilité d'usage**.

---

## Ce que Docker ajoute

- **L'image** : l'application et tout ce dont elle a besoin, dans un paquet immuable
- **Le `Dockerfile`** : la recette de l'image, versionnée avec le code
- **Les couches** : deux images partagent ce qu'elles ont en commun
- **Le registre** : un dépôt d'images, comme un dépôt de code
- **Une API** : tout se pilote par programme, ce qu'exploitent Traefik, Portainer et notre Manager

« Ça marche sur ma machine » cesse d'être un problème : on livre **la machine**.

Au-dessus, des **orchestrateurs** gèrent des conteneurs sur plusieurs machines : Compose (une machine), Swarm, Kubernetes.

---

## Et dans mByte ?

```bash
docker inspect mbyte.manager          # namespaces, réseau, variables, volumes
docker stats                          # ce que les cgroups mesurent
docker history mbyte/store:26.2-SNAPSHOT   # les couches de l'image
```

- Chaque store est un **processus Java** isolé par des namespaces
- Son réseau virtuel est `mbyte.fr`, partagé avec les autres conteneurs
- Ses données sont dans un **volume**, hors du conteneur, pour survivre à son remplacement
- Rien ne limite aujourd'hui sa mémoire ou son processeur : un store gourmand peut gêner les autres

Dernier point à garder en tête pour la problématique du jour.

---

<!-- _class: lead -->

# 2. Passer à l'échelle

---

## Deux façons de grossir

<div class="cols">
<div>

**Verticale** (*scale up*)

- Une machine plus grosse
- Rien à changer dans le logiciel
- Une limite physique et un prix qui s'envole
- Un seul point de panne

</div>
<div>

**Horizontale** (*scale out*)

- Plus de machines identiques
- Pas de limite théorique
- Résiste à la perte d'une instance
- **Le logiciel doit l'accepter**

</div>
</div>

Tout le cours porte sur la dernière ligne.

---

## mByte a déjà fait un choix de passage à l'échelle

Au départ, le store était **multi-tenant** : une seule instance pour tous, avec un dossier racine par utilisateur.

Aujourd'hui : **une instance par utilisateur**, avec sa base et son volume.

Ce n'est ni du vertical ni tout à fait de l'horizontal : on **découpe par utilisateur**. Chaque morceau est petit, indépendant, et on en ajoute autant qu'il y a d'utilisateurs.

Trace dans le code : le `changeSet` 3 de `db/changeLog.xml` ajoute une colonne `owner` à la table `node`, dont un store mono-utilisateur n'a plus besoin.

---

## Multi-tenant ou une instance par utilisateur

| | Un store pour tous | Un store par utilisateur |
|---|---|---|
| Plus d'utilisateurs | Grossir l'instance, puis la répliquer | Lancer un store de plus |
| Taille de la base | Croît avec tous les utilisateurs | Bornée par un utilisateur |
| Un store en panne | Tout le monde est touché | Un seul utilisateur |
| Isolation des données | Par le code (filtrer sur `owner`) | Par construction |
| Mise à jour | Tout le monde en même temps | Store par store |
| Coût fixe par utilisateur | Presque nul | Une JVM et un PostgreSQL |
| Partage entre utilisateurs | Une requête | Un appel entre stores |

---

## Ce que ce choix règle, et ce qu'il laisse

**Réglé** : la croissance du nombre d'utilisateurs. C'est le cas le plus courant, et il ne demande aucun changement dans le code du store.

**Déplacé** : il faut maintenant *créer, router et retrouver* des centaines de conteneurs. C'est le rôle du Manager, de Traefik et de Consul : la suite de cette séance.

**Pas réglé** :
- un utilisateur qui dépasse ce qu'**une** instance supporte, ou qui exige de la haute disponibilité
- ce qui reste **partagé** par tous : Manager, Keycloak, Traefik, leur base
- le nombre de conteneurs qu'**une machine** peut héberger

Pour ces trois points, il faut pouvoir multiplier un composant. Et là, un obstacle.

---

## Ce qui empêche de multiplier : l'état

Une instance est **sans état** si n'importe quelle autre instance peut traiter la requête suivante à sa place.

| | Sans état | Avec état |
|---|---|---|
| Multiplier | On en lance d'autres | Il faut partager ou répartir l'état |
| Perdre une instance | Sans conséquence | Perte de données ou de sessions |
| Exemples | Une API qui lit tout en base | Une base, un fichier local, un cache mémoire |

Passer à l'échelle, c'est surtout **savoir où vit l'état** et le sortir des composants qu'on veut multiplier.

---

## Où vit l'état dans mByte ?

| Composant | État | Où |
|---|---|---|
| GUI | Aucun | — |
| Manager | Applications, process, tâches | PostgreSQL |
| Manager | Connexions WebSocket, bus d'événements | **Mémoire de la JVM** |
| Keycloak | Comptes, sessions | PostgreSQL |
| Store | Arborescence | PostgreSQL du store |
| Store | Contenu des fichiers, index de recherche | **Disque du conteneur** |
| Store | Bus d'événements, compteurs | **Mémoire de la JVM** |

Les lignes en gras sont celles qui poseront problème.

---

<!-- _class: lead -->

# 3. Ce qui relie les instances

---

## Le reverse proxy comme répartiteur

Traefik lit les **labels** des conteneurs via l'API Docker :

```yaml
labels:
  - "traefik.enable=true"
  - "traefik.http.routers.manager.rule=Host(`manager.mbyte.fr`)"
  - "traefik.http.services.manager.loadbalancer.server.port=8080"
```

Si **plusieurs conteneurs** portent les mêmes labels, Traefik les regroupe dans le même service et répartit les requêtes **à tour de rôle**.

Aucune configuration à modifier : démarrer une instance suffit à la mettre en service.

---

## Plusieurs instances derrière Traefik

![w:1150](../schemas/l2-passage-echelle.png)

---

## Ce qui bloque dans notre compose

```yaml
manager:
  container_name: mbyte.manager      # un nom = un seul conteneur
  networks:
    mbyte.fr:
      ipv4_address: 172.25.0.6       # une adresse = un seul conteneur
```

Ces deux lignes sont pratiques pour développer (level 1) et **interdisent** `--scale`.

Un choix de confort en développement devient une contrainte en production : c'est un schéma classique.

---

## Le registre de services

Avec des adresses fixes, on **sait** où sont les services. Avec des instances qui vont et viennent, il faut un **annuaire**.

- Chaque store s'enregistre dans **Consul** au démarrage
- Il confirme sa présence toutes les 10 secondes
- Sans nouvelles pendant 30 secondes, Consul le considère en panne

```java
// store/.../topology/TopologyServiceBean.java
serviceName = "mbyte.store.".concat(config.service().name());
instanceId = serviceName.concat(".1");
```

Que se passe-t-il avec deux instances du même store ?

---

<!-- _class: lead -->

# 4. Externaliser l'authentification

---

## Le problème : un mot de passe par application

Si chaque application gère ses comptes :

- l'utilisateur a **autant de mots de passe** que d'applications, donc il réutilise le même
- chaque application **stocke des mots de passe**, donc chaque application est une cible
- désactiver un compte suppose de passer **partout**
- chaque équipe **recode** l'inscription, l'oubli de mot de passe, la double authentification

Et pour nous : chaque application garde des **sessions**, donc un état.

---

## Le cas de mByte : une interface, plusieurs API

La GUI est **une seule** application web. Elle appelle le **Manager**, puis **le store de l'utilisateur**, à une autre adresse.

Si chacun gérait ses comptes :

- un compte sur le Manager, **un autre sur chaque store** : où l'utilisateur les crée-t-il ?
- la GUI devrait enchaîner **plusieurs connexions** et garder plusieurs sessions
- un store **créé à l'instant** ne connaît encore personne : il faudrait y recopier le compte de son propriétaire
- les cookies de session ne passent pas d'un domaine à l'autre : `manager.mbyte.fr` et `sheldon.s.mbyte.fr` ne partagent rien

Unifier tout cela dans une application à page unique est un casse-tête. Il faut **une** identité, reconnue par **tous** les services, y compris ceux qui n'existent pas encore.

---

## L'idée : un fournisseur d'identité

On confie l'authentification à un composant spécialisé, le **fournisseur d'identité** (IdP).

- Les applications ne voient **jamais** le mot de passe
- Elles reçoivent une **preuve** signée que l'utilisateur est bien qui il prétend
- L'utilisateur s'authentifie **une fois** et accède à toutes les applications : c'est l'authentification unique (**SSO**, *single sign-on*)

Dans mByte : on se connecte une fois sur Keycloak, puis la GUI appelle le Manager et le store avec **la même preuve**. Un nouveau store n'a rien à apprendre : il lui suffit de faire confiance à Keycloak et de connaître le nom de son propriétaire.

---

## Authentifier, autoriser

Deux questions différentes, souvent confondues :

| | Question | Réponse |
|---|---|---|
| **Authentification** | Qui êtes-vous ? | Une identité |
| **Autorisation** | Qu'avez-vous le droit de faire ? | Des permissions |

Dans mByte :
- Keycloak **authentifie** et indique les **rôles** (`user`, `admin`)
- Chaque service **autorise** : le store vérifie que l'utilisateur connecté est bien son propriétaire (`@OnlyOwner`)

---

## Les standards

| Standard | Date | Ce qu'il fait |
|---|---|---|
| **Kerberos** | années 1980 | SSO sur un réseau d'entreprise, par tickets |
| **SAML 2.0** | 2005 | SSO pour le web, messages XML signés |
| **OAuth 2.0** | 2012 | **Délégation d'accès** : autoriser une application à agir en votre nom |
| **OpenID Connect** | 2014 | Une couche d'**identité** au-dessus d'OAuth 2.0 |

OAuth 2.0 seul ne dit pas **qui** est l'utilisateur, seulement ce que l'application peut faire.

OpenID Connect (OIDC) ajoute le **jeton d'identité**. C'est le standard actuel pour les applications web et mobiles.

Le SSO règle « une seule connexion ». OIDC règle en plus notre cas : un **jeton** que l'interface présente elle-même à **plusieurs API**, sur des domaines différents.

---

<style scoped>section{font-size:22px} table{font-size:19px} pre{font-size:16px}</style>

## Les acteurs d'OIDC

| Rôle | Qui, dans mByte |
|---|---|
| **Utilisateur** | Vous |
| **Client** | La GUI : l'application qui veut vous connecter |
| **Fournisseur d'identité** | Keycloak |
| **Serveur de ressources** | Le Manager et les stores : ils détiennent les données |

Et trois jetons :

- **Jeton d'identité** (*ID token*) : qui est l'utilisateur, pour le client
- **Jeton d'accès** (*access token*) : ce qu'on présente aux API, durée de vie courte
- **Jeton de rafraîchissement** : pour en obtenir un nouveau sans se reconnecter

---

## Le flux de connexion

![h:490](../schemas/l2-oidc-flux.png)

---

## Pourquoi tant d'allers-retours ?

- **La redirection vers Keycloak** : le mot de passe n'est saisi que chez le fournisseur d'identité
- **Le code** : ce qui revient dans l'URL n'est pas le jeton, seulement un code à usage unique
- **PKCE** (`code_challenge` / `code_verifier`) : seul celui qui a lancé la demande peut échanger le code. Indispensable pour une application qui s'exécute dans le navigateur, où rien ne peut rester secret.

```ts
// gui/src/javascript/auth/oidc.ts
export const oidcSettings: UserManagerSettings = {
  authority: requireEnv('VITE_OIDC_AUTHORITY'),
  client_id: requireEnv('VITE_OIDC_CLIENT_ID'),
  response_type: 'code',
  ...
}
```

---

## Le jeton : un JWT

Trois parties encodées, séparées par des points : `en-tête.contenu.signature`

```json
{
  "iss": "https://auth.mbyte.fr/realms/mbyte",
  "sub": "3f2a...",
  "preferred_username": "sheldon",
  "exp": 1764761400,
  "resource_access": { "mbyte": { "roles": ["user"] } }
}
```

<span class="small">Contenu illustratif.</span>

- Le contenu est **lisible** par tout le monde : ne jamais y mettre de secret
- La **signature** garantit qu'il vient bien de Keycloak et n'a pas été modifié
- Il porte sa propre **date d'expiration**

---

## Vérifier un jeton : deux façons

| | Vérification locale | Appel au fournisseur |
|---|---|---|
| Comment | Signature + expiration, avec la clé publique | Une requête à Keycloak par vérification |
| Coût | Aucun appel réseau | Un appel réseau à chaque fois |
| Jeton révoqué | Accepté jusqu'à expiration | Refusé tout de suite |
| Si Keycloak tombe | Les API continuent | Les API s'arrêtent |

C'est un arbitrage entre **sécurité** et **passage à l'échelle**, pas une question technique.

La vérification locale est ce qui rend les services **sans état** : n'importe quelle instance peut vérifier n'importe quel jeton, sans rien partager.

---

## Ce que cela change pour le passage à l'échelle

Sans fournisseur d'identité, chaque service garderait des **sessions** en mémoire : un état de plus, attaché à une instance.

Avec OIDC :

- le navigateur présente son jeton à **chaque** requête
- Manager et Store le **vérifient**, sans rien mémoriser
- n'importe quelle instance peut traiter n'importe quelle requête

L'authentification est devenue un **composant externe**, comme la base de données.

---

## OIDC dans la configuration de mByte

```properties
# manager et store : application.properties
quarkus.oidc.auth-server-url=https://auth.mbyte.fr/realms/mbyte
quarkus.oidc.application-type=service
quarkus.oidc.token.principal-claim=preferred_username
quarkus.oidc.roles.role-claim-path=resource_access/mbyte/roles
quarkus.oidc.token.verify-access-token-with-user-info=true
```

La dernière ligne choisit la colonne de droite du tableau précédent : un appel à Keycloak **à chaque vérification**.

Keycloak se retrouve sur le chemin de **toutes** les requêtes. À garder en tête pour la problématique du jour.

---

<!-- _class: lead -->

# 5. Le Manager

---

## Le Manager : notre PaaS maison

Il fait pour les stores ce que `docker compose` fait pour le reste : **assembler des composants**, mais à la demande.

Trois notions dans le code (`manager/.../core`) :

- **`ApplicationDescriptor`** : ce qu'il faut pour faire tourner un type d'application
- **`ApplicationCommand`** : ce qu'on peut lui demander (START, STOP)
- **`Task`** : une étape élémentaire (créer un volume, démarrer un conteneur)

Une commande produit un **process** : une liste ordonnée de tâches.

---

## Le descripteur : la configuration du composant

```java
// manager/.../core/descriptor/DockerStoreDescriptor.java
env.addEntry(EnvKey.STORE_NAME.name(), name);
env.addEntry(EnvKey.STORE_OWNER.name(), owner);
env.addEntry(EnvKey.STORE_IMAGE_NAME.name(), config.store().image() + ":" + config.store().version());
env.addEntry(EnvKey.STORE_NETWORK_NAME.name(), realm);
env.addEntry(EnvKey.STORE_DB_CONTAINER_NAME.name(), realm + "." + name + ".db");
env.addEntry(EnvKey.STORE_CONTAINER_NAME.name(), realm + "." + name + ".store");
env.addEntry(EnvKey.STORE_FQDN.name(), name + "." + config.store().domain());
```

On retrouve les caractéristiques du level 1 : image, dépendances, configuration, nom public.

---

## La commande START : un process en 8 tâches

```java
// manager/.../core/runtime/command/StartDockerStoreCommand.java
return ProcessDefinition.builder()
        .withAppId(env.getApp())
        .addTask(CreateDockerNetworkTask.TASK_NAME, ...)
        .addTask(CreateDockerVolumeTask.TASK_NAME, ...)   // volume de la base
        .addTask(CreateDockerVolumeTask.TASK_NAME, ...)   // volume des fichiers
        .addTask(CreateDockerPgSQLTask.TASK_NAME, ...)
        .addTask(CreateDockerStoreTask.TASK_NAME)
        .addTask(StartDockerContainerTask.TASK_NAME, ...) // base
        .addTask(StartDockerContainerTask.TASK_NAME, ...) // store
        .addTask(UpdateAppStatusTask.TASK_NAME, ...)
        .build();
```

---

## Création d'un store

![h:520](../schemas/l2-creation-store.png)

---

## Pourquoi ce découpage en tâches ?

Créer un store prend plusieurs secondes et peut échouer à chaque étape.

- La requête HTTP **rend la main tout de suite** : l'utilisateur n'attend pas
- Chaque tâche est **enregistrée en base** avant d'être exécutée
- Les tâches sont dans une **file partagée** (JobRunr) : n'importe quelle instance du Manager peut les prendre
- Une tâche est **rejouable** : elle vérifie ce qui existe déjà avant de créer

```java
// CreateDockerStoreTask : si le conteneur existe déjà et correspond, la tâche réussit
this.complete(String.format("Store container already exists for name: '%s' ...", containerName));
```

---

## Mettre en file après le commit

```java
// manager/.../process/task/TaskEventListener.java
public void onTaskScheduled(@Observes(during = TransactionPhase.AFTER_SUCCESS) TaskEvent event) {
    JobId jobId = jobScheduler.enqueue(event.getTaskRequest());
    engine.assignTask(...);
}
```

La tâche n'est mise en file **que si** l'état du process a bien été enregistré.

Sinon un worker pourrait exécuter une tâche dont le process n'existe pas encore en base.

On retrouvera exactement ce principe dans le store au level 3.

---

## Ce que le Manager ne partage pas

```java
// manager/.../api/websocket/EventSocket.java
private final Map<String, String> ownerConnections = new ConcurrentHashMap<>();

@ConsumeEvent(value = NotificationService.NOTIFICATION_TOPIC, blocking = true)
public void onMessage(Event event) { ... }
```

- Les connexions WebSocket sont dans une **table en mémoire**
- Les notifications circulent sur un **bus interne à la JVM**

Avec deux Managers : la tâche s'exécute sur l'instance B, l'utilisateur est connecté à l'instance A. Reçoit-il la notification ?

---

## Et la base de données ?

PostgreSQL reste **en un seul exemplaire** : c'est lui qui porte l'état de tout le monde.

Deux réponses classiques :

- **Réplication** : un primaire qui écrit, des réplicas qui suivent. On gagne en lecture et en disponibilité (bascule si le primaire tombe).
- **Partitionnement** : répartir les données sur plusieurs bases.

mByte fait déjà du partitionnement **par construction** (vu en début de séance) : une base par store. Seules les bases du Manager et de Keycloak sont partagées.

La réplication est proposée en sujet de projet.

---

<style scoped>section { font-size: 21px; }</style>

## Combien de connexions pour un serveur ?

Idée reçue : « pas plus de 65 535 connexions par serveur, puisqu'il n'y a que 65 535 ports ».

Une connexion TCP est identifiée par **quatre** valeurs :

`(IP du client, port du client, IP du serveur, port du serveur)`

- Le serveur écoute sur **un seul port** et le garde pour toutes ses connexions. Chaque connexion acceptée reçoit un nouveau *descripteur de fichier*, pas un nouveau port.
- C'est le **client** qui consomme un port par connexion. La limite s'applique donc à *un client vers un serveur*.
- Une **WebSocket** ne change rien : la requête `Upgrade` transforme la connexion HTTP **déjà ouverte**, sur le même port.

Les vraies limites : les descripteurs de fichiers (`ulimit -n`) et la mémoire par connexion. Des centaines de milliers de connexions sont courantes.

**Mais** derrière un reverse proxy, le serveur n'a qu'**un seul client** : le proxy. Entre Traefik et *un* Manager, la limite revient, et plus bas encore : environ 28 000 ports éphémères par défaut sous Linux.

---

<style scoped>table { font-size: 21px; }</style>

## Les vraies limites d'un hôte

Combien de stores sur **une** machine ? Ce qui cède, dans l'ordre :

| Limite | Pourquoi | Ordre de grandeur |
|---|---|---|
| **Mémoire** | Chaque store : une JVM et un PostgreSQL | Quelques centaines de stores |
| **Réseau bridge** | Un bridge Linux accepte 1 023 conteneurs | Environ 500 stores (2 conteneurs chacun) |
| **Plan d'adressage** | `172.25.0.0/16` : 65 534 adresses | Environ 32 000 stores |
| **Proxy → Manager** | Ports éphémères de Traefik vers un Manager | Environ 28 000 utilisateurs connectés |

- Les WebSockets du Manager suivent les **utilisateurs connectés**, pas les stores.
- La première limite est la plus banale : la mémoire. Elle se mesure (`docker stats`), elle ne se devine pas.

Un hôte unique plafonne à quelques centaines de stores. Au-delà : **plusieurs hôtes**, donc un Manager qui choisit *où* placer un store. C'est le travail d'un orchestrateur.

---

## Une cible sur plusieurs hôtes

![w:1150](../schemas/l2-architecture-cible.png)

---

<style scoped>section { font-size: 21px; } table { font-size: 19px; }</style>

## Lire cette cible

**Deux familles de machines**, qui ne grossissent pas pour la même raison :

| | Plan de contrôle | Ferme de *store-nodes* |
|---|---|---|
| Contient | Traefik, GUI, Manager, Keycloak, Consul, PostgreSQL | Les stores et leurs bases |
| Combien | **3 nœuds**, identiques | Autant que nécessaire |
| On en ajoute pour | Tolérer une panne | Héberger plus de stores |

**Pourquoi trois nœuds et pas deux ?** Consul, comme l'élection du primaire PostgreSQL, décide à la **majorité**. À deux, un nœud perdu et il n'y a plus de majorité : tout s'arrête. À trois, on en perd un sans interruption.

**Et les stores ?** Une seule instance par store, mais ses données sont **hors du nœud** (stockage répliqué). Si le nœud tombe, rien n'est perdu et le Manager relance le store ailleurs : quelques minutes d'arrêt, pour les seuls utilisateurs de ce nœud.

**Ce que mByte ne sait pas encore faire** : piloter un Docker distant, choisir un nœud, router par Consul, sortir les fichiers du conteneur. Autant de sujets de projet, et le métier de Kubernetes ou de Nomad.

---

## Chercher un goulet d'étranglement

Une méthode, pas une recette :

1. **Suivre une requête** de bout en bout et lister chaque composant traversé
2. Pour chacun : peut-on en lancer **deux** ? Sinon, pourquoi ?
3. Pour chacun : que se passe-t-il s'il **tombe** ?
4. **Mesurer** avant de conclure : le goulet n'est pas toujours où on croit

Ce qu'on trouve en général : une base unique, un état en mémoire, un appel synchrone à un service lent, un verrou.

---

## Volet agentique : donner la carte du projet

Un agent de code qui arrive dans le dépôt ne sait ni construire, ni lancer, ni où sont les choses. Il devine, et il se trompe.

Un fichier `AGENTS.md` à la racine lui donne le minimum :

```markdown
# mByte
Clone de Google Drive, un store par utilisateur. Voir docker-compose.yml.

## Construire et lancer
- Tout construire : `mvn clean install -Dquarkus.container-image.build=true -DskipTests`
- Lancer : `docker compose up --build`

## Carte
- manager/ : crée les conteneurs des stores (API Docker)
- store/   : fichiers et dossiers d'un utilisateur
- provisioning/ : config Traefik, certificats, realm Keycloak
```

---

## Volet agentique : ce qui va dedans

| À mettre | À ne pas mettre |
|---|---|
| Les commandes exactes | Ce que le code dit déjà |
| La carte des dossiers | Un tutoriel sur Docker |
| Les pièges connus | Des règles vagues (« écris du bon code ») |
| Ce qu'il ne faut pas toucher | L'historique du projet |

Court, exact, tenu à jour. Un fichier faux est pire qu'un fichier absent.

---

## Ce qu'il faut retenir

- Un conteneur est un **processus isolé** qui partage le noyau : léger, rapide, donc multipliable
- Un store par utilisateur est **déjà** un passage à l'échelle : il règle le nombre d'utilisateurs, pas la taille d'un store
- Multiplier un composant suppose qu'il soit **sans état**, ou que son état soit **partagé**
- Le reverse proxy et le registre de services **cachent** le nombre d'instances
- OIDC sort l'authentification des services : un jeton signé remplace la session
- Le Manager enregistre son travail en base et le découpe en **tâches rejouables**
- Il reste de l'état en mémoire : WebSocket et bus d'événements

**Level 3** : on ouvre le store, où l'état local est partout.

---

<!-- _class: lead -->

# Travaux pratiques 2

Lancer plusieurs instances, observer, casser

Voir `tp.md`
