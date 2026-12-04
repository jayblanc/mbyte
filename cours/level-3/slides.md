---
marp: true
theme: default
paginate: true
size: 16:9
lang: fr
title: Architecture à Composants — Level 3
footer: 'Architecture à Composants · Scalabilité et Passage à l''échelle · Level 3'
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
  .alert { color: #c0392b; font-weight: bold; }
---

<!-- _class: lead -->
<!-- _paginate: false -->

# Architecture à Composants
## Scalabilité et Passage à l'échelle

**Level 3 — L'intérieur du store**

M2 MIAGE · Systèmes d'Information Distribués

---

## Où on en est

**Level 1 et 2** : les conteneurs, ce qui les relie, ce qui empêche de les multiplier.

**Aujourd'hui** : on ouvre un conteneur. Le store est un **assemblage de composants** Java qui stocke des données. On regarde comment il les persiste, ce qui arrive quand plusieurs requêtes se croisent, et ce qu'il devient quand quelque chose tombe.

> **Problématique** : comment évaluer la scalabilité du store, et comment augmenter sa résilience ?

---

<!-- _class: lead -->

# 1. Les composants, en Java cette fois

---

<style scoped>section{font-size:23px} table{font-size:20px}</style>

## Rappel : les cinq caractéristiques d'un composant

Au level 1, on les a lues dans `docker-compose.yml`. On les cherche maintenant dans le code Java.

| Caractéristique | Dans Compose (level 1) | En Java |
|---|---|---|
| Interface fournie | Port exposé, labels Traefik | Une `interface` Java |
| Dépendances explicites | `depends_on`, réseau | `@Inject` |
| Configuration externe | `environment` | `application.properties`, variables d'environnement |
| Cycle de vie géré | `docker compose up / stop` | Le conteneur CDI crée et détruit les objets |
| Unité de déploiement | L'image | Le bean, remplaçable derrière son interface |

Même idée, autre échelle. Le conteneur n'est plus Docker : c'est **Quarkus**, avec **CDI** (*Contexts and Dependency Injection*), la spécification Jakarta EE des composants.

---

## Sans conteneur : tout à la main

```java
public class FileService {

    private final DataStore datastore;
    private final EntityManager em;

    public FileService() {
        // Qui choisit l'implémentation ? Qui lit la configuration ?
        this.datastore = new DataStoreBean(System.getenv("STORE_DATA_HOME"));
        // Qui ouvre et ferme la connexion ? Qui gère la transaction ?
        this.em = Persistence.createEntityManagerFactory("store").createEntityManager();
    }
}
```

<span class="small">Exemple illustratif, ce code n'est pas dans mByte.</span>

Le service connaît l'implémentation de ses dépendances, leur configuration et leur cycle de vie. Impossible à remplacer ou à tester isolément.

---

## Avec CDI : on déclare, le conteneur assemble

Extrait de `store/.../files/FileServiceBean.java` :

```java
@ApplicationScoped
public class FileServiceBean implements FileService {

    @Inject DataStore datastore;
    @Inject NotificationService notification;
    @Inject AuthenticationService auth;
    @Inject EntityManager em;

    @Override
    @Transactional(Transactional.TxType.REQUIRED)
    public String add(String parent, String name) throws ... {
        ...
    }
}
```

Aucun `new`. Le service ne connaît que des **interfaces**.

---

## Lire les annotations

| Annotation | Ce qu'elle déclare |
|---|---|
| `implements FileService` | L'interface fournie |
| `@Inject DataStore` | Une dépendance, par son interface |
| `@ApplicationScoped` | Le cycle de vie : une instance pour toute l'application |
| `@Transactional` | Un service technique demandé au conteneur |

On approfondit au level 4 : portées, choix de l'implémentation, intercepteurs.

---

## La configuration reste dehors

```java
@ConfigMapping(prefix = "store.data")
public interface DataStoreConfig {
    String home();
}
```

```properties
# application.properties
store.root=${HOME}/.mbyte
store.data.home=${store.root}/data
```

La même valeur peut venir d'une **variable d'environnement** : `STORE_ROOT=/home/jboss`.

C'est par là que le composant Docker configure le composant Java.

---

<style scoped>section{font-size:23px} pre{font-size:16px}</style>

## Avant CDI : les EJB

Les **EJB** (*Enterprise JavaBeans*, 1998) sont le premier modèle de composants Java côté serveur. L'idée est déjà là : on écrit le métier, le **conteneur** fournit le reste.

```java
@Stateless
public class FileServiceBean implements FileService {
    @PersistenceContext EntityManager em;
    @EJB DataStore datastore;

    public String add(String parent, String name) { ... }   // transactionnel par défaut
}
```

<span class="small">Exemple illustratif, mByte n'utilise pas d'EJB.</span>

- Transactions, sécurité, réserve d'instances, appels à distance : **fournis par le conteneur**
- Trois sortes de composants : sans état, avec état, singleton. Plus les *message-driven beans*, à l'écoute d'une file (level 4)
- Lourds jusqu'en 2006, puis simplifiés par les annotations (EJB 3)

---

<style scoped>section{font-size:23px} table{font-size:19px}</style>

## Des EJB à CDI

CDI (2009) reprend l'idée en plus **léger** et plus **général** : n'importe quelle classe peut devenir un composant, et les services s'ajoutent un par un.

| EJB | Équivalent dans mByte (CDI et Quarkus) |
|---|---|
| `@Stateless` | `@ApplicationScoped` |
| `@Singleton` + `@Startup` | `@Singleton` + `@Startup` |
| `@EJB` | `@Inject` |
| Transaction par défaut | `@Transactional` |
| `@Schedule` | `@Scheduled` |
| *Message-driven bean* | `@ConsumeEvent` |

Les EJB existent toujours dans Jakarta EE et dans beaucoup d'applications en production. Quarkus ne les prend pas en charge : il a fait le choix de CDI seul.

Le suffixe `...Bean` des classes de mByte vient de cette histoire.

---

<style scoped>section{font-size:23px} pre{font-size:16px}</style>

## Une autre voie : OSGi

**OSGi** répond à une question que CDI ne pose pas : comment **installer, mettre à jour et retirer** un composant **sans arrêter la JVM** ?

- Le composant est un **bundle** : une archive JAR avec un manifeste
- Le manifeste déclare ce que le bundle **exporte** et ce qu'il **importe**, avec des **versions**
- Chaque bundle a un **cycle de vie** : installé, démarré, arrêté, mis à jour, à chaud
- Les bundles se trouvent par un **registre de services** interne à la JVM

```text
Bundle-SymbolicName: fr.jayblanc.mbyte.store.tags
Bundle-Version: 1.2.0
Export-Package: fr.jayblanc.mbyte.store.tags.api;version="1.2"
Import-Package: fr.jayblanc.mbyte.store.files;version="[1.0,2.0)"
```

<span class="small">Exemple illustratif, mByte n'utilise pas OSGi.</span>

On le trouve dans Eclipse, Apache Karaf, et de nombreux produits à **extensions** (modules, plugins).

---

## Trois modèles, les mêmes cinq caractéristiques

| Caractéristique | CDI | EJB | OSGi |
|---|---|---|---|
| Interface fournie | Interface Java | Interface Java | Paquets exportés, services |
| Dépendances explicites | `@Inject` | `@EJB`, `@Inject` | Paquets importés, **versionnés** |
| Configuration externe | Propriétés | Descripteurs, JNDI | Service de configuration |
| Cycle de vie géré | Portées | Par le serveur | **À chaud**, bundle par bundle |
| Unité de déploiement | L'application entière | L'application entière | **Le bundle** |

La dernière ligne fait la différence : avec CDI, on remplace un composant en **relivrant l'application**. Avec OSGi, on remplace **le composant**.

mByte obtient cette indépendance à une autre échelle : celle du **conteneur Docker**.

---

## Les composants du store

![h:510](../schemas/l3-store-composants.png)

---

## Un composant = une interface + un bean

```java
// store/.../data/DataStore.java
public interface DataStore {
    String put(InputStream is) throws DataStoreException;
    InputStream get(String key) throws DataStoreException, DataNotFoundException;
    long size(String key) throws DataStoreException, DataNotFoundException;
    String extract(String key, String name, String type) throws ...;
    void delete(String key) throws DataStoreException;
}
```

```java
// store/.../data/DataStoreBean.java
@Singleton
public class DataStoreBean implements DataStore { ... }
```

`FileServiceBean` ne connaît que `DataStore`. Remplacer le disque local par un stockage objet, c'est écrire **un autre bean**.

---

## Métadonnées et contenu sont séparés

| | `FileService` | `DataStore` |
|---|---|---|
| Gère | L'arborescence : noms, dossiers, tailles | Le contenu binaire |
| Stocke dans | PostgreSQL (table `node`) | Le disque |
| Identifie par | Un UUID | L'empreinte **SHA-256** du contenu |

Deux fichiers identiques ne sont stockés **qu'une fois**.

Conséquence : on ne peut pas supprimer un contenu sans vérifier que personne d'autre ne l'utilise. `DataStoreBean.delete()` n'est d'ailleurs pas implémenté.

---

<style scoped>section{font-size:22px} table{font-size:19px} pre{font-size:16px}</style>

## Le composant est une boîte noire

```java
// store/.../files/FileService.java
public interface FileService {
    List<Node> list(String id) throws NodeNotFoundException;
    Node get(String id) throws NodeNotFoundException;
    InputStream getContent(String id) throws NodeNotFoundException, NodeTypeException, ...;
    String add(String parent, String name) throws NodeAlreadyExistsException, ...;
    String add(String parent, String name, InputStream content) throws ...;
    void remove(String parent, String name) throws NodeNotEmptyException, ...;
}
```

Tout ce qu'on peut faire avec des fichiers tient dans cette interface. **Comment** c'est fait reste caché : la base, le disque, les transactions, les événements.

Rien dans cette interface ne parle de HTTP, de JSON ou de réseau. C'est du **Java pur** : des paramètres simples, des exceptions **métier**.

C'est ce qui va permettre de la brancher sur n'importe quel protocole.

---

## Un composant, plusieurs protocoles

![h:510](../schemas/l3-boite-noire.png)

---

<style scoped>section{font-size:22px} table{font-size:19px} pre{font-size:16px}</style>

## Brancher un protocole, c'est écrire un adaptateur

```java
// store/.../api/resources/NodesResource.java
@Path("nodes")
public class NodesResource {

    @Inject FileService service;

    @GET
    @Path("{id}")
    @Produces({MediaType.APPLICATION_JSON})
    public Node get(@PathParam("id") final String id) throws NodeNotFoundException {
        return service.get(id);
    }
}
```

L'adaptateur fait trois choses, et rien d'autre :

1. **Traduire la demande** : une URL et un verbe HTTP deviennent un appel de méthode
2. **Appeler** le composant
3. **Traduire la réponse** : un objet devient du JSON, une exception devient un code HTTP

Aucune règle métier ici. On « recâble » l'interface du composant sur un protocole.

---

## Le même composant en SOAP

```java
@WebService
public class FileServiceEndpoint {

    @Inject FileService service;

    @WebMethod
    public Node getNode(@WebParam(name = "id") String id) throws NodeNotFoundException {
        return service.get(id);
    }
}
```

<span class="small">Exemple illustratif (JAX-WS), ce code n'est pas dans mByte.</span>

Même service, même appel. Seule la **traduction** change : du XML dans une enveloppe SOAP, un contrat décrit en WSDL, une exception convertie en *fault*.

`FileServiceBean` n'a pas bougé d'une ligne. Les deux adaptateurs peuvent même coexister dans la même application.

---

<style scoped>section{font-size:22px} table{font-size:19px} pre{font-size:16px}</style>

## Un adaptateur par besoin d'intégration

| Protocole | En Java | Pour qui |
|---|---|---|
| HTTP / REST | JAX-RS | Applications web et mobiles, autres services |
| HTTP / SOAP | JAX-WS | Systèmes d'entreprise, contrats stricts |
| RMI | Interface distante, EJB `@Remote` | Autre application Java |
| FTP, WebDAV, SMB | Serveur embarqué, bibliothèque dédiée | Explorateur de fichiers, outils existants |
| S3 | API REST à la forme imposée | Outils de sauvegarde et de stockage |
| Messages | JMS, `@ConsumeEvent` | Traitements asynchrones (level 4) |
| MCP | Serveur d'outils | Agents |

On ne choisit pas un protocole par goût : on prend celui que **parle déjà** ce qu'on veut intégrer.

Plusieurs sujets de projet sont exactement cela : **un nouvel adaptateur** sur `FileService`.

---

<style scoped>section{font-size:22px} table{font-size:19px} pre{font-size:16px}</style>

## Ce qui ne doit pas traverser la frontière

Pour que le recâblage reste possible, l'interface du composant ne doit rien savoir du protocole :

- **Pas de types du protocole** dans l'interface : ni `Response`, ni requête HTTP, ni en-têtes
- **Des exceptions métier** (`NodeNotFoundException`), que chaque adaptateur traduit à sa façon : `404`, *fault* SOAP, code d'erreur FTP
- **Un format exposé choisi** : l'objet métier peut être renvoyé tel quel tant qu'il convient. Si le protocole demande un champ de plus, ou si une propriété doit rester interne, on intercale un objet d'échange (**DTO**)
- **Des opérations à gros grain** : un appel distant coûte cher, on évite d'en enchaîner dix pour une action

Dans mByte : `GET /api/nodes/{id}` renvoie directement `Node`, la liste des enfants passe par un `NodeDto`, la création par un `NodeCreateDto`. Dans chaque cas, qu'est-ce qui a justifié, ou non, une classe de plus ?

---

<style scoped>section{font-size:22px} table{font-size:19px}</style>

## Cette approche a un nom : l'architecture hexagonale

Décrite par Alistair Cockburn en 2005 sous le nom **ports et adaptateurs**.

- Au centre, le **métier**, qui ne dépend d'aucune technologie
- Autour, des **ports** : les interfaces par lesquelles le métier communique
- À l'extérieur, des **adaptateurs** : un par technologie, branché sur un port

| | Rôle | Dans mByte |
|---|---|---|
| **Port entrant** | Ce que le métier offre | `FileService` |
| **Adaptateur entrant** | Appelle le métier depuis un protocole | `NodesResource` (REST) |
| **Port sortant** | Ce dont le métier a besoin | `DataStore`, `NotificationService` |
| **Adaptateur sortant** | Réalise ce besoin avec une technologie | `DataStoreBean` (disque local) |

L'hexagone suggère seulement qu'il y a **plusieurs côtés**, donc plusieurs branchements possibles. Des deux côtés, la même idée : l'**interface** appartient au métier, l'**implémentation** est remplaçable.

---

## Du composant au microservice

Jusqu'ici, les composants du store vivent dans **la même JVM** et s'appellent en Java.

Si l'on donne à **un** composant son propre processus et sa propre interface réseau :

**1 composant → 1 serveur HTTP → 1 interface REST (ou SOAP)**

on obtient un **microservice**.

Ce n'est pas une autre façon de concevoir : c'est le même composant, avec la même interface, dont l'adaptateur est devenu la **seule** porte d'entrée, et qui se déploie seul.

Côté appelant, rien ne change non plus : on écrit un autre bean derrière la même interface, qui appelle le réseau au lieu d'appeler la méthode.

---

<style scoped>section{font-size:22px} table{font-size:19px} pre{font-size:16px}</style>

## Ce que ça apporte, ce que ça coûte

| | Composants dans une JVM | Un microservice par composant |
|---|---|---|
| Appel entre composants | Appel de méthode, immédiat | Appel réseau : lent, peut échouer |
| Transaction | Une seule, englobante | Une par service, à coordonner |
| Déploiement | Tout ensemble | Chacun à son rythme |
| Passage à l'échelle | L'application entière | Le service qui en a besoin |
| Panne | Tout tombe | Un service tombe, les autres doivent le supporter |
| Technologie | La même pour tous | Libre par service |
| Exploitation | Un processus | Des dizaines, à surveiller et à relier |

mByte fait les deux : **Manager** et **Store** sont des services séparés, avec chacun son API REST. À l'intérieur du store, les composants partagent la JVM.

L'important n'est pas le choix initial : c'est que des interfaces nettes permettent de **déplacer la frontière** plus tard.

---

<!-- _class: lead -->

# 2. La persistance en Java : JPA

---

## Le problème : des objets d'un côté, des tables de l'autre

En Java on manipule des **objets** liés par des références. En base, des **lignes** liées par des clés.

Avec JDBC seul, il faut écrire à la main chaque requête et recopier chaque colonne dans chaque attribut, dans les deux sens.

Un **ORM** (*Object-Relational Mapping*) automatise cette correspondance.

**JPA** (Jakarta Persistence) est la **spécification** Java. **Hibernate** en est l'implémentation utilisée par Quarkus.

Encore une interface et son implémentation : on code avec JPA, on déploie avec Hibernate.

---

<style scoped>section{font-size:22px} table{font-size:19px} pre{font-size:16px}</style>

## Une entité

```java
// store/.../files/entity/Node.java
@Entity
@Table(indexes = {
        @Index(name = "parent", columnList = "parent"),
        @Index(name = "parent_name", columnList = "parent, name"),
})
public class Node implements Comparable<Node>, Serializable {
    @Id @Column(length = 50)
    private String id;
    @Column(length = 50)
    private String parent;
    @Version
    private long version;
    @Enumerated(EnumType.STRING)
    private Type type;
    private String name;
    private long size;
    private String content;
    ...
}
```

Une classe ordinaire, des annotations : une ligne de la table `node` par objet.

---

## L'EntityManager

```java
// store/.../files/FileServiceBean.java
@Inject EntityManager em;

Node node = new Node(Node.Type.TREE, pnode.getId(), UUID.randomUUID().toString(), name);
em.persist(node);                              // INSERT, au commit

Node node = em.find(Node.class, pid);          // SELECT par clé

em.remove(node);                               // DELETE, au commit

List<Node> nodes = em.createNamedQuery("Node.findAllChildren", Node.class)
        .setParameter("parent", pnode.getId())
        .getResultList();                      // SELECT par requête
```

L'`EntityManager` est lui-même un **composant injecté** : c'est le conteneur qui gère la connexion.

---

## Le contexte de persistance

Pendant une transaction, l'`EntityManager` garde en mémoire toutes les entités qu'il a chargées : c'est le **contexte de persistance**, ou **cache de premier niveau**.

Deux conséquences :

1. Demander deux fois le même identifiant renvoie **le même objet**, sans seconde requête
2. Une entité chargée est **surveillée** : toute modification est écrite en base au commit, **sans rien demander**

```java
// FileServiceBean.add : aucun appel à em.merge() ni em.update()
pnode.setSize(pnode.getSize()+1);
pnode.setModification(node.getModification());
```

<span class="alert">Pratique, et piégeux : modifier un objet chargé, c'est modifier la base.</span>

---

<style scoped>section{font-size:22px} table{font-size:19px} pre{font-size:16px}</style>

## Attaché ou détaché : les états d'une entité

| État | Ce que ça veut dire | Une modification... |
|---|---|---|
| **Nouveau** | Créé par `new`, inconnu de JPA | n'a aucun effet en base |
| **Géré** (attaché) | Suivi par le contexte de persistance | **est écrite en base au commit** |
| **Détaché** | A été géré, ne l'est plus | n'a aucun effet en base |

Une entité devient **détachée** quand la transaction se termine, ou sur demande (`em.detach()`, `em.clear()`). Tant qu'elle est gérée, **quiconque la reçoit peut modifier la base** sans le savoir, plus loin dans la chaîne d'appels.

```java
// store/.../api/resources/NodesResource.java
@GET @Path("{id}")
@Transactional(Transactional.TxType.REQUIRED)        // la transaction englobe la méthode
public Node get(@PathParam("id") final String id) throws NodeNotFoundException {
    return service.get(id);                          // ce Node est encore géré ici
}
```

Savoir **où** un objet cesse d'être géré fait partie de la conception.

---

## Les transactions

```java
@Transactional(Transactional.TxType.REQUIRED)       // rejoint ou crée
public String add(String parent, String name) { ... }

@Transactional(Transactional.TxType.REQUIRES_NEW)   // toujours une nouvelle
public void systemUpdateAppStatus(String id, ApplicationStatus status) { ... }

@Transactional(Transactional.TxType.SUPPORTS)       // rejoint s'il y en a une
public Environment getAppEnv(String id) { ... }
```

Le conteneur ouvre la transaction avant la méthode, la valide après, l'annule si une exception sort.

Une transaction est **une unité de travail** : tout réussit ou rien. C'est aussi **un verrou** sur ce qu'elle a modifié, tant qu'elle n'est pas terminée. Plus elle dure, plus elle gêne les autres.

---

## Faire évoluer le schéma : Liquibase

```xml
<!-- store/src/main/resources/db/changeLog.xml -->
<changeSet id="2" author="jerome">
    <modifyDataType columnName="content" newDataType="varchar(255)" tableName="node"/>
</changeSet>

<changeSet id="3" author="jerome">
    <addColumn tableName="node">
        <column name="owner" type="varchar(250)"/>
    </addColumn>
</changeSet>
```

Le schéma est **versionné** comme le code : chaque modification est un `changeSet`, appliqué une seule fois, dans l'ordre.

Laisser Hibernate créer les tables est commode en développement et dangereux en production : on ne maîtrise ni ce qui change, ni quand.

---

## Les relations entre entités

JPA sait suivre les clés étrangères :

```java
@ManyToOne(fetch = FetchType.LAZY)
private Node parent;

@OneToMany(mappedBy = "parent")
private List<Node> children;
```

<span class="small">Exemple illustratif, ce n'est pas le code de mByte.</span>

On écrit `node.getParent().getName()` et `folder.getChildren()` : très confortable.

- **`EAGER`** : chargé tout de suite, avec l'entité
- **`LAZY`** : chargé au premier accès, par une requête supplémentaire

---

## Le piège : des requêtes qu'on ne voit pas

```java
List<Node> folders = em.createQuery("SELECT n FROM Node n WHERE ...").getResultList(); // 1 requête
for (Node folder : folders) {
    total += folder.getChildren().size();                                             // N requêtes
}
```

C'est le problème **N+1** : une boucle anodine déclenche une requête par élément.

Avec `EAGER`, c'est l'inverse : charger un nœud charge son parent, qui charge son parent... ou ses enfants, et leurs enfants. On peut ramener **tout l'arbre** pour afficher un nom.

Dans les deux cas le code Java a l'air innocent. C'est la base qui souffre, et on ne le voit qu'**à l'échelle**.

---

<style scoped>section{font-size:22px} table{font-size:19px} pre{font-size:16px}</style>

## `Set` ou `List` : ce que coûte un ajout

Le type Java choisi pour une collection change les requêtes produites. Pour une collection rangée dans sa propre table (`@ElementCollection`, `@ManyToMany`, `@OneToMany` avec table de jointure) :

| Collection | Ajouter un élément | Retirer un élément |
|---|---|---|
| **`Set`** | **1** `INSERT` dans la table de la collection | **1** `DELETE` |
| **`List`** sans ordre stocké | `DELETE` de **toutes** les lignes, puis réinsertion de **toutes** | Idem |
| **`List`** avec `@OrderColumn` | 1 `INSERT` en fin de liste ; en milieu de liste, `UPDATE` de toutes les positions suivantes | `UPDATE` de toutes les positions suivantes |

Avec une `List`, rien n'identifie une ligne à part sa place : pour rester juste, Hibernate **réécrit**. Si les enfants d'un dossier étaient une `List` portée par le parent, déposer un fichier dans un dossier de 10 000 éléments réécrirait **10 000 lignes**.

Dans mByte, le Manager utilise un `Set` pour les entrées d'un environnement (`Environment.persistedEntries`).

---

## Le choix de mByte : pas de relation

```java
@Column(length = 50)
private String parent;        // un identifiant, pas un objet
```

Le lien entre un nœud et son parent est géré **par le service**, pas par JPA.

| Ce qu'on gagne | Ce qu'on paie |
|---|---|
| Chaque requête est écrite, donc visible | Plus de code dans le service |
| Impossible de charger l'arbre par accident | L'intégrité repose sur le service |
| Une entité petite et indépendante | Pas de navigation `node.getParent()` |
| Facile à mettre en cache | |

Règle pratique : une relation JPA quand on navigue **toujours** ensemble, un identifiant quand un **service** est responsable du lien.

---

## Le cache de second niveau

Le cache de premier niveau meurt avec la transaction. Le **cache de second niveau** (L2) est **partagé** entre toutes les transactions de l'application.

```java
@Entity
@Cacheable
public class Node { ... }
```

- Un `em.find()` sur une entité déjà en cache ne touche **pas** la base
- Très efficace pour ce qu'on lit souvent et modifie rarement

Mais ce cache vit **dans la JVM**. Avec deux instances :

- l'instance A modifie un nœud, l'instance B garde l'ancienne version en cache
- il faut un cache **distribué** ou une **invalidation** entre instances

Un cache local est un **état** de plus. mByte ne l'active pas.

---

## Points d'attention pour les performances

```java
// store/.../api/resources/NodesResource.java
List<Node> nodes = service.list(node.getId());
dto.setValues(nodes.stream().skip(offset).limit(limit).map(NodeDto::fromNode).toList());
```

La pagination est faite **en Java** : on charge les 10 000 enfants d'un dossier pour en renvoyer 20.

- **Paginer en base** : `setFirstResult()` / `setMaxResults()`
- **Indexer** les colonnes de recherche : `parent`, `(parent, name)`
- **Ne charger que le nécessaire** : pas d'entité entière pour afficher un nom
- **Regarder le SQL produit** : `quarkus.hibernate-orm.log.sql=true`

Question pour le TP : les index déclarés sur l'entité existent-ils dans la base ? Qui crée le schéma ?

---

<!-- _class: lead -->

# 3. Persister un arbre

---

## Un arbre en base : un cas d'école

Choisir un logiciel dont le cœur est une **arborescence** n'est pas anodin. Un arbre concentre presque toutes les difficultés de la persistance :

- une structure **récursive**, dans un modèle relationnel qui ne l'est pas
- une relation **parent / enfants** où un parent peut avoir des dizaines de milliers d'enfants
- des opérations sur **tout un sous-arbre** : déplacer, supprimer, calculer une taille
- un **point commun** à toutes les modifications d'un dossier : le dossier lui-même
- des **contraintes** qui portent sur les voisins : un nom unique parmi les frères

Les pièges vus jusqu'ici (requêtes cachées, collections, objets attachés) et ceux qui viennent (concurrence) s'y rencontrent tous. D'où l'intérêt d'y regarder de près.

---

## Quatre façons de ranger un arbre dans des tables

| Modèle | Principe |
|---|---|
| **Liste d'adjacence** | Chaque nœud connaît l'identifiant de son parent |
| **Chemin matérialisé** | Chaque nœud stocke son chemin complet : `/root/docs/2026/` |
| **Ensembles imbriqués** | Chaque nœud a deux bornes, ses descendants sont entre les deux |
| **Table de fermeture** | Une table à part liste tous les couples ancêtre-descendant |

mByte utilise la **liste d'adjacence** : la colonne `parent`.

Aucun modèle n'est le meilleur : chacun rend une opération facile et une autre coûteuse.

---

## Ce que chaque modèle rend facile ou cher

| Opération | Adjacence | Chemin | Imbriqués | Fermeture |
|---|---|---|---|---|
| Lister les enfants | 1 requête | 1 requête | 1 requête | 1 requête |
| Remonter les ancêtres | 1 par niveau | Aucune | 1 requête | 1 requête |
| Lire tout un sous-arbre | Récursif | 1 requête (`LIKE`) | 1 requête | 1 requête |
| Ajouter un nœud | 1 ligne | 1 ligne | Renuméroter | Plusieurs lignes |
| Déplacer un dossier | 1 ligne | Tout le sous-arbre | Renuméroter | Recalculer |

Un drive **déplace** et **ajoute** souvent, et lit surtout **un niveau à la fois**. La liste d'adjacence est un choix cohérent.

---

## La conséquence dans mByte

```java
// store/.../files/FileServiceBean.java
public List<Node> path(String id) throws NodeNotFoundException {
    List<Node> path = new ArrayList<>();
    while (pid != null && !pid.isEmpty()) {
        Node current = loadNode(pid);          // une requête par niveau
        path.add(current);
        pid = current.getParent();
    }
    Collections.reverse(path);
    return path;
}
```

Le fil d'Ariane d'un fichier à dix niveaux de profondeur coûte **dix requêtes**, à chaque affichage.

Solutions : une requête récursive SQL (`WITH RECURSIVE`), stocker le chemin en plus du parent, ou mettre le chemin en cache.

---

## Un choix de persistance est un choix d'architecture

Le modèle retenu décide :

- de ce qui sera **rapide** et de ce qui sera **lent** quand le volume augmentera
- de ce qui devra être **verrouillé** lors d'une modification (une ligne, ou tout un sous-arbre)
- de la facilité à **découper** les données entre plusieurs bases

On ne le change pas facilement après coup : il y a des données en production.

D'où l'intérêt de l'isoler **derrière une interface** : `FileService` ne dit rien du modèle de stockage.

---

<!-- _class: lead -->

# 4. La concurrence

---

## Deux requêtes en même temps

```java
// FileServiceBean.add
pnode.setSize(pnode.getSize()+1);
```

Deux fichiers déposés au même instant dans le même dossier, qui contient 5 éléments :

| Transaction A | Transaction B |
|---|---|
| lit `size = 5` | |
| | lit `size = 5` |
| écrit `size = 6` | |
| | écrit `size = 6` |

Deux fichiers ajoutés, un compteur à 6 : c'est une **mise à jour perdue**.

Ni A ni B n'a fait d'erreur. Le problème n'existe **que** quand elles se croisent.

---

## Le verrou optimiste

```java
@Version
private long version;
```

On parie que le conflit est **rare**. On ne bloque personne, on **vérifie** au moment d'écrire :

```sql
UPDATE node SET size = 6, version = 8 WHERE id = ? AND version = 7
```

Si une autre transaction est passée entre-temps, la version n'est plus 7, aucune ligne n'est modifiée, et JPA lève une `OptimisticLockException`.

La donnée reste juste. Mais l'une des deux requêtes **échoue** : il faut la **rejouer**, ou l'utilisateur voit une erreur.

---

<style scoped>section{font-size:22px} table{font-size:19px} pre{font-size:16px}</style>

## Le verrou pessimiste

```java
// FileServiceBean.loadNodeWithLock (présent dans le code, pas utilisé)
Node node = em.find(Node.class, pid, LockModeType.PESSIMISTIC_WRITE);
```

On parie que le conflit est **fréquent**. On **réserve** la ligne dès la lecture (`SELECT ... FOR UPDATE`) : les autres attendent.

| | Optimiste | Pessimiste |
|---|---|---|
| En cas de conflit | Une transaction échoue | Une transaction attend |
| Sans conflit | Aucun coût | Un verrou quand même |
| Risque | Rejouer souvent | Files d'attente, interblocages |
| Adapté quand | Les conflits sont rares | Les conflits sont fréquents |

---

<style scoped>section{font-size:22px} table{font-size:19px} pre{font-size:16px}</style>

## Lire avec un verrou

On peut demander un verrou **dès la lecture**, quand la décision qui suit dépend de ce qu'on lit.

```java
Node parent = em.find(Node.class, id, LockModeType.PESSIMISTIC_WRITE);
```

| Mode | Effet | SQL |
|---|---|---|
| `OPTIMISTIC` | La version est revérifiée au commit, **même sans modification** | — |
| `OPTIMISTIC_FORCE_INCREMENT` | La version est incrémentée, même sans modification | `UPDATE ... version` |
| `PESSIMISTIC_READ` | Verrou partagé : d'autres peuvent lire, personne n'écrit | `FOR SHARE` |
| `PESSIMISTIC_WRITE` | Verrou exclusif : les autres attendent | `FOR UPDATE` |

Usage typique dans un arbre : **verrouiller le parent** pendant qu'on modifie ses enfants. Les ajouts dans un même dossier passent alors l'un après l'autre, et le test « ce nom existe-t-il déjà ? » redevient fiable.

Deux précautions : un **délai maximal** d'attente, et toujours prendre les verrous **dans le même ordre**, sinon deux transactions peuvent s'attendre l'une l'autre indéfiniment (interblocage).

---

## Vérifier puis agir

```java
// FileServiceBean.add
List<Node> nodes = em.createNamedQuery("Node.findChildrenForName", Node.class)...getResultList();
if (!nodes.isEmpty()) {
    throw new NodeAlreadyExistsException(...);
}
...
em.persist(node);
```

Entre la vérification et l'insertion, une autre transaction peut insérer **le même nom**. Les deux vérifications passent, les deux insertions réussissent.

Un test dans le code ne protège pas d'une autre transaction. Seule la **base** peut garantir l'unicité : une contrainte `UNIQUE (parent, name)`.

L'index `parent_name` de l'entité accélère la recherche. Il n'**interdit** rien.

---

## La ligne que tout le monde modifie

Chaque ajout dans un dossier modifie la ligne **du dossier** : son compteur et sa date.

Dix dépôts simultanés dans le même dossier se disputent **une seule ligne**. Avec le verrou optimiste, neuf sur dix peuvent échouer.

C'est un **point de contention** : il transforme des opérations indépendantes en opérations qui se gênent.

Pistes :
- **calculer** le nombre d'enfants à la demande, au lieu de le stocker
- le mettre à jour **plus tard**, à partir des événements
- accepter une valeur **approximative**

---

## Ce qui protège dans une JVM ne protège pas dans deux

```java
// FileServiceBean
private static boolean initialized = false;

@PostConstruct
public synchronized void init() {
    if (!initialized) { ... em.persist(root); ... initialized = true; }
}
```

`synchronized` et une variable `static` : parfait dans **un** processus.

Avec deux instances du store, chacune a sa variable et son verrou. Les deux peuvent décider en même temps de créer la racine.

Dès qu'il y a plusieurs instances, **seul un arbitre partagé décide** : la base de données (contrainte, verrou de ligne) ou un service de verrou distribué.

---

## Concurrence et passage à l'échelle

Ajouter des instances, c'est ajouter des transactions **simultanées** sur les mêmes données.

- Ce qui est **indépendant** (deux utilisateurs, deux dossiers) gagne à être multiplié
- Ce qui passe par un **point commun** (une ligne, un verrou, un compteur) ne gagne rien, et peut y perdre

La part du traitement qui doit se faire **l'un après l'autre** fixe le plafond, quel que soit le nombre de machines (loi d'Amdahl).

Chercher les goulets d'étranglement, c'est chercher ce que tout le monde modifie.

---

<!-- _class: lead -->

# 5. La haute disponibilité

---

## Disponible : combien de temps par an ?

La **disponibilité** est la part du temps où le service répond correctement.

| Disponibilité | Arrêt toléré par an |
|---|---|
| 99 % | 3,65 jours |
| 99,9 % | 8 h 46 |
| 99,99 % | 53 minutes |
| 99,999 % | 5 minutes |

Chaque « neuf » supplémentaire coûte beaucoup plus cher que le précédent.

À 99,99 %, il n'y a plus le temps de réveiller quelqu'un : la reprise doit être **automatique**.

---

## Tomber moins souvent, ou se relever plus vite

Disponibilité = MTBF / (MTBF + MTTR)

- **MTBF** : temps moyen entre deux pannes
- **MTTR** : temps moyen pour réparer

Deux leviers :

- **Fiabiliser** : du meilleur matériel, plus de tests. Cher, et la panne finit toujours par arriver.
- **Réparer vite** : détecter, basculer, redémarrer automatiquement.

Le cloud a choisi le second : des composants ordinaires, jetables, **remplacés** en quelques secondes.

---

## Le point de défaillance unique

Un **SPOF** (*single point of failure*) est un composant dont la panne arrête tout le service.

La disponibilité d'une chaîne est le **produit** de celles de ses maillons : cinq composants à 99,9 % en série donnent 99,5 %.

Le remède est la **redondance** : plusieurs exemplaires de chaque composant.

| Mode | Principe | Reprise |
|---|---|---|
| **Actif / passif** | Un exemplaire travaille, l'autre attend | Bascule, quelques secondes à minutes |
| **Actif / actif** | Tous travaillent, la charge est répartie | Immédiate, les autres absorbent |

L'actif / actif sert à la fois la disponibilité et le passage à l'échelle. Il exige des composants **sans état**.

---

## Détecter la panne

On ne bascule que si l'on **sait** qu'un composant est en panne.

- **Sonde de santé** : un point d'accès que l'on interroge régulièrement (`/q/health` dans Quarkus)
- **Battement de cœur** : le composant signale lui-même qu'il est vivant

```java
// store/.../topology/TopologyServiceBean.java
@Scheduled(every = "10s")
public void checkin() {
    consulClient.agentClient().pass(instanceId);
}
```

Le store confirme sa présence toutes les 10 secondes. Sans nouvelles pendant 30 secondes, Consul le déclare en panne.

Difficulté : distinguer un composant **mort** d'un composant **lent** ou **injoignable**.

---

## Le cas des données

Redonder un service sans état est facile. Redonder une base, c'est **répliquer** les données.

| | Réplication synchrone | Réplication asynchrone |
|---|---|---|
| L'écriture attend | Tous les réplicas | Seulement le primaire |
| En cas de panne | Aucune perte | Les dernières écritures peuvent manquer |
| Coût | Écritures plus lentes | Aucun |

Deux objectifs à fixer avec le métier :

- **RPO** : combien de données accepte-t-on de perdre ?
- **RTO** : en combien de temps doit-on être reparti ?

---

## Le théorème CAP

Dans un système réparti, quand le réseau se **coupe** entre deux parties, il faut choisir :

- **Cohérence** : refuser de répondre plutôt que répondre faux
- **Disponibilité** : répondre quand même, quitte à être en retard

On ne peut pas avoir les deux pendant la coupure. Et les coupures arrivent.

| Choix | Exemple |
|---|---|
| Cohérence d'abord | Un virement bancaire, la création d'un compte |
| Disponibilité d'abord | Un compteur de téléchargements, un index de recherche |

Ce n'est pas un choix global : il se fait **donnée par donnée**.

---

## Et mByte ?

| Composant | Exemplaires | S'il tombe |
|---|---|---|
| Traefik | 1 | Plus rien n'est joignable |
| Keycloak | 1 | Plus de connexion, plus de vérification de jeton |
| PostgreSQL commun | 1 | Manager et Keycloak arrêtés |
| Manager | 1 | Plus de création de store, les stores existants continuent |
| Un store | 1 | Un utilisateur touché |
| Consul | 1 | Les stores continuent, l'annuaire est aveugle |

Le découpage par utilisateur **limite les dégâts** d'une panne de store. Tout ce qui est commun reste un point de défaillance unique.

Dans le compose, seul Keycloak a `restart: always`.

---

<!-- _class: lead -->

# 6. Les événements du store

---

## Dire ce qui s'est passé

```java
// store/.../files/FileServiceBean.java
em.persist(node);
notification.notify("file.create", node.getId());
notification.notify("folder.update", pnode.getId());
```

Le service dit **ce qui s'est passé**. Il ne sait pas qui écoute, ni combien ils sont.

```java
// store/.../notification/listener/LoggerEventListener.java
@ConsumeEvent(NotificationService.NOTIFICATION_TOPIC)
public void onMessage(Event event) {
    LOGGER.log(Level.INFO, "Event received: " + event.toString());
}
```

---

## Le trajet d'un événement

![h:490](../schemas/l3-trajet-evenement.png)

---

## Publier après le commit

```java
// store/.../notification/NotificationServiceBean.java
@TransactionScoped
public class NotificationServiceBean implements NotificationService {
    private final Queue<Event> events = new ConcurrentLinkedQueue<>();

    public void notify(String type, String source) {
        events.add(Event.build(type, source));           // mis en attente
    }

    @PreDestroy
    void onBeforeEndTransaction() {
        if (tm.getStatus() == Status.STATUS_COMMITTED) {
            events.forEach(this::publishEvent);          // publié si validé
        }
    }
}
```

La portée `@TransactionScoped` fait le travail : le bean naît et meurt avec la transaction.

---

## Pourquoi c'est important

Sans cette précaution :

- un listener indexerait un fichier dont la création a été **annulée**
- un listener lirait la base **avant** que la donnée y soit visible

C'est le même principe que la mise en file des tâches du Manager (level 2).

**Ce que ça coûte** : entre le commit et la publication, il n'y a aucune garantie. Si la JVM s'arrête à cet instant, l'événement est perdu et l'index n'est jamais mis à jour.

---

## Écrire un listener : deux pièges

**1. Le fil d'exécution**

Par défaut, `@ConsumeEvent` s'exécute sur un fil qui **ne doit pas bloquer**. Pour accéder à la base :

```java
@ConsumeEvent(value = NotificationService.NOTIFICATION_TOPIC, blocking = true)
```

`IndexStoreListenerBean` fait un autre choix : il confie le travail à un `ManagedExecutor`.

**2. L'utilisateur connecté**

Le listener ne s'exécute plus dans la requête HTTP : il n'y a **plus d'utilisateur connecté**. D'où les méthodes `system...` du code, qui ne vérifient pas les droits.

---

## Retour sur la liste du level 2

| Ce qui bloque deux instances d'un store | Vu aujourd'hui |
|---|---|
| Contenu des fichiers sur le disque du conteneur | `DataStoreBean` |
| Index Lucene sur le disque, un seul écrivain | `IndexStoreServiceBean` |
| Bus d'événements interne | `EventBus` |
| Compteurs en mémoire | `MetricsServiceBean` |
| Identifiant d'instance fixe dans Consul | `TopologyServiceBean` |
| Nom de conteneur fixe | `CreateDockerStoreTask` |

À chaque ligne correspond un **composant** qu'on peut remplacer sans toucher aux autres. C'est tout l'intérêt du découpage.

---

## Volet agentique : écrire les décisions

Un agent voit le code, pas les **raisons**. Sans elles, il « simplifie » :

> « Je publie l'événement directement dans `notify()`, c'est plus simple. »

Un **ADR** (*Architecture Decision Record*) tient en dix lignes :

```markdown
# ADR 0003 — Les événements sont publiés après le commit
## Décision
NotificationService met les événements en attente et ne les publie
que si la transaction est validée.
## Pourquoi
Un listener ne doit jamais voir une donnée qui sera annulée.
## Conséquences
- Un listener ne s'exécute pas dans la transaction du métier.
- Un listener ne modifie pas FileService : il ajoute son propre composant.
```

---

## Volet agentique : les tests comme garde-fou

La documentation **explique**, les tests **empêchent**.

- Un agent peut lancer les tests et corriger seul jusqu'à ce qu'ils passent
- Un test qui vérifie le comportement (« pas d'événement si la transaction est annulée ») protège la décision mieux qu'une phrase
- Sans test, vous êtes le seul contrôle : il faut tout relire

`NotificationServiceTest` et `FileServiceTest` jouent ce rôle dans le store.

Ordre de confiance : **test** > ADR > consigne dans `AGENTS.md` > rien.

---

## Ce qu'il faut retenir

- Le store est un assemblage : chaque paquet est un composant derrière une interface
- Un composant est une **boîte noire** : on la branche sur un protocole par un adaptateur, sans toucher au métier
- Un microservice, c'est un composant avec son propre processus et sa propre interface réseau
- JPA rend la base invisible, et c'est le danger : **regarder les requêtes**
- Une relation JPA n'est pas obligatoire : un service peut porter le lien
- Le modèle de stockage de l'arbre décide de ce qui sera lent à l'échelle
- Plusieurs instances, c'est plus de transactions simultanées : seule la **base** arbitre
- La disponibilité se gagne par la **redondance** et la reprise automatique
- Les événements partent **après le commit**

**Level 4** : API, composants, messages, et la conception d'une extension qui passe à l'échelle.

---

<!-- _class: lead -->

# Travaux pratiques 3

Ajouter un composant au store sans modifier l'existant

Voir `tp.md`
