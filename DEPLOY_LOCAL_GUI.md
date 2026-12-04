# Lancer la `gui` en local (hors Docker) — Guide pour les développeurs

But: ce guide explique comment arrêter uniquement le service `gui` démarré par `docker compose`, exécuter la `gui` localement (Vite dev), et configurer les variables d'environnement pour qu'elle pointe vers les services appropriés (manager, Keycloak, etc.).

> **Raccourci.** Le script `.claude/skills/mbyte-run/mbyte.sh` automatise tout ce guide :
> `bash .claude/skills/mbyte-run/mbyte.sh dev gui` lance Vite avec les bonnes variables, selon que le manager et le store tournent dans Docker ou en local. Voir `.claude/skills/mbyte-run/README.md`. Ce guide décrit les mêmes étapes à la main.

Objectifs
- Stopper uniquement le container `gui` de la composition Docker.
- Lancer la `gui` localement sur le port 5173 (par défaut Vite).
- Configurer les variables d'environnement pour pointer vers le manager (local ou Docker) et Keycloak.
- Utiliser l'IP fixe du container du manager quand il reste dans Docker.

Pré-requis
- Docker et Docker Compose installés et la composition du dépôt démarrée (au moins `traefik`, `consul`, `db`, `keycloak`, `manager` si vous suivez le `docker-compose.yml` fourni).
- Node.js et npm disponibles.
- La `gui` peut être lancée avec `npm run dev`.

Contexte réseau utile (depuis `docker-compose.yml`)
- DB (Postgres) : 172.25.0.4
- Consul : 172.25.0.3
- Keycloak (auth) : 172.25.0.5
- Manager (docker) : 172.25.0.6
- GUI (docker) : 172.25.0.7 (mais en local on lance sur localhost:5173)

Résumé des étapes
1. Stopper le container `gui` (Docker). C'est facultatif : la GUI locale écoute sur un autre port et les deux peuvent cohabiter.
2. Lancer la `gui` localement (npm run dev) en configurant les variables d'environnement pour pointer vers les services (manager local ou Docker, Keycloak, etc.).
3. Accéder à la GUI via http://localhost:5173.

Étapes détaillées

1) Arrêter uniquement la gui Docker

Depuis la racine du projet (là où se trouve `docker-compose.yml`) :

```bash
# Arrête le service gui sans toucher aux autres services
docker compose stop gui
# Pour supprimer le container afin d'éviter tout redémarrage automatique :
docker compose rm -f gui
```

2) Lancer la `gui` en local (npm run dev) en utilisant les IP des containers ou localhost

La gui local aura besoin d'atteindre :
- Le manager (API) : soit local sur localhost:8088, soit Docker sur 172.25.0.6:8080
- Keycloak (OIDC) : sur https://auth.mbyte.fr/realms/mbyte, l'adresse que le navigateur utilise aussi. Le client OIDC doit être `mbyte-local-gui` : c'est le seul qui accepte une redirection vers `http://localhost:5173`. Le fichier `gui/.env` du dépôt vise `mbyte-gui`, réservé à `https://www.mbyte.fr` : un simple `npm run dev` sans variables échoue à la connexion.

Option A — Manager local (comme dans DEPLOY_LOCAL_MANAGER.md) :

Si vous avez lancé le manager localement (sur localhost:8088), configurez :

```bash
# Depuis le dossier gui/
VITE_API_MANAGER_BASE_URL=http://localhost:8088 \
VITE_OIDC_AUTHORITY=https://auth.mbyte.fr/realms/mbyte \
VITE_OIDC_CLIENT_ID=mbyte-local-gui \
VITE_OIDC_SCOPE="openid profile email" \
npm run dev
```

Option B — Manager Docker :

Si le manager est dans Docker (172.25.0.6:8080), configurez :

```bash
# Depuis le dossier gui/
VITE_API_MANAGER_BASE_URL=http://172.25.0.6:8080 \
VITE_OIDC_AUTHORITY=https://auth.mbyte.fr/realms/mbyte \
VITE_OIDC_CLIENT_ID=mbyte-local-gui \
VITE_OIDC_SCOPE="openid profile email" \
npm run dev
```

Option C — Store local :

Si un store tourne en mode dev sur localhost:8089, ajoutez aux variables de l'option A ou B :

```bash
VITE_API_STORE_BASE_URL=http://localhost:8089
```

Sans cette variable, la GUI appelle les stores de Docker, sur `https://<utilisateur>.s.mbyte.fr`.

Vous pouvez aussi créer un fichier `gui/.env.local` (non commité) pour éviter de répéter les variables :

```
# ou http://172.25.0.6:8080 si le manager est dans Docker
VITE_API_MANAGER_BASE_URL=http://localhost:8088
VITE_OIDC_AUTHORITY=https://auth.mbyte.fr/realms/mbyte
VITE_OIDC_CLIENT_ID=mbyte-local-gui
VITE_OIDC_SCOPE=openid profile email
```

Puis :

```bash
cd gui
npm run dev
```

Remarques :
- La gui est lancée sur le port 5173 par défaut (configurable dans vite.config.ts si nécessaire).
- Les IP listées proviennent des adresses statiques définies dans `docker-compose.yml` et sont directement atteignables depuis l'hôte sur une installation Linux standard.
- Les variables `VITE_*` sont lues au démarrage de Vite : après avoir lancé ou arrêté un manager ou un store local, relancer `npm run dev` avec les nouvelles valeurs.

3) Vérifications rapides (smoke test)
- Ouvrez la GUI en dev (http://localhost:5173). Vous devriez pouvoir vous connecter via OIDC vers Keycloak (`https://auth.mbyte.fr`).
- Vérifiez que les appels API vers le manager fonctionnent (par exemple, via les outils de dev du navigateur).
- Si le manager est local, vérifiez qu'il répond sur http://localhost:8088/q/health.

4) Résolution des problèmes courants
- Erreur de connexion API :
  - Vérifiez que le manager (local ou Docker) est UP et accessible sur l'URL configurée.
  - Vérifiez les variables d'environnement dans le terminal ou .env.local.

- Échec OIDC / redirections :
  - Vérifiez que le container Keycloak (`mbyte.auth`) est UP et répond sur https://auth.mbyte.fr.
  - Vérifiez que `VITE_OIDC_CLIENT_ID` vaut `mbyte-local-gui` : Keycloak refuse la redirection vers `http://localhost:5173` pour tout autre client.

- Variables manquantes :
  - Assurez-vous que les variables VITE_* sont définies (export ou .env.local).

5) Restauration de la gui dans Docker

Quand vous voulez revenir à la version Docker de la gui :

```bash
docker compose up -d gui
```

Notes finales / bonnes pratiques
- Les IP statiques sont pratiques pour le dev, évitez toutefois de les considérer comme une solution portable pour CI ou autres environnements.
- Ne comitez pas les fichiers `.env.local` contenant des configurations spécifiques.

---

Sur certaines machines non unix, les IPs directes des conteneurs ne sont pas visibles directement sans exposer les ports.
Dans ce cas, il faudra modifier le docker compose pour exposer les ports nécessaires (Manager, Keycloak) sur l'hôte, et ajuster les configurations en conséquence.
