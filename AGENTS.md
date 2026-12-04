# mByte

Clone de Google Drive conçu pour l'enseignement des architectures à composants et du passage à l'échelle. Chaque utilisateur obtient **son propre store** (une instance dédiée, avec sa base), créé à la demande par le Manager.

## Carte du dépôt

| Dossier | Rôle |
|---|---|
| `manager/` | Service Quarkus. Gère les utilisateurs et leurs stores ; crée les conteneurs des stores via l'API Docker. |
| `store/` | Service Quarkus. Fichiers et dossiers **d'un** utilisateur. |
| `gui/` | Application web React, parle au Manager et au store. |
| `auth/`, `keycloak-theme/` | Image et thème Keycloak (fournisseur d'identité OIDC). |
| `provisioning/` | Configuration Traefik, certificats locaux, realm Keycloak, `init.sql`. |
| `docker-compose.yml` | Assemblage de l'ensemble (hors stores, créés dynamiquement). |
| `docs/architecture/` | Comment c'est construit. **À lire avant de modifier le code.** |
| `docs/adr/` | Pourquoi c'est construit ainsi. **À lire avant de « simplifier ».** |

## Construire et lancer

```bash
mvn clean install -Dquarkus.container-image.build=true -DskipTests   # modules + images Docker
docker compose up --build                                             # tout l'environnement
./mvnw -f manager test                                                # tests du Manager (base H2 embarquée)
.claude/skills/tester-store/test-store.sh [-Dtest=...]                # tests du store (PostgreSQL jetable)
```

Les tests du store **ne démarrent pas** avec un simple `mvn test` : ils ont besoin d'un PostgreSQL. Utiliser le script ci-dessus.

## Règles de travail

- Un nouveau besoin transverse dans le store = **un nouveau composant branché par un listener**. Ne pas modifier `FileServiceBean` pour cela (ADR 0004).
- Les événements sont publiés **après le commit** de la transaction (ADR 0003). Ne pas publier directement depuis une méthode métier.
- Schéma de base : uniquement par un **nouveau** `changeSet` Liquibase en fin de `db/changeLog.xml`. Ne jamais modifier un `changeSet` existant.
- Pas de relation JPA vers `Node` : on référence un nœud par son identifiant (ADR 0005).
- Une ressource REST traduit HTTP en appels de service, sans règle métier. Exposer l'objet métier tant qu'il convient ; ajouter un DTO seulement si le protocole demande un champ de plus ou s'il faut cacher une propriété (ADR 0007).
- Chaque fichier Java commence par l'en-tête de `LICENSE_HEADER.txt`.
- Toute modification de comportement vient avec un test.

## Pièges connus

- `172.25.0.2` (Traefik) est une adresse fixe utilisée par les services (`trusted-proxies`, `extra_hosts`) : ne pas la changer sans mettre à jour ces références.
- Dans un listener (`@ConsumeEvent`), il n'y a pas d'utilisateur connecté, et l'accès à la base exige `blocking = true`.
- `DataStoreBean.delete()` n'est pas implémenté : la suppression et le remplacement d'un fichier échouent.
- `StatusResourceTest` (store) échoue hors du compose : il a besoin de Keycloak.

## Ne pas toucher sans demander

- `provisioning/certs/` et `provisioning/mbyte-realm.json`.
- Les `changeSet` Liquibase existants.
