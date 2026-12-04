# ADR 0007 — L'objet métier est exposé, le DTO est l'exception

## Contexte
Une ressource REST peut renvoyer l'entité elle-même ou la recopier dans un objet d'échange (DTO).

## Décision
On expose l'objet métier tant qu'il convient. On ajoute un DTO dès que le protocole a besoin d'un champ supplémentaire, ou qu'une propriété doit rester interne.

## Pourquoi
- Moins de classes et moins de recopie à maintenir.
- Un DTO systématique n'apporte rien quand il est le miroir exact de l'entité.

## Conséquences
- `GET /api/nodes/{id}` renvoie `Node` ; la liste paginée passe par `CollectionDto<NodeDto>` ; la création par `NodeCreateDto`.
- Attention aux entités encore **attachées** au contexte de persistance : une entité renvoyée depuis une méthode transactionnelle peut encore être modifiée en base par celui qui la reçoit.
- Renommer un attribut d'une entité exposée change le format de l'API.
