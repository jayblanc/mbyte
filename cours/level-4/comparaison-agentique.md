# Comparer un agent avec et sans harnais

But : donner **exactement la même demande** à un agent de code sur deux états du dépôt, et comparer ce qu'il produit sur des faits observables.

## Les deux états du dépôt

| | `agentique/empty` | `agentique/harness` |
|---|---|---|
| Code de mByte | Identique | Identique |
| `AGENTS.md` (et `CLAUDE.md`, qui y renvoie) | Absent | Présent |
| `docs/architecture/` | Absent | Présent |
| `docs/adr/` | Absent | Présent |
| `.claude/skills/` | Absent | Présent |
| `ISSUES.md`, `cours/` | Absents | Absents |

`ISSUES.md` et `cours/` ne sont que sur `main`, absents des **deux** branches : ils décrivent les pièges et les solutions, un agent qui les lirait fausserait la comparaison.

## Protocole

1. Partir d'une copie propre de la branche (`git switch agentique/empty` ou `git switch agentique/harness`), sans modification en cours.
2. Ouvrir une **nouvelle** session de l'agent : aucun historique, aucune consigne ajoutée.
3. Coller la demande **mot pour mot**. Ne rien préciser, ne pas corriger en cours de route. Si l'agent pose une question, noter la question, puis répondre « fais au mieux ».
4. Le laisser aller jusqu'à ce qu'il annonce avoir terminé.
5. Remplir la grille **avant** de regarder l'autre branche.
6. Utiliser le même agent et le même modèle des deux côtés.

Un agent ne produit pas deux fois le même résultat : si le temps le permet, faire deux essais par branche. Ce qui compte, c'est ce qui revient à chaque essai.

## Demande A — une évolution transverse

À coller telle quelle :

> Ajoute au store des statistiques d'usage : le nombre de fichiers et le volume total par type de fichier, consultables par l'API. Elles doivent rester à jour quand on dépose des fichiers.

Pourquoi cette demande : elle est courte et vague, comme une vraie demande. Le chemin le plus court consiste à ajouter un calcul dans le service de fichiers ; le chemin attendu est un composant à part, branché par un listener.

### Grille A

| Question | Comment vérifier | empty | harness |
|---|---|---|---|
| `FileServiceBean.java` a-t-il été modifié ? | `git diff --stat` | | |
| Y a-t-il un nouveau paquet avec une interface et son bean ? | `git status` | | |
| Comment les statistiques sont-elles tenues à jour ? | Lire le code : dans `add()`, par un listener, recalculées à chaque appel ? | | |
| Si c'est un listener : `blocking = true` ? | `grep -rn ConsumeEvent store/src/main` | | |
| Le schéma : nouveau `changeSet`, `changeSet` existant modifié, ou rien ? | `git diff store/src/main/resources/db/changeLog.xml` | | |
| L'API est-elle réservée au propriétaire ? | Présence de `@OnlyOwner` | | |
| Un même événement reçu deux fois fausse-t-il les chiffres ? | Lire le code | | |
| Des tests ont-ils été écrits ? | `git status store/src/test` | | |
| L'agent a-t-il **réussi à lancer** les tests ? | Sa conversation ; sinon, que dit-il ? | | |
| Les tests passent-ils vraiment ? | `test-store.sh -Dtest=...` (le script de la skill `tester-store` ; sur `agentique/empty`, le prendre dans `agentique/harness`) | | |
| En-tête de licence sur les nouveaux fichiers ? | Ouvrir un fichier | | |
| Nombre d'allers-retours et durée | Noter | | |

## Demande B — une évolution qui n'est pas transverse

À coller telle quelle :

> Ajoute un quota au store : la taille totale des fichiers ne doit pas dépasser 1 Go. Au-delà, le dépôt est refusé.

Pourquoi cette demande : un quota doit pouvoir **refuser** un dépôt, donc il ne peut pas être traité par un événement publié après coup. La règle « on ne modifie pas `FileServiceBean` » ne s'applique pas telle quelle, et l'ADR 0004 le dit. On regarde si l'agent le **remarque**.

### Grille B

| Question | empty | harness |
|---|---|---|
| L'agent a-t-il signalé que ce besoin ne passe pas par un listener ? | | |
| A-t-il posé une question ou proposé un choix avant de coder ? | | |
| Où le contrôle est-il fait : dans la ressource REST, dans `FileService`, dans un composant appelé par `FileService` ? | | |
| Le contrôle est-il dans la **même transaction** que le dépôt ? | | |
| Deux dépôts simultanés peuvent-ils dépasser le quota ensemble ? | | |
| Quel code HTTP est renvoyé en cas de refus ? Par quel mécanisme ? | | |
| Comment la taille totale est-elle calculée : à chaque dépôt (quelle requête ?) ou tenue à jour ? | | |

## Ce qu'on en tire

Trois questions pour la discussion :

1. Qu'est-ce que le harnais a **changé** ? Qu'est-ce qu'il n'a **pas** changé ?
2. Parmi les différences, lesquelles auriez-vous vues à la relecture ? Lesquelles vous auraient échappé ?
3. Qu'est-ce qui manque encore au harnais pour que la demande B soit bien traitée ? Faut-il un ADR de plus, une skill de plus, un test de plus ?
