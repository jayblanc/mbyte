---
marp: true
theme: default
paginate: true
size: 16:9
lang: fr
title: Architecture à Composants — Level 1
footer: 'Architecture à Composants · Scalabilité et Passage à l''échelle · Level 1'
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

**Level 1 — Présentation, composants, prise en main**

M2 MIAGE · Systèmes d'Information Distribués

---

## Le cours en une phrase

> Comment un logiciel **découpé en composants** et **pensé pour le cloud** peut absorber plus d'utilisateurs sans être réécrit.

Trois objectifs :

- **Programmation par composants** : savoir reconnaître, utiliser et écrire un composant
- **Scalabilité** : savoir dire ce qui empêche une application de grossir
- **Cloud computing** : savoir déployer et faire tourner l'ensemble

---

## Organisation : 4 levels

| Level | Thème | On regarde |
|---|---|---|
| **1** | Présentation, composants, prise en main | Les conteneurs |
| **2** | Infrastructure, passage à l'échelle, Manager | Ce qui relie les conteneurs |
| **3** | L'intérieur du store | Les composants Java |
| **4** | Concevoir une extension qui passe à l'échelle | Une fonctionnalité de bout en bout |

Chaque séance est composée d'une **partie théorique** suivie d'une **mise en situation** sur le logiciel mByte.

On part de l'architecture complète et on descend vers le détail.

---

## Le projet

Ajouter **une fonctionnalité de bout en bout** à mByte.

- **Groupe de 2**, sans IA
- ou **seul, avec IA** (programmation agentique)

Avec IA, un même sujet peut être traité par plusieurs étudiants : on comparera les solutions retenues.

**Attendu**

- Le code, intégré au projet et fonctionnel
- Quelques **diagrammes** pour expliquer les modifications : classes, séquence, composants
- Une **présentation de 5 minutes** suivie d'une **démonstration en direct**

---

<style scoped>section{font-size:22px} table{font-size:19px}</style>

## Sujets de projet (1/2) : étendre mByte

| Sujet | En deux mots |
|---|---|
| **Faire collaborer les stores** | *Chaque store est enregistré dans Consul et peut découvrir les autres* |
| Partage entre stores | Partager un fichier ou un dossier avec le store d'un autre utilisateur |
| Découverte de fichiers | Parcourir les fichiers publics des stores voisins |
| Recherche fédérée | Un moteur de recherche qui butine les fichiers publics de chaque store |
| **Ouvrir mByte à l'existant** | *Accéder à un store avec les outils de tous les jours* |
| Accès WebDAV | Monter son store comme un disque réseau |
| Accès FTP | Déposer et récupérer des fichiers par FTP |
| Partage Microsoft (SMB / CIFS) | Exposer un store comme partage Windows, via une bibliothèque Java |
| API compatible S3 | Utiliser un store depuis les outils S3 |
| Archivage Discord | Conserver les fichiers et les messages d'un salon dans un store |
| Application Android | Consulter et déposer depuis un téléphone |

---

<style scoped>section{font-size:20px} table{font-size:17px} td,th{padding:4px 10px}</style>

## Sujets de projet (2/2) : consolider mByte

| Sujet | En deux mots |
|---|---|
| **Fonctionnalités** | |
| Suppression et mise à jour des fichiers | Aujourd'hui impossibles : les contenus sont partagés entre fichiers identiques |
| Quotas et statistiques | Limiter et mesurer l'usage de chaque store |
| Étiquetage automatique | Classer les fichiers à leur dépôt |
| **Infrastructure et passage à l'échelle** | |
| Stockage objet | Sortir le contenu des fichiers du disque du conteneur |
| Bus d'événements externe | Remplacer le bus interne par un MOM |
| Index de recherche externalisé | Partager l'index entre plusieurs instances |
| Découverte par Consul | Traefik route vers les stores à partir de l'annuaire |
| Base redondante, logs centralisés | Rendre le Manager plus disponible et plus observable |
| **IA** | |
| Recherche augmentée (RAG) | Interroger le contenu d'un store en langage naturel |
| Serveur MCP | Permettre à un agent d'utiliser un store |

Liste indicative. Un sujet libre est possible après validation.

---

<!-- _class: lead -->

# 1. Rappels : comment fonctionne le web

---

## Que se passe-t-il quand on ouvre une adresse ?

`https://www.mbyte.fr/`

1. **Résoudre le nom** : `www.mbyte.fr` → une adresse IP (**DNS**)
2. **Ouvrir une connexion** vers cette adresse (TCP), la **chiffrer** (TLS)
3. **Envoyer une requête** et recevoir une réponse (**HTTP**)
4. Afficher, puis recommencer pour chaque image, script, appel d'API
5. Garder un **canal ouvert** pour que le serveur prévienne le navigateur (**WebSocket**)

Entre le navigateur et l'application, il y a presque toujours un intermédiaire : le **reverse proxy**.

DNS, HTTP, WebSocket, reverse proxy : avec ces quatre briques, on couvre tous les échanges de mByte.

---

## DNS : l'annuaire d'Internet

Les machines se joignent par des **adresses IP**. Les humains retiennent des **noms**.

Le DNS (*Domain Name System*) fait la correspondance. C'est un annuaire :

- **hiérarchique** : un nom se lit de droite à gauche, du plus général au plus précis
- **distribué** : personne ne détient tout, chaque niveau ne connaît que le niveau en dessous
- **délégué** : chaque niveau confie la gestion d'une branche à quelqu'un d'autre

`www.mbyte.fr.` → la racine `.`, puis `fr`, puis `mbyte`, puis `www`

Le point final existe toujours, on ne l'écrit presque jamais.

---

## La hiérarchie des noms

![h:520](../schemas/l1-dns-hierarchie.png)

---

## Qui gère quoi ?

| Acteur | Rôle | Exemple |
|---|---|---|
| **Registre** | Gère une extension et la liste de ses domaines | AFNIC pour `.fr` |
| **Bureau d'enregistrement** (*registrar*) | Vend les noms au public, pour le compte du registre | OVHcloud, Gandi |
| **Titulaire** | Loue un nom, pour une durée | Vous, pour `mbyte.fr` |
| **Hébergeur DNS** | Fait tourner les serveurs qui répondent pour le domaine | Souvent le registrar |

Une **zone** est la portion de l'arbre gérée par une même autorité : `mbyte.fr` et tout ce qu'il y a dessous, sauf ce qui est délégué à quelqu'un d'autre.

Les serveurs qui détiennent une zone **font autorité** sur elle : leur réponse est la référence.

---

## Résoudre un nom

Votre machine ne parcourt pas l'arbre elle-même. Elle interroge un **résolveur** (celui de la box, de l'université, ou un résolveur public), qui fait le chemin :

1. Il demande à un **serveur racine** : « qui gère `fr` ? »
2. Il demande au serveur de **`fr`** : « qui gère `mbyte.fr` ? »
3. Il demande au serveur de **`mbyte.fr`** : « quelle est l'adresse de `www` ? »
4. Il vous renvoie la réponse et la **garde en cache**

Chaque réponse porte une durée de validité, le **TTL** : tant qu'elle n'est pas écoulée, personne ne repose la question.

Conséquence pratique : une modification DNS met du temps à être vue partout.

---

<style scoped>section{font-size:22px} table{font-size:19px} pre{font-size:16px}</style>

## Les enregistrements

Une zone est une liste d'**enregistrements**. Chacun dit : *pour ce nom, voici une information de tel type, valable tant de temps*.

```text
; nom              TTL    type   valeur        (valeurs d'exemple)
www.mbyte.fr.      3600   A      203.0.113.10
drive.mbyte.fr.    3600   CNAME  www.mbyte.fr.
mbyte.fr.          86400  NS     ns1.hebergeur.example.
```

| Type | Associe un nom à |
|---|---|
| `A` / `AAAA` | une adresse IPv4 / IPv6 |
| `CNAME` | un autre nom (un alias) |
| `NS` | les serveurs qui font autorité sur la zone |
| `MX` | les serveurs de courrier |
| `TXT` | du texte libre (preuves de propriété, anti-spam) |

---

## Interroger le DNS : `dig`

```bash
dig www.univ-lorraine.fr              # la réponse complète : question, réponse, TTL, serveur
dig +short A www.univ-lorraine.fr     # seulement l'adresse
dig NS fr.                            # qui fait autorité sur .fr ?
dig +trace www.univ-lorraine.fr       # tout le parcours depuis la racine
dig @1.1.1.1 www.univ-lorraine.fr     # en interrogeant un résolveur précis
```

`+trace` montre exactement les étapes de la slide précédente.

**Piège pour le TP** : `dig` interroge le DNS et **ignore** le fichier `/etc/hosts`. Pour savoir ce que votre machine résout vraiment :

```bash
getent hosts www.mbyte.fr
```

---

## Les entrées joker

Un enregistrement dont le nom commence par `*` répond pour **tous** les noms qui n'ont pas d'entrée plus précise :

```text
*.s.mbyte.fr.      3600   A      203.0.113.10
```

`sheldon.s.mbyte.fr`, `leonard.s.mbyte.fr`, et tout nom à venir, pointent vers la même adresse.

C'est ce qui rend possible l'**usine à stores** : un store créé à l'instant est joignable tout de suite, sans toucher au DNS. C'est ensuite le reverse proxy qui distingue les stores par leur nom.

Même logique pour le certificat TLS de mByte, valable pour `*.mbyte.fr` et `*.s.mbyte.fr`. Un joker ne couvre qu'**un seul niveau**.

---

## Et en local ?

Pas de vrai domaine sur votre poste : on court-circuite le DNS.

<div class="cols">
<div>

**`/etc/hosts`**

```text
127.0.0.1  www.mbyte.fr auth.mbyte.fr
127.0.0.1  manager.mbyte.fr
127.0.0.1  sheldon.s.mbyte.fr
```

Simple. Mais **pas de joker** : une ligne à ajouter pour chaque store créé.

</div>
<div>

**`dnsmasq`**

```text
address=/mbyte.fr/127.0.0.1
```

Un petit serveur DNS local. Une ligne répond pour `mbyte.fr` et **tous** ses sous-domaines.

</div>
</div>

Les deux sont décrits dans le `README.md`. Le second évite bien des surprises en TP.

---

## HTTP : une requête, une réponse

```http
GET /api/nodes/root/children HTTP/1.1
Host: sheldon.s.mbyte.fr
Authorization: Bearer eyJhbGciOi...
Accept: application/json
```

```http
HTTP/1.1 200 OK
Content-Type: application/json

{"values":[...],"size":3,"limit":20,"offset":0}
```

Du texte : une **méthode**, un **chemin**, des **en-têtes**, éventuellement un **corps**. En retour un **code**, des en-têtes, un corps.

L'en-tête `Host` dit **quel site** on veut : c'est lui qui permet d'héberger plusieurs sites sur une même adresse IP.

---

## HTTP : méthodes et codes

<div class="cols">
<div>

| Méthode | Intention |
|---|---|
| `GET` | Lire |
| `POST` | Créer, déclencher |
| `PUT` | Remplacer |
| `DELETE` | Supprimer |

</div>
<div>

| Code | Sens |
|---|---|
| `2xx` | Réussi |
| `3xx` | Aller voir ailleurs |
| `4xx` | Erreur du client |
| `5xx` | Erreur du serveur |

</div>
</div>

On y revient en détail au level 4 avec la conception d'API REST.

---

## HTTP est sans état

Chaque requête est **indépendante** : le serveur ne se souvient de rien entre deux requêtes.

Pour reconnaître un utilisateur, il faut que **chaque requête** transporte de quoi l'identifier :

- un **cookie** de session : le serveur garde la session en mémoire
- un **jeton** : la requête porte elle-même la preuve d'identité

Ce choix aura de grosses conséquences au level 2 : une session en mémoire attache l'utilisateur à **un** serveur.

---

## WebSocket : quand le serveur doit parler le premier

En HTTP, c'est toujours le client qui demande. Pour être prévenu d'un événement, il faudrait **redemander sans cesse**.

**WebSocket** ouvre un canal **bidirectionnel** et **durable** :

1. Le client envoie une requête HTTP avec `Upgrade: websocket`
2. Le serveur accepte : la connexion **reste ouverte**
3. Chacun peut envoyer un message à tout moment

Dans mByte : la GUI ouvre un WebSocket vers le Manager (`/notifications`) pour afficher en direct l'avancement de la création d'un store.

À retenir pour le level 2 : une connexion ouverte est attachée à **une** instance du serveur. C'est un état.

---

## HTTPS : HTTP dans un tunnel chiffré

**TLS** apporte trois garanties :

- **Confidentialité** : personne ne lit l'échange
- **Intégrité** : personne ne le modifie
- **Authenticité** : le serveur prouve qui il est par un **certificat**

Un certificat est signé par une **autorité de certification** que le navigateur connaît déjà.

Dans mByte, les certificats de `provisioning/certs` sont signés par une autorité **locale**, que votre navigateur ne connaît pas : d'où l'avertissement au premier accès.

---

## Proxy et reverse proxy

<div class="cols">
<div>

**Proxy** (direct)

- Placé **côté client**
- Parle au web à la place des clients
- Le serveur ne voit que le proxy
- Usages : filtrage, cache, anonymat

</div>
<div>

**Reverse proxy**

- Placé **côté serveur**
- Reçoit les requêtes à la place des applications
- Le client ne voit que le proxy
- Usages : tout ce qui suit

</div>
</div>

Le client croit parler à l'application. Il parle à un intermédiaire qui **choisit** à qui transmettre.

---

## Ce que fait un reverse proxy

- **Router** : selon le nom de domaine (`Host`) ou le chemin
- **Gérer TLS** : selon trois modes possibles (slide suivante)
- **Répartir la charge** entre plusieurs instances d'une même application
- **Protéger** : un seul point exposé, limitation de débit, filtrage
- **Optimiser** : cache, compression

Produits courants : nginx, HAProxy, Apache httpd, **Traefik**.

Particularité de Traefik : il **découvre** les applications tout seul en interrogeant Docker. C'est ce qui permet à mByte de créer des stores à la volée.

---

<style scoped>section{font-size:22px} table{font-size:19px} pre{font-size:16px}</style>

## Reverse proxy et TLS : trois modes

| Mode | Ce que fait le proxy | Entre proxy et application |
|---|---|---|
| **Terminaison** | Il déchiffre, avec le certificat public | HTTP en clair |
| **Rechiffrement** | Il déchiffre, puis ouvre une **nouvelle** connexion TLS | TLS, avec un certificat interne |
| **Passage direct** (*passthrough*) | Il ne déchiffre **rien** et transmet le flux tel quel | Le TLS d'origine, de bout en bout |

- **Terminaison** : un seul endroit où gérer les certificats. Le réseau interne doit être de confiance.
- **Rechiffrement** : rien ne circule en clair. Deux jeux de certificats, souvent une autorité interne.
- **Passage direct** : le proxy ne voit pas la requête. Il ne route que sur le nom annoncé à l'ouverture de la connexion (**SNI**), ni sur le chemin ni sur les en-têtes. Chaque application porte son certificat.

mByte utilise la **terminaison** : Traefik porte les certificats, les conteneurs parlent HTTP sur le réseau Docker.

---

<!-- _class: lead -->

# 2. Le cloud computing

---

## Avant le cloud

Pour mettre une application en ligne, il fallait :

- **acheter** des serveurs, les installer dans une salle, les câbler
- les dimensionner pour le **pic** de fréquentation, donc payer toute l'année pour une capacité utilisée quelques jours
- attendre des **semaines** entre la décision et la mise en service
- assurer soi-même l'électricité, la climatisation, les pannes de disque

L'infrastructure était un **investissement** et un **métier** à part entière.

---

## Le cloud, une définition

> Un modèle permettant un accès réseau, à la demande, à un ensemble partagé de ressources informatiques configurables, qui peuvent être mises à disposition et libérées rapidement, avec un effort de gestion minimal.
>
> — NIST, *The NIST Definition of Cloud Computing*, 2011

Cinq caractéristiques essentielles :

1. **Libre-service à la demande** : sans intervention humaine du fournisseur
2. **Accès par le réseau**, depuis n'importe quel terminal
3. **Mutualisation** des ressources entre clients
4. **Élasticité** : on augmente et on réduit rapidement
5. **Service mesuré** : on paie ce qu'on consomme

---

## Trois modèles de service

| Couche | Chez soi | IaaS | PaaS | SaaS |
|---|---|---|---|---|
| Application | vous | vous | vous | fournisseur |
| Données | vous | vous | vous | fournisseur |
| Environnement d'exécution | vous | vous | fournisseur | fournisseur |
| Système d'exploitation | vous | vous | fournisseur | fournisseur |
| Virtualisation | vous | fournisseur | fournisseur | fournisseur |
| Serveurs, stockage, réseau | vous | fournisseur | fournisseur | fournisseur |

Plus on monte, moins on gère, et moins on décide.

---

## IaaS, PaaS, SaaS : ce qu'on loue

| | On loue | On apporte | Exemples |
|---|---|---|---|
| **IaaS** | Des machines, du réseau, du stockage | Le système et tout le reste | AWS EC2, OVHcloud, Scaleway |
| **PaaS** | Une plateforme qui exécute du code | Son application | Heroku, Clever Cloud, Dokku |
| **SaaS** | Un logiciel prêt à l'emploi | Ses données | Google Drive, Microsoft 365 |

Le client d'un IaaS est un **administrateur système**. Celui d'un PaaS est un **développeur**. Celui d'un SaaS est un **utilisateur**.

---

<style scoped>section{font-size:22px} table{font-size:19px} pre{font-size:16px}</style>

## Tout devient un service

Le modèle s'est étendu à tout ce qui peut se louer par une API :

| Sigle | Ce qu'on loue |
|---|---|
| **CaaS** | L'exécution de conteneurs |
| **FaaS** | L'exécution d'une fonction, facturée à l'appel (*serverless*) |
| **DBaaS** | Une base de données administrée |
| **STaaS** | Du stockage (objets, blocs, fichiers) |
| **NaaS** | Du réseau : liaisons, VPN, pare-feu |
| **IDaaS** | La gestion des identités et de l'authentification |
| **DaaS** | Un poste de travail distant |
| **UCaaS** | La téléphonie et la visioconférence |

On parle de **XaaS** : *anything as a service*.

---

## La philosophie du cloud

- **Louer un usage** plutôt que posséder un équipement : la dépense suit l'activité
- **Tout se pilote par une API** : l'infrastructure devient du code, versionné et rejouable
- **Des ressources jetables** : on ne répare pas un serveur, on le remplace
- **La panne est normale** : avec des milliers de machines, il y en a toujours une en panne. On conçoit pour.
- **L'échelle est une question de logiciel** : plus de machines ne sert à rien si l'application ne sait pas s'en servir

Ces deux derniers points sont le sujet de ce cours.

---

## Qui héberge ?

| Modèle | Principe |
|---|---|
| **Public** | Infrastructure d'un fournisseur, partagée entre ses clients |
| **Privé** | Infrastructure réservée à une organisation, chez elle ou chez un hébergeur |
| **Hybride** | Les deux, reliés |
| **Communautaire** | Partagée entre organisations ayant les mêmes contraintes |

Deux questions à se poser dans tous les cas :

- **Où sont les données**, et sous quelle législation ?
- **Peut-on repartir** ? Plus on monte dans les services, plus on dépend du fournisseur.

---

## Ce que le cloud demande au logiciel

Une application tire parti du cloud si :

- sa **configuration** vient de l'extérieur (variables d'environnement)
- elle **ne garde rien** d'important en mémoire ou sur son disque
- elle **démarre vite** et s'arrête proprement
- elle écrit ses **logs** sur la sortie standard, sans gérer de fichiers
- ses **dépendances** (base, authentification, stockage) sont des services qu'on lui branche

On retrouve ces points sous le nom de *twelve-factor app*. Ce sont, à peu de chose près, les caractéristiques d'un **composant**.

---

<!-- _class: lead -->

# 3. Le projet mByte

---

## mByte : d'un clone de Google Drive à une usine à stores

**Le projet initial** : un clone de Google Drive. Une application, **plusieurs utilisateurs sur la même instance** (multi-tenant).

**Aujourd'hui** : le **Manager** propose une **usine à stores**. En un clic, un utilisateur obtient son propre espace de fichiers (*one click filestore*), à sa propre adresse :

`https://sheldon.s.mbyte.fr`

Donner à chacun son instance est une forme de **passage à l'échelle** : on y revient au level 2.

mByte **propose un SaaS**. Pour créer des stores à la demande, il se fabrique sa propre plateforme avec **Docker**, pilotée par le Manager.

---

## Architecture macro

![w:1150](../schemas/l1-architecture-macro.png)

---

## Les composants d'infrastructure

- **Traefik** — reverse proxy, unique point d'entrée HTTP(S). Il route selon le **nom de domaine** demandé.
- **Consul** — registre de services. Chaque store s'y enregistre au démarrage.
- **DNS** — tous les noms `*.mbyte.fr` pointent vers `127.0.0.1` (fichier `/etc/hosts` ou dnsmasq).

Un seul port ouvert sur la machine, autant de services qu'on veut derrière.

---

## Les composants externes

On ne les écrit pas, on les **configure** :

- **Keycloak** — fournisseur d'identité. Il implémente **OpenID Connect** : les autres composants lui délèguent l'authentification.
- **PostgreSQL** — base relationnelle. Une instance pour Keycloak et le Manager, **une instance par store**.

---

## Les composants métier

On les écrit, ce sont eux le cœur du cours :

- **Manager** — gère les utilisateurs et leurs stores. Il **crée les conteneurs** des stores en parlant à l'API Docker.
- **Store** — gère les fichiers et dossiers **d'un** utilisateur.
- **GUI** — application web (React) qui parle aux deux.

---

## Le trajet d'une requête

`https://www.mbyte.fr`

1. Le **DNS** résout `www.mbyte.fr` → `127.0.0.1`
2. **Traefik** reçoit la requête sur le port 443 et lit l'en-tête `Host`
3. Il la transmet au conteneur **GUI**
4. La GUI redirige vers **Keycloak** (`auth.mbyte.fr`) pour la connexion
5. Avec son jeton, la GUI appelle le **Manager** (`manager.mbyte.fr`)

À aucun moment le navigateur ne connaît l'adresse d'un conteneur.

---

## Les technologies

<div class="cols">
<div>

**Infrastructure**
- Linux, Docker, Docker Compose
- Traefik, Consul
- Keycloak (OIDC)
- PostgreSQL

</div>
<div>

**Code**
- Java 21, Maven
- **Quarkus** (le runtime)
- **CDI** (les composants)
- JAX-RS (les API REST)
- JPA (la persistance)
- Liquibase (le schéma de base)

</div>
</div>

---

## Quarkus

- Le cadre d'exécution Java de mByte : c'est lui qui **assemble les composants Java** (on ouvre le capot au level 3)
- Assemble les composants **à la compilation** : démarrage rapide, peu de mémoire
- Produit directement une **image Docker**

```bash
mvn clean install -Dquarkus.container-image.build=true -DskipTests
```

- **Mode dev** : rechargement à chaud et port de débogage ouvert

```bash
./mvnw -f store quarkus:dev
```

---

## Le dépôt

```text
mbyte/
├── docker-compose.yml     ← toute l'architecture macro
├── provisioning/          ← config Traefik, certificats, realm Keycloak, init.sql
├── auth/                  ← image Keycloak
├── keycloak-theme/
├── manager/               ← module Maven (Quarkus)
├── store/                 ← module Maven (Quarkus)
└── gui/                   ← application React
```

---

## Conventions de code : un paquet par composant

```text
fr.jayblanc.mbyte.store
├── api            ← points d'accès REST, DTO, filtres
├── auth           ← qui est connecté
├── files          ← arborescence (métadonnées)
├── data           ← contenu des fichiers (blobs)
├── index          ← indexation
├── search         ← recherche
├── metrics        ← compteurs
├── notification   ← événements
└── topology       ← enregistrement dans Consul
```

Dans chaque paquet : une **interface** (`FileService`) et son **implémentation** (`FileServiceBean`).

---

<!-- _class: lead -->

# 4. La programmation orientée composants

---

## Pourquoi des composants ?

Un objet est trop petit pour être **déployé**, **remplacé** ou **vendu** seul.

> Un composant logiciel est une unité de composition dont les **interfaces** sont spécifiées par contrat et dont les **dépendances** de contexte sont explicites. Il peut être **déployé indépendamment** et composé par des tiers.
>
> — Clemens Szyperski, *Component Software*

---

## Les caractéristiques d'un composant

1. **Une interface fournie** : ce qu'il sait faire, sans dire comment
2. **Des dépendances explicites** : ce dont il a besoin pour fonctionner
3. **Une configuration externe** : on le règle sans le recompiler
4. **Un cycle de vie géré par un conteneur** : ce n'est pas vous qui faites `new`
5. **Une unité de déploiement et de remplacement**

Le **conteneur** crée les composants, les relie entre eux et leur fournit les services techniques.

---

## Composant ≠ objet

| | Objet | Composant |
|---|---|---|
| Créé par | `new`, dans le code | Le conteneur |
| Dépendances | Cachées dans le code | Déclarées |
| Configuration | Constantes, constructeurs | Externe |
| Remplaçable | En modifiant l'appelant | Sans toucher l'appelant |
| Services techniques | À coder soi-même | Fournis par le conteneur |

---

## Le même principe à trois échelles

| Échelle | Composant | Conteneur | Vu au |
|---|---|---|---|
| **Infrastructure** | Un conteneur Docker | Docker / Compose | Level 1 et 2 |
| **Application** | Manager, Store | Docker, piloté par le Manager | Level 2 |
| **Code** | Un bean Java (CDI) | Quarkus | Level 3 et 4 |

Le vocabulaire change, les cinq caractéristiques restent.

Aujourd'hui : l'échelle du **conteneur Docker**. La version Java arrive au level 3, quand on ouvrira le store.

---

<!-- _class: lead -->

# 5. Les composants avec Docker

---

## Un service Compose est un composant

Extrait de `docker-compose.yml` :

```yaml
manager:
  image: mbyte/manager:26.2-SNAPSHOT          # unité de déploiement
  depends_on: [db, traefik, keycloak]          # dépendances explicites
  environment:                                 # configuration externe
    - QUARKUS_OIDC_AUTH_SERVER_URL=https://auth.mbyte.fr/realms/mbyte
    - MANAGER_TOPOLOGY_HOST=consul
  labels:                                      # interface fournie
    - "traefik.http.routers.manager.rule=Host(`manager.mbyte.fr`)"
    - "traefik.http.services.manager.loadbalancer.server.port=8080"
  networks:
    mbyte.fr:
      ipv4_address: 172.25.0.6
```

---

## Les cinq caractéristiques, côté Docker

| Caractéristique | Dans Compose |
|---|---|
| Interface fournie | Port exposé, labels Traefik |
| Dépendances explicites | `depends_on`, réseau partagé |
| Configuration externe | `environment`, fichiers montés |
| Cycle de vie géré | `docker compose up / stop / restart` |
| Unité de déploiement | L'image |

`docker-compose.yml` est le **plan d'assemblage** de l'application.

---

## Docker comme moteur de nos stores

Les stores n'apparaissent **pas** dans `docker-compose.yml`.

Quand un utilisateur demande un store, le Manager demande à Docker de créer :

1. un **volume** pour la base, un volume pour les fichiers
2. un conteneur **PostgreSQL** dédié
3. un conteneur **store**, avec ses variables d'environnement et ses labels Traefik

Traefik découvre le nouveau conteneur par ses labels et commence à router `<nom>.s.mbyte.fr`.

Le Manager assemble des composants **pendant que l'application tourne**. On y revient au level 2.

---

## Ce qu'il faut retenir

- Un composant : **interface**, **dépendances déclarées**, **configuration externe**, **cycle de vie géré**, **déploiement indépendant**
- On retrouve ces cinq points dans un service Compose, et on les retrouvera dans le code Java au level 3
- mByte est un **assemblage** : Traefik, Keycloak, PostgreSQL, Consul, Manager, Store, GUI
- Le Manager assemble de nouveaux composants **à l'exécution**

**Level 2** : que se passe-t-il quand on veut plusieurs instances d'un même composant ?

---

<!-- _class: lead -->

# Travaux pratiques 1

Faire tourner mByte en local, puis déboguer un store depuis l'IDE

Voir `tp.md`
