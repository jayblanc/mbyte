---
marp: true
theme: default
paginate: true
size: 16:9
lang: fr
title: Architecture à Composants — Level 4
footer: 'Architecture à Composants · Scalabilité et Passage à l''échelle · Level 4'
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

**Level 4 — Concevoir une extension qui passe à l'échelle**

M2 MIAGE · Systèmes d'Information Distribués

---

## Où on en est

- **Level 1** : les composants, à l'échelle du conteneur et du bean
- **Level 2** : ce qui empêche de multiplier un composant, c'est son état
- **Level 3** : la persistance, la concurrence, la disponibilité

**Aujourd'hui** : trois outils de conception (l'API REST, les composants CDI, les messages), puis une fonctionnalité complète, en se demandant à chaque choix ce qu'il devient avec 1 000 fichiers, deux instances, ou un service en panne.

> **Problématique** : comment faire évoluer le logiciel en confiance en programmation agentique ?

---

<!-- _class: lead -->

# 1. Concevoir une API REST

---

## REST : un style, pas un protocole

REST (*Representational State Transfer*) est décrit par Roy Fielding en 2000, à partir de ce qui a fait le succès du web.

Ses contraintes :

- **Client / serveur** : l'interface est séparée du stockage
- **Sans état** : chaque requête contient tout ce qu'il faut pour être traitée
- **Cache** : une réponse dit si elle peut être réutilisée
- **Interface uniforme** : les mêmes opérations pour toutes les ressources
- **En couches** : le client ne sait pas s'il parle au serveur ou à un intermédiaire

« Sans état » et « en couches » sont exactement ce qui permet le reverse proxy et la répartition de charge du level 2.

---

## Tout est ressource

Une **ressource** est une chose que l'on peut nommer : un fichier, un dossier, un store, un utilisateur.

Elle est identifiée par une **URI**. On en échange une **représentation** (JSON, le plus souvent).

| Plutôt | Que |
|---|---|
| `GET /api/nodes/42` | `GET /api/getNode?id=42` |
| `POST /api/nodes/42` | `POST /api/createFolder` |
| `DELETE /api/nodes/42/rapport.pdf` | `POST /api/deleteFile` |

Des **noms** dans l'URI, les **verbes** sont ceux de HTTP.

Une collection (`/api/nodes/42/children`) et ses éléments (`/api/nodes/43`) : la hiérarchie des URI suit celle des ressources.

---

## Les verbes ont une sémantique

| Méthode | Usage | Sûre | Idempotente |
|---|---|---|---|
| `GET` | Lire | Oui | Oui |
| `POST` | Créer dans une collection, déclencher | Non | **Non** |
| `PUT` | Remplacer entièrement | Non | Oui |
| `PATCH` | Modifier partiellement | Non | Pas garanti |
| `DELETE` | Supprimer | Non | Oui |

- **Sûre** : ne modifie rien. Un intermédiaire peut la rejouer ou la mettre en cache.
- **Idempotente** : la faire deux fois revient à la faire une fois. On peut la **rejouer** après une coupure réseau.

Un `POST` rejoué crée deux fichiers. On retrouve la question du « rejouable » de la suite de cette séance.

---

<style scoped>section{font-size:22px} table{font-size:19px} pre{font-size:16px}</style>

## Les codes de statut disent ce qui s'est passé

| Code | Sens | Quand |
|---|---|---|
| `200 OK` | Réussi | Lecture |
| `201 Created` | Créé | Avec l'en-tête `Location` de la nouvelle ressource |
| `204 No Content` | Réussi, rien à renvoyer | Suppression, mise à jour |
| `400 Bad Request` | Requête invalide | Donnée mal formée |
| `401 Unauthorized` | Non authentifié | Jeton absent ou invalide |
| `403 Forbidden` | Authentifié mais non autorisé | Pas le propriétaire |
| `404 Not Found` | Ressource inexistante | |
| `409 Conflict` | Conflit avec l'état actuel | Nom déjà pris |
| `500` | Erreur du serveur | Jamais volontairement |

Un `200` avec `{"error": "..."}` dans le corps trompe tous les intermédiaires.

---

## Les niveaux de maturité

Le modèle de Richardson classe les API en quatre niveaux :

| Niveau | Ce que fait l'API |
|---|---|
| 0 | Une seule URL, tout passe en `POST` (appel de procédure) |
| 1 | Des **ressources** : une URI par chose |
| 2 | Les **verbes** et les **codes** HTTP utilisés pour ce qu'ils signifient |
| 3 | Des **liens** dans les réponses : le client découvre ce qu'il peut faire ensuite |

La plupart des API s'arrêtent au niveau 2, et c'est déjà très bien.

Le niveau 3 (*HATEOAS*) rend le client indépendant de la structure des URI.

---

## Les questions de conception

- **Pagination** : une collection peut être immense. `?limit=20&offset=40`, et la taille totale dans la réponse.
- **Filtrage et tri** : par paramètres de requête, pas par de nouvelles URI.
- **Erreurs** : un format unique, avec un identifiant d'erreur exploitable par le client.
- **Versions** : l'API est un contrat. `/api/v1/...` ou un en-tête, mais décidé **dès le début**.
- **Traitements longs** : répondre `202 Accepted` avec l'adresse où suivre l'avancement.

Ce dernier point est celui de la création d'un store (level 2) : la requête rend la main, le process se suit par ailleurs.

---

## JAX-RS : REST en Java

JAX-RS (Jakarta RESTful Web Services) est la spécification. On décrit l'API par **annotations** sur une classe.

```java
// store/.../api/resources/NodesResource.java
@Path("nodes")
@OnlyOwner
public class NodesResource {

    @Inject FileService service;

    @GET
    @Path("{id}/children")
    @Produces(MediaType.APPLICATION_JSON)
    public Response children(@PathParam("id") final String id,
                             @QueryParam("limit") @DefaultValue("20") int limit,
                             @QueryParam("offset") @DefaultValue("0") int offset) { ... }
}
```

La ressource ne contient **aucune logique métier** : elle traduit HTTP en appels de service.

---

## Créer : 201 et Location

```java
@POST
@Path("{id}")
@Consumes({MediaType.APPLICATION_JSON, MediaType.MULTIPART_FORM_DATA})
public Response create(@PathParam("id") final String id,
                       @Valid @MultipartForm NodeCreateDto dto, @Context UriInfo info) {
    String nid = service.add(id, dto.getName(), dto.getData());       // simplifié
    URI createdUri = info.getBaseUriBuilder().path(NodesResource.class).path(nid).build();
    return Response.created(createdUri).build();
}
```

- `@Valid` : les données sont vérifiées **avant** d'entrer dans le service
- `NodeCreateDto` : ici la requête porte autre chose que l'entité (un nom et un contenu envoyés en formulaire), d'où un objet d'échange
- `Response.created(uri)` : code `201` et en-tête `Location`

En lecture, `GET /api/nodes/{id}` renvoie directement `Node` : pas de classe de plus tant que l'objet métier convient.

---

## Traduire les erreurs

```java
// store/.../api/exception/NodeNotFoundExceptionMapper.java
@Provider
public class NodeNotFoundExceptionMapper implements ExceptionMapper<NodeNotFoundException> {
    @Override
    public Response toResponse(NodeNotFoundException e) {
        ErrorDto dto = new ErrorDto("node.not-found", e.getMessage(), e);
        return Response.status(Response.Status.NOT_FOUND).entity(dto).build();
    }
}
```

Le service lève une exception **métier**. Un composant à part la traduit en code HTTP.

Le service ne sait pas qu'il est appelé par HTTP. Demain il pourra l'être par un listener, un worker ou un serveur MCP, **sans changer**.

---

<style scoped>section{font-size:22px} table{font-size:19px} pre{font-size:16px}</style>

## L'API de mByte face à la théorie

| Appel | Ce qu'il fait |
|---|---|
| `GET /api/nodes/{id}` | Lire un nœud |
| `GET /api/nodes/{id}/children?limit&offset` | Lister un dossier, paginé |
| `GET /api/nodes/{id}/content` | Télécharger le contenu |
| `POST /api/nodes/{id}` | Créer un fichier ou un dossier dans `{id}` |
| `PUT /api/nodes/{id}/{name}` | Remplacer le contenu d'un fichier |
| `DELETE /api/nodes/{id}/{name}` | Supprimer |

À discuter : niveau 2 de Richardson, pas de version dans l'URI. Et `PUT` / `DELETE` désignent le nœud par **son parent et son nom**, `GET` par **son identifiant** : deux façons de nommer la même ressource.

---

<!-- _class: lead -->

# 2. Composants logiciels et CDI

---

## Rappel : ce qu'est un composant

1. Une **interface fournie**
2. Des **dépendances explicites**
3. Une **configuration externe**
4. Un **cycle de vie géré** par un conteneur
5. Une unité de **déploiement** et de **remplacement**

Level 1 : dans un conteneur Docker. Level 3 : dans un bean Java, avec `@Inject` et quelques annotations.

On approfondit maintenant **CDI** (*Contexts and Dependency Injection*). Deux mots dans le nom : des **contextes** (les portées) et de l'**injection**.

---

## Injection : qui choisit l'implémentation ?

```java
@Inject DataStore datastore;
```

Le conteneur cherche un bean dont le **type** correspond. S'il en trouve un seul, il l'injecte.

S'il y en a **plusieurs**, il faut l'aider :

| Mécanisme | Usage |
|---|---|
| **Qualifieur** (`@Named`, annotation dédiée) | Choisir une implémentation par son nom |
| **`@Alternative`** + `@Priority` | Remplacer une implémentation, par exemple en test |
| **`@DefaultBean`** (Quarkus) | Implémentation par défaut, écartée si une autre existe |
| **`@IfBuildProperty`** (Quarkus) | Choisir selon la configuration |

C'est ce qui permettra de choisir entre deux `Tagger` en TP.

---

## Les portées : combien d'instances, pour combien de temps

| Annotation | Durée de vie | Dans le store |
|---|---|---|
| `@ApplicationScoped` | Une instance pour l'application | `FileServiceBean` |
| `@Singleton` | Idem, sans proxy | `DataStoreBean`, `MetricsServiceBean` |
| `@RequestScoped` | Une par requête HTTP | — |
| `@TransactionScoped` | Une par transaction | `NotificationServiceBean` |

La portée est une décision d'architecture : un bean `@ApplicationScoped` avec un champ modifiable est un **état partagé** entre toutes les requêtes.

---

## Ce que fait le conteneur

Quand on injecte un `FileService`, on ne reçoit pas un `FileServiceBean` mais un **proxy** fabriqué par le conteneur.

`NodesResource` → **proxy** → transaction → intercepteur de métriques → `FileServiceBean`

C'est ce que vous avez vu dans la pile d'appels au level 1. C'est aussi ce qui permet les portées : le proxy retrouve la bonne instance pour la requête ou la transaction en cours.

`@Transactional` fonctionne exactement de la même façon : c'est un intercepteur fourni par Quarkus.

---

## L'injection par l'interface, au pluriel

```java
// store/.../index/IndexStoreServiceWorkerBean.java
@Inject
Instance<IndexableContentProvider> providers;

Optional<IndexableContent> content = providers.stream()
        .map(provider -> provider.getIndexableContent(job.getNode()))
        .filter(Objects::nonNull).findFirst();
```

`Instance<T>` donne **tous** les beans qui implémentent l'interface.

L'indexation ne sait pas qui fournit du contenu. Un nouveau composant qui implémente `IndexableContentProvider` est pris en compte **sans modifier l'indexation**.

C'est un point d'extension.

---

## Les producteurs : quand `new` ne suffit pas

Certains objets ne sont pas des beans : ils viennent d'une bibliothèque, ou leur création demande de la configuration.

```java
// manager/.../core/runtime/docker/DockerClientProducer.java
@ApplicationScoped
public class DockerClientProducer {

    @Inject DockerClientConfig config;

    @Produces
    @Singleton
    public DockerClient createDockerClient() {
        ... // lit la configuration, construit le client HTTP
        return DockerClientImpl.getInstance(clientConfig, httpClient);
    }
}
```

Une **fabrique** que le conteneur appelle. Ensuite, n'importe quel bean écrit `@Inject DockerClient client;` sans savoir comment il est construit.

---

## Le problème

Compter les téléchargements, tracer les accès, indexer, envoyer une notification, vérifier un quota...

Ces besoins **traversent** tous les services. Les coder dans chaque méthode métier :

- mélange le métier et la technique
- se répète partout
- oblige à modifier du code qui marche à chaque nouveau besoin

Deux mécanismes : l'**intercepteur** et l'**événement**.

---

<style scoped>section{font-size:22px} table{font-size:19px} pre{font-size:16px}</style>

## L'intercepteur : autour de l'appel

```java
// store/.../files/FileServiceBean.java
@Override
@GenerateMetric(key = "download", type = GenerateMetric.Type.INCREMENT)
public InputStream getContent(String id) throws ... {
```

```java
// store/.../metrics/MetricsInterceptor.java
@MetricsSource @Interceptor @Priority(20)
public class MetricsInterceptor {
    @AroundInvoke
    public Object intercept(InvocationContext ic) throws Exception {
        Object obj = ic.proceed();                       // la méthode métier
        if (ic.getMethod().isAnnotationPresent(GenerateMetric.class)) {
            metrics.incMetric(annotation.key());         // le code transverse
        }
        return obj;
    }
}
```

---

## Les événements CDI

CDI fournit son propre mécanisme d'événements, typé, interne à l'application :

```java
// manager/.../process/ProcessEngineBean.java
@Inject jakarta.enterprise.event.Event<TaskEvent> taskEvent;
...
taskEvent.fire(new TaskEvent(taskRequest));
```

```java
// manager/.../process/task/TaskEventListener.java
public void onTaskScheduled(@Observes(during = TransactionPhase.AFTER_SUCCESS) TaskEvent event) {
    JobId jobId = jobScheduler.enqueue(event.getTaskRequest());
}
```

L'émetteur ne connaît pas les observateurs. `TransactionPhase.AFTER_SUCCESS` : l'observateur n'est appelé **qu'après le commit**.

Le store obtient le même résultat autrement, avec l'`EventBus` et un bean `@TransactionScoped` (level 3).

---

## Intercepteur ou événement ?

| | Intercepteur | Événement |
|---|---|---|
| S'exécute | Pendant l'appel | Après le commit |
| Dans la transaction | Oui | Non |
| Peut faire échouer le métier | Oui | Non |
| Couplage | Une annotation sur la méthode | Aucun |
| Bon pour | Sécurité, transaction, mesure | Indexation, notification, audit |

L'intercepteur s'exécute **dans** l'appel : s'il est lent, le métier est lent ; s'il échoue, le métier échoue.

---

<!-- _class: lead -->

# 3. Communication asynchrone : MOM et JMS

---

## Synchrone : simple, et couplé

Un appel REST entre deux composants les lie de trois façons :

| Couplage | Ce que ça veut dire |
|---|---|
| **Dans le temps** | Les deux doivent être disponibles **au même moment** |
| **Dans l'espace** | L'appelant doit savoir **où** est l'appelé |
| **Dans le débit** | L'appelant va à la vitesse du plus lent |

A appelle B, qui appelle C. Si C est lent, B est lent, A est lent. Si C tombe, tout tombe.

La disponibilité d'une chaîne d'appels synchrones est le **produit** des disponibilités (level 3).

---

## Le middleware orienté messages

Un **MOM** (*Message-Oriented Middleware*) s'intercale entre les composants.

- L'émetteur **dépose** un message et continue
- Le MOM le **conserve**
- Le destinataire le **retire** quand il est prêt

| Couplage | Avec un MOM |
|---|---|
| Dans le temps | Le destinataire peut être arrêté, il traitera plus tard |
| Dans l'espace | On ne connaît que le nom de la destination |
| Dans le débit | La file absorbe les pics |

C'est le **couplage faible** : chacun ne connaît que le format du message.

---

## Deux modèles de distribution

<div class="cols">
<div>

**File** (*queue*) — point à point

- Un message est traité par **un seul** consommateur
- Plusieurs consommateurs se **partagent** le travail
- Le message attend s'il n'y a personne

Pour **répartir** un travail.

</div>
<div>

**Sujet** (*topic*) — publication / abonnement

- Un message est reçu par **tous** les abonnés
- L'émetteur ne sait pas combien ils sont
- Sans abonnement durable, un abonné absent **rate** le message

Pour **informer**.

</div>
</div>

La file de tâches du Manager est une **file**. Le bus d'événements du store est un **sujet**.

---

## Les garanties de livraison

| Garantie | Ce que ça veut dire | Conséquence |
|---|---|---|
| **Au plus une fois** | Le message peut être perdu | Aucun doublon |
| **Au moins une fois** | Le message arrive, peut-être deux fois | Le traitement doit être **rejouable** |
| **Exactement une fois** | Ni perdu ni dupliqué | Très coûteux, souvent approché |

En pratique : **au moins une fois**, avec des traitements idempotents.

Pour y arriver, le consommateur **accuse réception** après avoir traité. S'il tombe avant, le message est redistribué.

Un message qui échoue toujours finit dans une **file des rebuts** (*dead letter queue*), pour ne pas bloquer les autres.

---

## JMS : l'API Java des messages

JMS (Jakarta Messaging) est à un MOM ce que JDBC est à une base : une **API commune**, quel que soit le produit.

```java
@Inject ConnectionFactory connectionFactory;

try (JMSContext context = connectionFactory.createContext()) {
    Topic topic = context.createTopic("notification");
    context.createProducer().send(topic, "file.create:42");
}
```

```java
try (JMSContext context = connectionFactory.createContext()) {
    JMSConsumer consumer = context.createConsumer(context.createTopic("notification"));
    consumer.setMessageListener(message -> { ... });
}
```

<span class="small">Exemple illustratif (API JMS 2.0), ce code n'est pas dans mByte.</span>

---

## Ce que contient un message

| Partie | Contenu |
|---|---|
| **En-têtes** | Identifiant, destination, date, priorité, durée de vie |
| **Propriétés** | Des couples clé-valeur libres, utilisables pour **filtrer** |
| **Corps** | Texte, objet, octets, table |

Deux réglages qui changent tout :

- **Message persistant** : écrit sur disque par le MOM, il survit à son redémarrage
- **Abonnement durable** : le MOM garde les messages d'un abonné absent

Et la **transaction** : envoyer un message et écrire en base dans la même unité de travail, pour ne plus avoir le trou entre commit et publication vu au level 3.

---

## Les produits

| Produit | Modèle | Particularité |
|---|---|---|
| **ActiveMQ Artemis** | Files et sujets, JMS | Le MOM Java de référence |
| **RabbitMQ** | Échanges et files, AMQP | Routage très souple |
| **Apache Kafka** | Journal partitionné | Les messages sont **conservés** et relisibles, très haut débit |

Kafka n'est pas un MOM classique : les consommateurs lisent un **journal** à leur rythme et peuvent le relire depuis le début.

Dans tous les cas, c'est **un composant d'infrastructure de plus** : à déployer, à surveiller, à rendre lui-même disponible.

---

<style scoped>section{font-size:22px} table{font-size:19px} pre{font-size:16px}</style>

## Et le bus du store ?

```java
bus.publish(NOTIFICATION_TOPIC, event);                    // NotificationServiceBean

@ConsumeEvent(NotificationService.NOTIFICATION_TOPIC)      // les listeners
public void onMessage(Event event) { ... }
```

Un **sujet**, mais sans MOM :

| | EventBus du store | MOM |
|---|---|---|
| Portée | La JVM | Toutes les instances |
| Message conservé | Non | Oui, si persistant |
| Abonné absent | Rate le message | Le reçoit plus tard |
| Garantie | Au plus une fois | Au moins une fois |
| À déployer | Rien | Un service de plus |

Passer à un MOM, c'est **changer le bean** derrière `NotificationService`.

---

<!-- _class: lead -->

# 4. Scalability by design

---

## L'idée

Rendre scalable **après coup** coûte cher : il faut retrouver tout l'état caché et le déplacer.

*Scalability by design* : à chaque ajout, se poser les questions **avant** d'écrire.

Ce n'est pas « tout prévoir pour un million d'utilisateurs ». C'est **ne pas fermer la porte**.

---

## Cinq principes

1. **Externaliser l'état** : rien d'important dans la mémoire ou sur le disque d'une instance
2. **Rendre les traitements asynchrones** : la requête de l'utilisateur n'attend pas ce qui peut attendre
3. **Rendre les traitements rejouables** (idempotence) : exécuter deux fois donne le même résultat qu'une fois
4. **Prévoir la panne** des dépendances : délai maximal, nouvelle tentative, mode dégradé
5. **Accepter un délai de cohérence** : le résultat peut arriver un peu après

Les quatre derniers découlent du premier : dès que l'état sort de l'instance, le réseau entre en jeu.

---

## 1. Externaliser l'état

Retour sur la liste des levels 2 et 3 :

| Aujourd'hui dans le store | Version externalisée |
|---|---|
| Fichiers sur le disque du conteneur | Stockage objet (S3, MinIO) |
| Index Lucene local | Moteur de recherche partagé |
| Bus d'événements en mémoire | MOM externe |
| Compteurs en mémoire | Base ou système de métriques |

Dans chaque cas, c'est **un bean à remplacer** derrière une interface existante. Le découpage en composants du level 3 est ce qui rend la chose faisable.

---

## 2 et 3. Asynchrone et rejouable

**Asynchrone** : on enregistre la demande, on répond, on traite plus tard.

Mais « plus tard » veut dire que le traitement peut être **interrompu** puis **relancé**. Il doit donc supporter d'être exécuté deux fois.

| Pas rejouable | Rejouable |
|---|---|
| « Ajouter l'étiquette *facture* » | « Les étiquettes du fichier sont : *facture* » |
| « Incrémenter le compteur » | « Le compteur vaut 42 » |
| « Créer le conteneur » | « Créer le conteneur s'il n'existe pas » |

La dernière ligne est exactement ce que fait `CreateDockerStoreTask` dans le Manager.

---

## 4 et 5. La panne et le délai

Dès qu'on appelle un service externe, trois questions :

- **S'il ne répond pas ?** Un délai maximal, toujours.
- **S'il répond une erreur ?** Réessayer plus tard, un nombre limité de fois.
- **S'il est en panne une heure ?** Le reste de l'application doit continuer.

Et une conséquence à assumer devant l'utilisateur : le résultat **n'est pas là tout de suite**.

Un fichier déposé apparaît immédiatement. Ses étiquettes arrivent quelques secondes après. C'est acceptable si c'est **voulu**.

---

<!-- _class: lead -->

# 5. Étude de cas : l'étiquetage automatique

---

## Le besoin

Quand un utilisateur dépose un fichier, le store lui attribue automatiquement des **étiquettes** : *facture*, *photo*, *cours*, *contrat*...

- Les étiquettes sont consultables par l'API et par la recherche
- Le calcul peut être simple (type de fichier, mots-clés) ou confié à un **LLM**
- Un appel à un LLM prend de une à plusieurs secondes et peut échouer

Trois façons de le construire.

---

## Conception A — dans la méthode métier

```java
public String add(String parent, String name, InputStream content) {
    ...
    em.persist(node);
    node.setTags(tagger.tag(...));     // appel au LLM ici
    ...
}
```

- Le dépôt d'un fichier dure le temps de l'appel au LLM
- LLM en panne : **plus aucun dépôt possible**
- La transaction en base reste ouverte pendant un appel réseau
- `FileServiceBean` est modifié

À écarter. C'est pourtant ce qu'on écrit spontanément.

---

## Conception B — dans un listener

```java
@ConsumeEvent(value = NOTIFICATION_TOPIC, blocking = true)
public void onMessage(Event event) {
    tags.save(event.getSourceId(), tagger.tag(...));
}
```

- Le dépôt n'attend plus : c'est déjà beaucoup mieux
- `FileServiceBean` n'est pas modifié

Mais :

- LLM en panne au moment de l'événement : l'étiquetage est **perdu**, rien ne le rejouera
- 1 000 fichiers déposés d'un coup : 1 000 appels simultanés
- Redémarrage du store : les traitements en cours disparaissent

---

## Conception C — une file de tâches en base

![h:510](../schemas/l4-etiquetage.png)

---

## Ce que la file change

Le listener ne fait qu'**insérer une ligne** : c'est rapide et ça ne peut presque pas échouer.

Le **worker** prend les tâches une par une, à son rythme :

- LLM en panne : la tâche reste dans la file, elle sera reprise
- 1 000 fichiers : 1 000 lignes, traitées au débit qu'on choisit
- Redémarrage : la file est en base, rien n'est perdu
- Deux instances : deux workers se partagent la même file

```sql
SELECT * FROM tag_job WHERE status = 'PENDING'
ORDER BY created LIMIT 10 FOR UPDATE SKIP LOCKED;
```

`SKIP LOCKED` : chaque worker prend des lignes que les autres n'ont pas déjà prises.

---

## Les trois conceptions face aux questions

| | A — métier | B — listener | C — file |
|---|---|---|---|
| Le dépôt attend le LLM | Oui | Non | Non |
| LLM en panne | Dépôt impossible | Étiquettes perdues | Rejoué plus tard |
| 1 000 fichiers d'un coup | 1 000 dépôts lents | 1 000 appels simultanés | Débit maîtrisé |
| Redémarrage du store | — | Traitements perdus | Rien de perdu |
| Deux instances | — | Chacun les siens | File partagée |
| Code métier modifié | Oui | Non | Non |
| Complexité | Faible | Faible | Moyenne |

La conception C coûte une table et un worker. C'est le prix du passage à l'échelle.

---

## Le Tagger : un composant remplaçable

```java
public interface Tagger {
    Set<String> tag(String name, String mimetype, String text);
}
```

<span class="small">Code à écrire en TP, il n'est pas encore dans mByte.</span>

- **Implémentation simple** : type MIME et mots-clés trouvés dans le texte. Aucune dépendance externe.
- **Implémentation LLM** : envoie le texte à un modèle et lit les étiquettes renvoyées.

Le texte est déjà disponible : `DataStore.extract()` l'extrait avec Tika pour l'indexation.

Le choix de l'implémentation se fait par **configuration**, comme au level 1.

---

## Rejouable : remplacer, ne pas ajouter

```java
// rejouable
tags.replaceAll(nodeId, tagger.tag(...));

// pas rejouable : une seconde exécution double les étiquettes
tags.addAll(nodeId, tagger.tag(...));
```

Et la tâche elle-même : la marquer terminée **dans la même transaction** que l'écriture des étiquettes.

Si le worker s'arrête entre les deux, la tâche est rejouée et le résultat est identique.

---

## Et si on allait plus loin ?

La conception C tient **dans le store**. Si l'étiquetage devenait très coûteux, on pourrait sortir le worker dans **son propre conteneur** :

- il passe à l'échelle indépendamment des stores
- un seul service d'étiquetage pour tous les stores
- mais il lui faut un accès aux fichiers de chaque store, donc un stockage partagé

C'est le même raisonnement, un niveau au-dessus : on retrouve les composants du level 1.

On ne le fait pas aujourd'hui. On s'assure seulement que rien ne l'empêche.

---

## Variantes pour les projets

**Recherche augmentée (RAG)** sur un store
- Même chaîne : événement → file → worker
- Le worker découpe le texte et calcule des vecteurs au lieu d'étiquettes
- Question à trancher : où stocker les vecteurs ?

**Serveur MCP** exposant un store
- Un agent peut lister, lire et déposer des fichiers
- C'est un nouveau point d'accès, à côté de l'API REST, sur les **mêmes** services
- Question à trancher : au nom de quel utilisateur l'agent agit-il ?

---

<!-- _class: lead -->

# 6. Faire évoluer en confiance avec un agent

---

## Le harnais de l'agent

| Élément | Ce qu'il porte | Quand l'agent le lit | Vu au |
|---|---|---|---|
| `AGENTS.md` | La carte : commandes, dossiers, pièges | Toujours | Level 2 |
| ADR | Les raisons : ce qu'il ne faut pas « simplifier » | Quand il les cherche | Level 3 |
| Doc d'architecture | La règle du jeu : où va le nouveau code | Quand il la cherche | Level 3 |
| Tests | Le garde-fou : ce qui doit rester vrai | Quand il les lance | Level 3 |
| **Skill** | Une **procédure** : comment faire telle tâche ici | **Quand la tâche se présente** | Aujourd'hui |

Ensemble, ils forment le **harnais** de l'agent. Sur la branche `agentique/harness` : `AGENTS.md`, `docs/adr/`, `docs/architecture/`, `.claude/skills/`.

---

<style scoped>section{font-size:23px} pre{font-size:16px}</style>

## Une skill : une procédure chargée à la demande

Une **skill** est un dossier contenant un fichier `SKILL.md` :

```markdown
---
name: ajouter-composant-store
description: À utiliser pour ajouter au store un comportement déclenché par
  ce qui arrive aux fichiers (journal, étiquetage, quota, notification...).
---
# Ajouter un composant au store
1. ...
```

- La **description** est le déclencheur : l'agent ne lit que cette ligne tant que la tâche ne correspond pas
- Le **contenu** n'est chargé que lorsqu'il sert
- Le dossier peut contenir des **scripts** et des fichiers d'exemple

Ce qui servirait rarement alourdirait `AGENTS.md`, lu à chaque fois. Une skill ne coûte rien tant qu'on ne s'en sert pas.

Son emplacement dépend de l'agent utilisé : `.claude/skills/` pour Claude Code.

---

<style scoped>section{font-size:22px} table{font-size:19px} pre{font-size:16px}</style>

## Exemple : ajouter un composant au store

```markdown
## Règle
FileServiceBean.java ne doit pas changer. S'il semble nécessaire de le modifier,
s'arrêter et le signaler.

## Étapes
1. Paquet fr.jayblanc.mbyte.store.<nom> : une interface et son bean.
2. Persistance : entité qui référence un nœud par son identifiant ;
   un NOUVEAU changeSet à la fin de db/changeLog.xml.
3. Listener : @ConsumeEvent(value = NOTIFICATION_TOPIC, blocking = true).
   Pas d'utilisateur connecté. Le même événement peut arriver deux fois.
4. API : une ressource JAX-RS annotée @OnlyOwner, sans règle métier.
5. Test : le listener est asynchrone, attendre le résultat.
6. Lancer les tests avec la skill tester-store.
7. Vérifier : git diff --stat ne contient pas FileServiceBean.java.
```

<span class="small">Extrait de `.claude/skills/ajouter-composant-store/SKILL.md`, branche `agentique/harness`.</span>

C'est la procédure que vous avez suivie **à la main** au TP 3. Chaque ligne est un piège rencontré en cours.

Une bonne skill s'écrit **après** avoir fait la tâche une fois soi-même.

---

<style scoped>section{font-size:22px} table{font-size:19px} pre{font-size:16px}</style>

## Une skill peut embarquer un script

```text
.claude/skills/tester-store/
├── SKILL.md           ← quand et comment s'en servir
└── test-store.sh      ← ce qui est exécuté
```

```bash
.claude/skills/tester-store/test-store.sh -Dtest=FileServiceTest
```

Le script démarre un PostgreSQL jetable, lance les tests du store, puis supprime le conteneur.

- Ce qui est **mécanique** va dans le script : il s'exécute toujours de la même façon
- Ce qui demande du **jugement** reste dans le texte : quand s'en servir, que faire si ça échoue

La description de la skill cite le message d'erreur que rencontre l'agent sans elle (`UnknownHostException db`) : c'est ce qui la déclenche au bon moment.

Le script sert aussi aux humains. Une skill utile est souvent un bout d'**outillage** que le projet n'avait pas.

---

## Ce que le harnais change

Demande : « Ajoute l'étiquetage automatique des fichiers avec un LLM. »

**Sans harnais**, un agent produit le plus souvent la conception A ou B : c'est le chemin le plus court, et rien ne lui dit que c'est un problème.

**Avec harnais**, il lit que les besoins transverses passent par un listener, que les événements partent après le commit, il suit la procédure de la skill et il dispose de tests pour vérifier.

Le harnais ne rend pas l'agent plus intelligent. Il lui donne ce qu'un nouveau collègue aurait appris en une semaine.

---

## Ce qui reste votre travail

- **Choisir la conception** : A, B ou C est une décision d'architecture, pas de code
- **Poser les questions** : 1 000 fichiers ? Deux instances ? En panne ?
- **Relire ce qui compte** : les frontières entre composants, les transactions, les appels externes
- **Écrire ou valider les tests** qui protègent ces décisions

L'agent écrit vite. La question est de savoir **quoi vérifier**.

---

## Ouverture : l'IA pour la qualité du code

La même technologie sert à **relire** autant qu'à écrire.

- **Revue automatique** des demandes de fusion : erreurs de logique, cas oubliés
- **Sécurité** : injections, secrets dans le code, contrôles d'accès manquants
- **Fuites et ressources** : flux non fermés, connexions non rendues, verrous
- **Dépendances** : bibliothèques vulnérables ou abandonnées

À brancher dans la chaîne d'intégration, à côté des tests et de l'analyse statique classique.

---

## Ouverture : ce qu'il faut en attendre

Ce que ça apporte :
- Une relecture **systématique**, sur chaque modification
- Des problèmes transverses qu'un relecteur humain ne voit pas à l'échelle d'un fichier

Ce que ça ne remplace pas :
- Les **tests** : une IA signale un risque, un test prouve un comportement
- Le **jugement** : il y a des faux positifs, et des vrais problèmes non vus
- La **responsabilité** : c'est vous qui fusionnez

Exercice possible sur mByte : le mot de passe de base du store est en clair dans `DockerStoreDescriptor`. Un outil le trouve-t-il ?

---

## Ce qu'il faut retenir du cours

- Un composant : interface, dépendances déclarées, configuration externe, cycle de vie géré, déploiement indépendant
- On le retrouve à trois échelles : conteneur, application, bean
- Ce qui empêche de passer à l'échelle, c'est l'**état caché**
- Une API REST est un **contrat** : ressources, verbes, codes
- Le couplage faible (événements, messages) permet d'**ajouter sans modifier** et d'absorber les pannes
- Avant d'écrire : 1 000 fichiers ? Deux instances ? En panne ?
- Un agent travaille bien dans un projet qui **dit ses règles**, **décrit ses procédures** et les **teste**

---

<!-- _class: lead -->

# Travaux pratiques 4

Intégrer l'étiquetage automatique de bout en bout

Voir `tp.md`
