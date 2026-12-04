# mbyte-run

Une skill pour agent de programmation, et un script, qui lancent mByte en local : toute la pile dans Docker, ou un composant sorti de Docker pour le modifier à chaud et le déboguer.

Ce dossier contient trois fichiers :

| Fichier | Pour qui | Rôle |
|---|---|---|
| `README.md` | vous | cette page |
| `SKILL.md` | l'agent | quand utiliser le script, dans quel ordre, quels pièges éviter |
| `mbyte.sh` | les deux | les commandes elles-mêmes |

## Deux façons de s'en servir

**Avec un agent** (Claude Code ou un autre qui lit `.claude/skills/`). Demander en langage courant :

- « démarre mByte »
- « lance le store de rajesh en mode dev »
- « sors le manager de Docker, je veux y mettre un point d'arrêt »
- « pourquoi la GUI ne joint plus mon store ? »

L'agent charge la skill et appelle le script.

**Sans agent.** Le script se suffit à lui-même :

```bash
bash .claude/skills/mbyte-run/mbyte.sh help
```

Pour raccourcir les commandes, un alias dans `~/.bashrc` (à adapter au chemin du dépôt) :

```bash
alias mbyte='bash ~/mbyte/.claude/skills/mbyte-run/mbyte.sh'
```

La suite de cette page écrit `mbyte.sh <commande>` pour `bash .claude/skills/mbyte-run/mbyte.sh <commande>`. Le script peut être appelé depuis n'importe quel dossier du dépôt.

## Prérequis

- **Linux**, avec Docker et Docker Compose.
- **Java 21**. Maven n'est pas nécessaire pour le mode dev (le script utilise `./mvnw`), mais il l'est pour `build`.
- **Node.js et npm**, pour la gui locale.
- **`*.mbyte.fr` résolu vers `127.0.0.1`** (`/etc/hosts` ou dnsmasq) et les répertoires `/var/mbyte/db` et `/var/mbyte/stores`. Le `README.md` à la racine du dépôt détaille ces deux points.

`mbyte.sh check` contrôle tout cela et indique quoi corriger.

## Première mise en route

```bash
mbyte.sh check   # prérequis : Docker, Java 21, DNS, /var/mbyte, images
mbyte.sh build   # plusieurs minutes la première fois
mbyte.sh up      # démarre la pile et attend Keycloak
```

Puis ouvrir `https://www.mbyte.fr`, créer un compte et créer un store. Le navigateur signale un certificat inconnu : il est signé par l'autorité locale `provisioning/certs/ca.crt`, à accepter ou à importer.

## Toutes les commandes

| Commande | Effet |
|---|---|
| `check` | Vérifie les prérequis et indique la correction pour chaque point manquant |
| `build [manager\|store\|gui]` | Construit les modules et leurs images Docker (tous, ou un seul) |
| `up` | Démarre la pile Docker, attend que Keycloak réponde, affiche l'état |
| `stop` | Arrête la pile, les conteneurs de stores et la gui locale. Rien n'est supprimé |
| `status` | Conteneurs du compose, conteneurs de stores, points d'accès, composants hors Docker |
| `logs <service> [n]` | Les `n` dernières lignes d'un service du compose (100 par défaut) |
| `dev manager` | Manager hors Docker, avec la gui locale |
| `dev store <identifiant>` | Store hors Docker, avec la gui locale |
| `dev gui` | Gui seule hors Docker, au premier plan |
| `restore <manager\|gui>` | Remet le conteneur du composant en service |
| `redeploy <manager\|store\|gui>` | Reconstruit l'image et recrée le conteneur |

Les services acceptés par `logs` sont ceux de `docker-compose.yml`. Pour un conteneur de store : `docker logs mbyte.fr.<identifiant>.store`.

## Travailler sur un composant

Sortir un composant de Docker permet le rechargement à chaud et le débogage pas à pas. Les autres composants restent dans Docker.

| Je travaille sur | Commande | Port | Débogueur |
|---|---|---|---|
| le manager | `mbyte.sh dev manager` | 8088 | 5005 |
| le store | `mbyte.sh dev store <identifiant>` | 8089 | 5006 |
| la gui | `mbyte.sh dev gui` | 5173 | celui du navigateur |

La pile Docker doit tourner (`up`). Chaque commande `dev` occupe son terminal jusqu'à `Ctrl+C` : il faut un terminal par composant. Manager et store peuvent tourner hors Docker en même temps, lancés dans n'importe quel ordre.

Trois choses à savoir :

1. **Ouvrir `http://localhost:5173`, pas `https://www.mbyte.fr`.** La gui de Docker ne connaît que le manager et les stores de Docker. `dev manager` et `dev store` lancent donc aussi une gui locale, en tâche de fond, réglée sur ce qui tourne hors Docker. Elle est relancée à chaque composant lancé ou arrêté, et s'arrête quand il ne reste plus rien hors Docker. Son journal est dans `gui/target/gui-dev.log`.
2. **Le rechargement se fait à la requête suivante.** Après une modification Java, Quarkus recompile quand il reçoit une requête HTTP, pas à la sauvegarde. La ligne `Live reload total time` dans le terminal le confirme. Pour la gui, Vite met à jour le navigateur dès la sauvegarde.
3. **Le store en dev n'est pas votre store Docker.** Il utilise la base `storedev` et le dossier `/tmp/mbyte-dev` : vous n'y retrouverez pas les fichiers déposés dans le store créé par le manager. L'`<identifiant>` est celui du compte Keycloak avec lequel vous vous connecterez ; un autre compte sera refusé par le store.

### Exemple : un point d'arrêt dans le store

```bash
mbyte.sh up
mbyte.sh dev store rajesh        # attendre la ligne « Listening on: http://localhost:8089 »
```

1. Dans IntelliJ : *Run › Edit Configurations › + › Remote JVM Debug*, hôte `localhost`, port `5006`, puis *Debug*.
2. Poser un point d'arrêt dans `FileServiceBean.add(...)`.
3. Ouvrir `http://localhost:5173`, se connecter en tant que `rajesh`, ouvrir le store et créer un dossier : l'exécution s'arrête sur le point d'arrêt.
4. `Ctrl+C` dans le terminal pour arrêter le store. La gui locale s'arrête aussi.

Pour le manager, la démarche est la même avec `dev manager` et le port `5005`.

### Revenir à Docker

`Ctrl+C` arrête le composant local. Le store n'a rien à remettre en place. Le conteneur du manager, lui, reste arrêté :

```bash
mbyte.sh restore manager
```

Pour faire tourner dans Docker le code que vous venez de modifier :

```bash
mbyte.sh redeploy manager
```

Pour le store, `redeploy store` reconstruit l'image, mais un store déjà créé garde son ancien conteneur : le supprimer avec `docker rm -f mbyte.fr.<identifiant>.store`, puis redémarrer le store depuis la gui. Ses fichiers et sa base sont dans des volumes et ne sont pas perdus.

## Ce que fait le script

Un composant lancé hors Docker tourne sur l'hôte et rejoint les conteneurs par leurs adresses IP fixes, celles du réseau `mbyte.fr` déclaré dans `docker-compose.yml`. Les noms `db`, `consul` ou `auth` n'existent qu'à l'intérieur de ce réseau.

| Composant | Dans Docker | Hors Docker |
|---|---|---|
| Traefik | `172.25.0.2`, ports 80, 443 et 8080 de l'hôte | |
| Consul | `172.25.0.3:8500`, `https://registry.mbyte.fr` | |
| PostgreSQL | `172.25.0.4:5432` (bases `manager`, `keycloak`, `storedev`) | |
| Keycloak | `172.25.0.5`, `https://auth.mbyte.fr` | |
| Manager | `172.25.0.6:8080`, `https://manager.mbyte.fr` | `localhost:8088` |
| Gui | `172.25.0.7`, `https://www.mbyte.fr` | `localhost:5173` |
| Store | adresse variable, `https://<identifiant>.s.mbyte.fr` | `localhost:8089` |

`dev manager` équivaut à :

```bash
docker compose stop manager
cd manager && ./mvnw quarkus:dev \
  -Ddebug=5005 \
  -Dquarkus.http.port=8088 \
  -Dquarkus.oidc.auth-server-url=http://172.25.0.5/realms/mbyte \
  -Dquarkus.datasource.jdbc.url=jdbc:postgresql://172.25.0.4:5432/manager \
  -Dmanager.topology.host=172.25.0.3 -Dmanager.topology.port=8500
```

`dev store rajesh` équivaut à :

```bash
cd store && ./mvnw quarkus:dev \
  -Ddebug=5006 \
  -Dquarkus.http.port=8089 \
  -Dquarkus.oidc.auth-server-url=http://172.25.0.5/realms/mbyte \
  -Dquarkus.datasource.jdbc.url=jdbc:postgresql://172.25.0.4:5432/storedev \
  -Dstore.topology.host=172.25.0.3 -Dstore.topology.port=8500 \
  -Dstore.auth.owner=rajesh
```

La gui locale est lancée ainsi. Les deux premières variables dépendent de ce qui tourne hors Docker : si le manager est resté dans Docker, la première vaut `http://172.25.0.6:8080` ; sans store local, la seconde est absente et la gui appelle les stores de Docker.

```bash
cd gui
VITE_API_MANAGER_BASE_URL=http://localhost:8088 \
VITE_API_STORE_BASE_URL=http://localhost:8089 \
VITE_OIDC_AUTHORITY=https://auth.mbyte.fr/realms/mbyte \
VITE_OIDC_CLIENT_ID=mbyte-local-gui \
VITE_OIDC_SCOPE="openid profile email" \
npm run dev -- --port 5173 --strictPort
```

Trois choix qui ne sont pas évidents :

- **Le manager est sur 8088, pas 8080.** Traefik publie déjà le port 8080 de l'hôte.
- **Le store a son débogueur sur 5006.** Le manager garde le port par défaut 5005 ; les deux peuvent ainsi tourner ensemble.
- **Le client OIDC est `mbyte-local-gui`.** C'est le seul que Keycloak autorise à rediriger vers `http://localhost:5173`. Le fichier `gui/.env` du dépôt vise `mbyte-gui`, réservé à `https://www.mbyte.fr` : un `npm run dev` lancé à la main sans ces variables échoue à la connexion.

Les guides `DEPLOY_LOCAL_MANAGER.md` et `DEPLOY_LOCAL_GUI.md`, à la racine du dépôt, décrivent ces mêmes étapes faites à la main.

## En cas de problème

Commencer par `mbyte.sh status` : il montre ce qui tourne et ce qui répond.

| Symptôme | Cause et remède |
|---|---|
| `Keycloak ne répond pas` au lancement d'un `dev` | La pile Docker est arrêtée : `mbyte.sh up`. |
| `Port 8080 seems to be in use` | Un manager lancé à la main sur 8080, port déjà publié par Traefik. Utiliser `dev manager`, ou le port 8088. |
| `le port 8088 est déjà utilisé` (ou 8089) | Le composant tourne déjà dans un autre terminal. |
| `Address already in use` au retour du conteneur du manager | Un store créé pendant que le manager était hors Docker a pris son adresse. `restore manager` gère ce cas ; ne pas utiliser `docker compose up -d manager` directement. |
| La connexion échoue dans la gui locale, Keycloak refuse la redirection | La gui a été lancée à la main avec le `.env` du dépôt. La relancer avec `mbyte.sh dev gui`. |
| La gui locale appelle le mauvais manager ou le mauvais store | Un composant a été lancé ou arrêté sans passer par le script. Relancer `mbyte.sh dev gui`. |
| Erreur CORS dans le navigateur sur `<identifiant>.s.mbyte.fr` | Ce n'est pas du CORS : le conteneur du store n'existe plus et Traefik répond 404 sans en-têtes. Le vérifier avec `status`. |
| La modification Java n'est pas prise en compte | Quarkus recharge à la requête suivante : rafraîchir la page, ou `curl -s localhost:8088/q/health`. |
| Le débogueur ne s'attache pas | Vérifier le port : 5005 pour le manager, 5006 pour le store. |
| `UnknownHostException: db` ou `consul` | Le composant a été lancé sans les options du script. |
| La gui locale n'a pas démarré | Lire `gui/target/gui-dev.log`. |
| `docker compose down` échoue sur le réseau | Des conteneurs de stores y sont attachés. Utiliser `mbyte.sh stop`. |

## Limites

- **Linux uniquement.** Le script joint les conteneurs par leur adresse IP, ce que macOS et Windows ne permettent pas.
- **Un seul store hors Docker à la fois**, sur le port 8089.
- **La gui locale n'affiche qu'un store local.** Quand un store tourne hors Docker, elle lui envoie tous les appels de store, quel que soit le compte connecté.
- **Ports et adresses sont ceux de `docker-compose.yml`.** Si le compose change, les constantes en tête de `mbyte.sh` sont à reprendre.

## Modifier la skill

- Une nouvelle commande ou une nouvelle option va dans `mbyte.sh`, puis dans le tableau de `SKILL.md` et dans celui de cette page.
- Un nouveau piège rencontré va dans le tableau « Pièges » de `SKILL.md` : c'est ce que l'agent lit avant d'agir.
- Le champ `description` de `SKILL.md` décide du moment où l'agent charge la skill. Il doit décrire les situations et les symptômes, pas le contenu.
