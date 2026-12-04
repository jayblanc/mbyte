# ADR 0004 — Un besoin transverse est un composant branché par un listener

## Contexte
Indexer, journaliser, étiqueter, compter : ces besoins réagissent à ce qui arrive aux fichiers sans faire partie de la gestion des fichiers.

## Décision
Chacun est réalisé par un composant à part (son paquet, son interface, son bean) qui écoute les événements. `FileServiceBean` n'est pas modifié et ne connaît aucun de ces composants.

## Pourquoi
- On ajoute une fonctionnalité sans risquer de casser le dépôt de fichiers.
- Un composant peut être retiré ou remplacé seul.
- Le service de fichiers reste lisible.

## Conséquences
- Le traitement est asynchrone : son résultat arrive un peu après l'opération.
- Un traitement long ou qui dépend d'un service externe n'est pas fait dans le listener : le listener enregistre une tâche, un traitement planifié et rejouable la reprend.
- **Limite** : un besoin qui doit pouvoir *refuser* l'opération (un quota, par exemple) n'est pas transverse au sens de cette décision. Il ne peut pas passer par un événement publié après coup.
