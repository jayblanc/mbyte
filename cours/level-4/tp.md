# TP 4 — Intégrer l'étiquetage automatique (2h)

**Objectif** : ajouter au store l'étiquetage automatique des fichiers, de bout en bout, selon la conception C vue en cours (listener → file de tâches en base → worker → `Tagger`).

**Contraintes**
- Aucune ligne de `FileServiceBean` modifiée.
- Le TP se fait **sans LLM** : l'implémentation simple du `Tagger` suffit. La version LLM est une option.
- Par groupe de 2 ou 3. À la main ou avec un agent, au choix.

**Problématique à garder en tête** : comment faire évoluer le logiciel en confiance en programmation agentique ?

## Étape 0 — Décider avant d'écrire (15 min)

Sur papier, répondre pour votre groupe :

1. Quelles tables faut-il ? Avec quelles colonnes ?
2. Quels états peut prendre une tâche ? Qui la fait passer de l'un à l'autre ?
3. Que se passe-t-il si le même événement est reçu deux fois ?
4. Que se passe-t-il si le `Tagger` lève une exception ?

Faire valider ces réponses avant de coder.

## Étape 1 — Le Tagger (20 min)

Dans un paquet `fr.jayblanc.mbyte.store.tags` :

1. L'interface `Tagger` : à partir du nom, du type MIME et du texte d'un fichier, renvoyer un ensemble d'étiquettes.
2. Une implémentation simple :
   - une étiquette déduite du type MIME (`image`, `pdf`, `texte`...) ;
   - des étiquettes déduites de mots-clés présents dans le texte (`facture`, `contrat`, `cours`...).
3. Un test unitaire de cette implémentation (sans Quarkus, sans base).

Le texte d'un fichier s'obtient par `DataStore.extract(...)`, déjà utilisé pour l'indexation.

## Étape 2 — La file et le worker (50 min)

1. **Migration Liquibase** : une table pour les tâches, une table pour les étiquettes.
2. **Listener** : sur `file.create`, insérer une tâche en attente. Rien d'autre.
3. **Worker** : une méthode planifiée (voir `@Scheduled` dans `TopologyServiceBean`) qui :
   - prend quelques tâches en attente ;
   - pour chacune, charge le fichier, appelle le `Tagger`, **remplace** les étiquettes du nœud ;
   - marque la tâche terminée dans la **même transaction** ;
   - en cas d'erreur, laisse la tâche en attente et compte la tentative.
4. **Suppression** : sur `file.remove`, supprimer les étiquettes du nœud.

## Étape 3 — L'API (15 min)

`GET /api/nodes/{id}/tags` renvoie les étiquettes d'un fichier.

Que renvoyer si la tâche n'a pas encore été traitée ? Choisir et justifier.

## Étape 4 — Les tests (20 min)

Trois tests, dans l'ordre d'importance :

1. **Bout en bout** : après un dépôt, les étiquettes finissent par apparaître.
2. **Rejouable** : traiter deux fois la même tâche donne les mêmes étiquettes, sans doublon.
3. **Panne** : avec un `Tagger` qui lève une exception, le dépôt réussit, la tâche reste en attente, et elle est traitée quand le `Tagger` remarche.

Pour le troisième, remplacer le `Tagger` dans le test par une implémentation qu'on peut faire échouer à la demande.

## Option — Un Tagger LLM

Une seconde implémentation qui envoie le début du texte à un LLM et lit une liste d'étiquettes en retour. Prévoir un délai maximal et le choix de l'implémentation par une propriété de configuration.

## Volet agentique (pendant le TP, pour les groupes équipés)

Sur la branche `agentique/harness`, le dépôt contient deux skills dans `.claude/skills/` : `ajouter-composant-store` et `tester-store`.

La comparaison se fait sur deux branches du dépôt, `agentique/empty` et `agentique/harness`, qui ne diffèrent que par le harnais (`AGENTS.md`, `docs/architecture/`, `docs/adr/`, `.claude/skills/`). Le protocole, les deux demandes à coller mot pour mot et les grilles à remplir sont dans `comparaison-agentique.md`.

- **Demande A** (statistiques d'usage) : une évolution transverse, où le harnais doit orienter vers un composant et un listener.
- **Demande B** (quota) : une évolution qui ne peut pas passer par un listener. On regarde si l'agent s'en aperçoit.

La moitié des groupes équipés travaille sur `agentique/empty`, l'autre sur `agentique/harness`. Dix minutes de mise en commun en fin de séance, grilles à l'appui.

### Écrire sa propre skill (15 min, en fin de TP)

La skill `ajouter-composant-store` décrit un composant branché par un listener. Elle ne dit rien de la **file de tâches** que vous venez de construire.

1. Écrire une skill `ajouter-traitement-asynchrone` à partir de ce que vous avez fait : la table des tâches, le worker planifié, le traitement rejouable, la tâche marquée terminée dans la même transaction, le test de panne.
2. Soigner la **description** : dans quelles situations un agent doit-il la charger ? Dans lesquelles ne doit-il pas ?
3. L'essayer : sur une branche propre, demander à l'agent une fonctionnalité voisine (par exemple « calcule une vignette pour chaque image déposée ») et regarder s'il la charge et s'il la suit.

Pour les groupes sans agent : écrire la skill quand même. C'est un exercice de synthèse, et elle se relit comme une fiche de procédure.

## Bilan (à rendre)

Le code, les tests, et une page :

1. Votre fonctionnalité tient-elle avec deux instances du store sur la même base ? Qu'est-ce qui manque encore dans le store pour que ce soit vrai de tout le reste ?
2. Qu'avez-vous dû relire ou corriger dans le code produit par l'agent, et qu'est-ce qui vous a permis de le voir ?
