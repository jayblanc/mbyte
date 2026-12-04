# Lancer le `manager` en local (hors Docker) — Guide pour les développeurs

But: ce guide explique comment arrêter uniquement le service `manager` démarré par `docker compose`, exécuter le `manager` localement (IntelliJ ou Maven / Quarkus dev), et configurer la GUI en mode développement pour qu'elle pointe vers ce `manager` local.

> **Raccourci.** Le script `.claude/skills/mbyte-run/mbyte.sh` automatise tout ce guide :
> `bash .claude/skills/mbyte-run/mbyte.sh dev manager` arrête le conteneur, lance le manager en local avec les bonnes options et démarre la GUI locale. Voir `.claude/skills/mbyte-run/README.md`. Ce guide décrit les mêmes étapes à la main.

Objectifs
- Stopper uniquement le container `manager` de la composition Docker.
- Lancer le `manager` localement sur le port 8088. Le port 8080 de l'hôte n'est pas disponible : Traefik le publie pour son tableau de bord.
- Faire en sorte que la GUI (vite) utilise `http://localhost:8088` comme `VITE_API_MANAGER_BASE_URL`.
- Utiliser les IP fixes des containers Docker pour DB, Keycloak et Consul (pas besoin de modifier `/etc/hosts`).

Pré-requis
- Docker et Docker Compose installés et la composition du dépôt démarrée (au moins `traefik`, `consul`, `db`, `keycloak` si vous suivez le `docker-compose.yml` fourni).
- Maven (ou la wrapper `./mvnw`) disponible.
- IntelliJ (ou un IDE capable d'exécuter une configuration Maven).
- La GUI doit être lancée en local (suivez `DEPLOY_LOCAL_GUI.md`) pour qu'elle pointe vers le manager local.

Contexte réseau utile (depuis `docker-compose.yml`)
- DB (Postgres) : 172.25.0.4
- Consul : 172.25.0.3
- Keycloak (auth) : 172.25.0.5
- Manager (docker) : 172.25.0.6 (mais en local on lance sur localhost:8088)

Résumé des étapes
1. Stopper seulement le container `manager` (Docker).
2. Lancer le `manager` localement (IntelliJ / Maven) en pointant la configuration vers les IP des containers Docker (DB, Keycloak, Consul).
3. Lancer la GUI en local avec `VITE_API_MANAGER_BASE_URL=http://localhost:8088` (voir `DEPLOY_LOCAL_GUI.md`).

Étapes détaillées

1) Arrêter uniquement le manager Docker

Depuis la racine du projet (là où se trouve `docker-compose.yml`) :

```bash
# Arrête le service manager sans toucher aux autres services
docker compose stop manager
# Pour supprimer le container afin d'éviter tout redémarrage automatique :
docker compose rm -s -f manager
```

2) Lancer le `manager` en local (IntelliJ / Maven) en utilisant les IP des containers

Le manager local aura besoin d'atteindre :
- la base Postgres sur 172.25.0.4:5432
- Keycloak (OIDC) sur http://172.25.0.5/realms/mbyte
- Consul sur 172.25.0.3:8500 (topology)

Option A — Ligne de commande (Maven Quarkus dev) :

```bash
# Depuis la racine du projet
./mvnw -f manager quarkus:dev \
  -Dquarkus.http.port=8088 \
  -Dquarkus.oidc.auth-server-url=http://172.25.0.5/realms/mbyte \
  -Dquarkus.datasource.jdbc.url=jdbc:postgresql://172.25.0.4:5432/manager \
  -Dquarkus.datasource.username=mbyte \
  -Dquarkus.datasource.password=password \
  -Dmanager.topology.host=172.25.0.3 \
  -Dmanager.topology.port=8500
```

Option B — IntelliJ (Run/Debug configuration)
- Importez le module Maven `manager` dans IntelliJ si nécessaire.
- Créez une nouvelle configuration `Maven` :
  - Working directory : `<repo>/manager`
  - Command line : `quarkus:dev`
  - Env/VM options :
    - `-Dquarkus.http.port=8088`
    - `-Dquarkus.oidc.auth-server-url=http://172.25.0.5/realms/mbyte`
    - `-Dquarkus.datasource.jdbc.url=jdbc:postgresql://172.25.0.4:5432/manager`
    - `-Dquarkus.datasource.username=mbyte`
    - `-Dquarkus.datasource.password=password`
    - `-Dmanager.topology.host=172.25.0.3`
    - `-Dmanager.topology.port=8500`

Remarques :
- Le manager est lancé sur le port 8088 : avec 8080, Quarkus s'arrête sur `Port 8080 seems to be in use`, ce port étant publié par Traefik.
- Le mode dev ouvre un débogueur sur le port 5005 : dans l'IDE, créer une configuration « Remote JVM Debug » sur `localhost:5005`. Si un store tourne aussi en mode dev, donner à l'un des deux un autre port avec `-Ddebug=5006`.
- Une modification du code est rechargée à la requête HTTP suivante, pas à la sauvegarde.
- Les IP listées proviennent des adresses statiques définies dans `docker-compose.yml` et sont directement atteignables depuis l'hôte sur une installation Linux standard.

3) Lancer la GUI en local

La GUI de Docker (`https://www.mbyte.fr`) continue d'appeler `https://manager.mbyte.fr`, donc le conteneur arrêté : elle ne voit pas le manager local. Il faut une GUI locale.

Suivez le guide `DEPLOY_LOCAL_GUI.md` (option A) pour la lancer, avec `VITE_API_MANAGER_BASE_URL=http://localhost:8088` (manager local), `VITE_OIDC_AUTHORITY=https://auth.mbyte.fr/realms/mbyte` et `VITE_OIDC_CLIENT_ID=mbyte-local-gui`.

4) Vérifications rapides (smoke test)
- Ouvrez la GUI en dev (par défaut http://localhost:5173). Vous devriez pouvoir démarrer la connexion OIDC vers Keycloak (`https://auth.mbyte.fr`).
- Vérifiez l'endpoint health du manager local :

```
http://localhost:8088/q/health
```

- Vérifiez l'API métier :

```
http://localhost:8088/api/status
```

5) Résolution des problèmes courants
- Connexion DB refusée :
  - Vérifiez que le container Postgres (`mbyte.db`) est UP et accessible sur 172.25.0.4:5432.
  - Vérifiez que la base `manager` existe (le script `provisioning/init.sql` peut créer les schémas nécessaires).

- Échec OIDC / redirections :
  - Vérifiez que le container Keycloak (`mbyte.auth`) est UP et répond sur 172.25.0.5.
  - Vérifiez la configuration du realm / client dans l'import (`auth/mbyte-realm.json` apprécié dans l'image Keycloak).

- La GUI se plaint que `VITE_API_MANAGER_BASE_URL` est manquant :
  - Assurez-vous de configurer la variable comme indiqué dans `DEPLOY_LOCAL_GUI.md` (section 2).

6) Restauration du manager dans Docker

Quand vous voulez revenir à la version Docker du manager :

```bash
docker compose up -d manager
```

Si la commande échoue avec `Address already in use`, un store créé pendant que le manager était hors Docker a pris son adresse `172.25.0.6`. Arrêter les conteneurs de stores (`docker stop $(docker ps -q --filter 'name=^mbyte\.fr\.')`), relancer le manager, puis redémarrer les stores. `mbyte.sh restore manager` fait cet enchaînement.

Notes finales / bonnes pratiques
- Les IP statiques sont pratiques pour le dev, évitez toutefois de les considérer comme une solution portable pour CI ou autres environnements.
- Ne comitez pas les fichiers `.env.local` contenant des secrets.

---

Sur certaines machines non unix, les IPs directes des conteneurs ne sont pas visibles directement sans exposer les ports.
Dans ce cas, il faudra modifier le docker compose pour exposer les ports nécessaires (DB, Keycloak, Consul) sur l'hôte, et ajuster les configurations en conséquence.
