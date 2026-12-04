# ADR 0003 — Les événements sont publiés après le commit

## Contexte
`FileService` signale les créations et suppressions. Des listeners y réagissent (indexation, journalisation).

## Décision
`NotificationService` met les événements en attente pendant la transaction et ne les publie que si elle est validée. Le Manager applique la même règle à la mise en file de ses tâches.

## Pourquoi
- Un listener ne doit jamais voir une donnée qui sera annulée.
- Un listener ne doit pas lire la base avant que la donnée y soit visible.
- L'échec d'un listener ne doit pas faire échouer l'opération de l'utilisateur.

## Conséquences
- Un listener ne s'exécute pas dans la transaction du métier : il ouvre la sienne.
- Ne **pas** « simplifier » en publiant directement dans `notify()` ou dans la méthode métier.
- Entre le commit et la publication, rien n'est garanti : si la JVM s'arrête, l'événement est perdu. Un traitement qui ne doit rien manquer s'appuie sur une table en base, pas sur le seul événement.
