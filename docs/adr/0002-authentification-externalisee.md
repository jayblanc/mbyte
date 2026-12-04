# ADR 0002 — Authentification externalisée par OIDC

## Contexte
Une seule interface web appelle le Manager puis le store de l'utilisateur, sur des domaines différents. Les stores sont créés à la volée.

## Décision
Aucun service ne gère de compte ni de session. L'authentification est confiée à Keycloak (OpenID Connect). La GUI obtient un jeton et le présente à chaque appel ; Manager et store le vérifient.

## Pourquoi
- Une identité unique, reconnue par tous les services, y compris ceux créés à l'instant.
- Des services sans état d'authentification, donc multipliables.
- Le mot de passe n'est saisi que chez le fournisseur d'identité.

## Conséquences
- Un nouveau store n'a besoin que de faire confiance à Keycloak et de connaître son propriétaire (`store.auth.owner`).
- Keycloak est un point de défaillance unique, d'autant que chaque jeton est vérifié par un appel (`verify-access-token-with-user-info=true`).
- Un traitement asynchrone (listener, tâche) n'a pas d'utilisateur connecté.
