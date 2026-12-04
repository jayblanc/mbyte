# ADR 0005 — Pas de relation JPA vers `Node`

## Contexte
L'arborescence est stockée en liste d'adjacence. Un dossier peut contenir des dizaines de milliers d'éléments.

## Décision
Un nœud porte l'identifiant de son parent dans un champ `String`. Il n'y a ni `@ManyToOne` vers le parent, ni collection d'enfants. Toute autre entité référence un nœud par son identifiant.

## Pourquoi
- Chaque requête est écrite explicitement dans le service : aucune requête cachée.
- Impossible de charger un sous-arbre par accident.
- Pas de réécriture d'une collection à chaque ajout.
- L'entité reste petite et indépendante.

## Conséquences
- La cohérence (parent existant, nom unique dans un dossier, dossier vide avant suppression) est de la responsabilité de `FileService`.
- Pas de navigation `node.getParent()` : on passe par le service.
- Remonter le chemin d'un nœud coûte une requête par niveau.
