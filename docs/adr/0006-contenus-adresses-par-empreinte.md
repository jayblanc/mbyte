# ADR 0006 — Les contenus sont adressés par leur empreinte

## Contexte
Les métadonnées d'un fichier (nom, dossier, taille) et son contenu binaire n'ont ni la même taille ni le même cycle de vie.

## Décision
`FileService` gère les métadonnées en base. `DataStore` stocke le contenu sous la clé de son empreinte SHA-256, sur disque. Le nœud ne garde que cette clé.

## Pourquoi
- Deux fichiers identiques ne sont stockés qu'une fois.
- La base reste petite.
- Le stockage du contenu peut être remplacé (stockage objet) sans toucher à l'arborescence.

## Conséquences
- Supprimer un fichier ne permet pas de supprimer son contenu sans vérifier qu'aucun autre nœud ne le référence. `DataStore.delete()` n'est pas implémenté à ce jour.
- Le contenu est sur le disque du conteneur : le store n'est pas multipliable en l'état.
