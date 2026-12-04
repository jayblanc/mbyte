# TP 1 — Prise en main de mByte (2h)

**Objectif** : faire tourner une instance locale de mByte, y créer un store, puis exécuter ce store dans une JVM locale en mode débogage pendant que les autres composants restent dans Docker.

Le détail des commandes d'installation est dans le `README.md` à la racine du dépôt.

## Étape 0 — Outils (à faire avant la séance si possible)

- Linux (ou WSL2), git, clé SSH déposée sur le GitLab de l'université
- Docker et Docker Compose
- Java 21 et Maven (ou le wrapper `./mvnw`)
- Un IDE Java (IntelliJ recommandé)

Vérification :

```bash
docker run --rm hello-world
java -version
```

## Étape 1 — Démarrer l'application (40 min)

1. Cloner le dépôt.
2. Résolution de noms : faire pointer `*.mbyte.fr` vers `127.0.0.1` (`/etc/hosts` ou dnsmasq, voir README).
3. Créer les répertoires de travail `/var/mbyte/db` et `/var/mbyte/stores`.
4. Construire les modules et leurs images :

   ```bash
   mvn clean install -Dquarkus.container-image.build=true -DskipTests
   ```

5. Démarrer :

   ```bash
   docker compose up --build
   ```

6. Ouvrir `https://www.mbyte.fr`, créer un compte, créer un store, y déposer un fichier.

**À observer et à noter**

- Combien de conteneurs tournent avant la création du store ? Et après ? (`docker ps`)
- Lesquels n'apparaissent pas dans `docker-compose.yml` ? Qui les a créés ?
- Dans le tableau de bord Traefik, retrouver la route de votre store.
- Dans Consul (`https://registry.mbyte.fr`), retrouver votre store.

## Étape 2 — Lire l'assemblage (20 min)

Pour le service `manager` de `docker-compose.yml`, retrouver les cinq caractéristiques d'un composant vues en cours :

| Caractéristique | Où dans le fichier ? |
|---|---|
| Interface fournie | |
| Dépendances explicites | |
| Configuration externe | |
| Cycle de vie | |
| Unité de déploiement | |

Faire le même exercice pour le service `keycloak`. Qu'est-ce qui change ? Qu'est-ce qui est identique ?

## Étape 3 — Le store dans une JVM locale (45 min)

Le principe est celui décrit pour le manager dans `DEPLOY_LOCAL_MANAGER.md` : on lance un composant depuis les sources, en le branchant sur les conteneurs restants par leurs adresses IP.

1. Lancer le store en mode dev, branché sur la base `storedev`, Keycloak et Consul du compose :

   ```bash
   ./mvnw -f store quarkus:dev \
     -Dquarkus.http.port=8089 \
     -Dquarkus.oidc.auth-server-url=http://172.25.0.5/realms/mbyte \
     -Dquarkus.datasource.jdbc.url=jdbc:postgresql://172.25.0.4:5432/storedev \
     -Dstore.topology.host=172.25.0.3 \
     -Dstore.auth.owner=<votre identifiant>
   ```

2. Vérifier que le store répond : `http://localhost:8089/q/health`.
3. Lancer une GUI locale branchée sur ce store. La GUI de Docker (`https://www.mbyte.fr`) n'appelle que les stores de Docker : elle ne voit pas le vôtre. Dans un second terminal :

   ```bash
   cd gui
   npm install
   VITE_API_MANAGER_BASE_URL=http://172.25.0.6:8080 \
   VITE_API_STORE_BASE_URL=http://localhost:8089 \
   VITE_OIDC_AUTHORITY=https://auth.mbyte.fr/realms/mbyte \
   VITE_OIDC_CLIENT_ID=mbyte-local-gui \
   VITE_OIDC_SCOPE="openid profile email" \
   npm run dev
   ```

   Ouvrir `http://localhost:5173` et se connecter avec le compte de l'étape 1.
4. Dans l'IDE, attacher un débogueur distant (« Remote JVM Debug ») sur le port **5005**, ouvert par défaut en mode dev.
5. Poser un point d'arrêt dans `FileServiceBean.add(...)`, créer un dossier depuis la GUI locale, puis avancer pas à pas.

Ce store local est vide : il utilise la base `storedev`, pas celle du store créé à l'étape 1.

> Les étapes 1 et 3 tiennent en une commande : `bash .claude/skills/mbyte-run/mbyte.sh dev store <votre identifiant>` (le débogueur est alors sur le port **5006**). Faites-les à la main une première fois pour voir ce que le script branche, puis utilisez-le pour la suite. Voir `.claude/skills/mbyte-run/README.md`.

**À observer et à noter** (on expliquera ces observations au level 3)

- Quelle est la classe réelle de l'objet `datastore` ? Cherchez dans le code qui fait `new DataStoreBean(...)`.
- Dans la pile d'appels, repérer ce qui se trouve entre le point d'accès REST et votre point d'arrêt. D'où vient ce code ?
- Modifier un message de log, sauvegarder, relancer une requête : que s'est-il passé sans redémarrage ?

## Étape 4 — Bilan (15 min)

Répondre par écrit, en quelques lignes :

1. Quels composants de mByte pourriez-vous remplacer par un autre produit sans toucher au code Java ? Pourquoi ?
2. Qu'a-t-il fallu changer dans le code du store pour le faire tourner hors de Docker ?
3. Si deux utilisateurs créent chacun un store, qu'est-ce qui est partagé entre eux et qu'est-ce qui ne l'est pas ?

Ces réponses servent de point de départ au level 2.
