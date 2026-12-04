---
name: mbyte-run
description: À utiliser pour démarrer, arrêter ou inspecter mByte en local avec Docker Compose, ou pour lancer le manager, le store ou la gui hors Docker en rechargement à chaud (quarkus:dev, Vite) et y attacher un débogueur. Aussi quand un composant local n'arrive pas à joindre Keycloak, la base ou Consul, quand le port 8080 est « déjà utilisé », ou quand un conteneur refuse de redémarrer avec « Address already in use ».
---

# Lancer et piloter mByte en local

Tout passe par le script `mbyte.sh` de ce dossier, à lancer depuis n'importe où dans le dépôt :

```bash
bash .claude/skills/mbyte-run/mbyte.sh <commande>
```

| Commande | Effet |
|---|---|
| `check` | Vérifie les prérequis : Docker, Java 21, résolution de `*.mbyte.fr`, `/var/mbyte`, images |
| `build [manager\|store\|gui]` | Construit les modules et leurs images Docker |
| `up` | Démarre la pile et attend que Keycloak réponde |
| `stop` | Arrête la pile et les conteneurs de stores, sans rien supprimer |
| `status` | État des conteneurs, des points d'accès et des composants hors Docker |
| `logs <service> [n]` | Dernières lignes d'un service du compose |
| `dev manager` | Manager hors Docker : port **8088**, débogueur **5005** |
| `dev store <propriétaire>` | Store hors Docker : port **8089**, débogueur **5006**, base `storedev` |
| `dev gui` | Gui hors Docker avec Vite : port **5173** |
| `restore <manager\|gui>` | Remet le conteneur du composant en service |
| `redeploy <composant>` | Reconstruit l'image et recrée le conteneur |

## Première mise en route

```bash
bash .claude/skills/mbyte-run/mbyte.sh check   # corriger ce qui est signalé
bash .claude/skills/mbyte-run/mbyte.sh build   # plusieurs minutes la première fois
bash .claude/skills/mbyte-run/mbyte.sh up
```

L'application est sur `https://www.mbyte.fr`. Le certificat est signé par l'autorité locale `provisioning/certs/ca.crt` ; avec `curl`, ajouter `-k`.

## Un composant hors Docker

Les commandes `dev` occupent le terminal jusqu'à leur arrêt : **les lancer en tâche de fond**, puis attendre la ligne `Listening on` (Quarkus) ou `ready in` (Vite) dans leur sortie avant de continuer. La pile Docker doit tourner (`up`) : le composant local se branche sur Keycloak, PostgreSQL et Consul par leurs adresses IP fixes.

**Ordre de lancement : manager et store d'abord, gui en dernier.** La gui choisit ses adresses au démarrage, selon ce qui répond à ce moment-là. Si on lance ou arrête un manager ou un store local ensuite, il faut relancer la gui.

| Je veux travailler sur | Lancer | Ouvrir |
|---|---|---|
| le manager | `dev manager` puis `dev gui` | `http://localhost:5173` |
| le store | `dev store <propriétaire>` puis `dev gui` | `http://localhost:5173` |
| la gui seule | `dev gui` | `http://localhost:5173` |

La gui de Docker (`https://www.mbyte.fr`) appelle toujours le manager et les stores de Docker : pour atteindre un manager ou un store local, il faut la gui locale.

Le `<propriétaire>` du store est l'identifiant Keycloak de l'utilisateur qui se connectera. Ce store local est indépendant des stores créés par le manager : il utilise la base `storedev` et range ses fichiers dans `/tmp/mbyte-dev`.

### Rechargement à chaud

- **Manager et store** : modifier un fichier source suffit. Quarkus recompile et redémarre à la **requête HTTP suivante** (`Live reload total time` dans la sortie), pas à la sauvegarde. Pour forcer : `curl -s localhost:8088/q/health`.
- **Gui** : Vite pousse la modification dans le navigateur à la sauvegarde.

### Vérifier qu'un composant local répond

```bash
curl -s localhost:8088/q/health        # manager
curl -s localhost:8089/q/health        # store
curl -s -o /dev/null -w '%{http_code}\n' localhost:8088/api/status   # 401 sans jeton : normal
```

Une URL inconnue (par exemple `localhost:8088/x`) renvoie en mode dev la liste des points d'accès REST.

### Revenir à Docker

Arrêter le processus local, puis `restore manager` ou `restore gui`. Pour faire tourner dans Docker le code modifié : `redeploy <composant>`.

## Pièges

| Symptôme | Cause et remède |
|---|---|
| `Port 8080 seems to be in use` | Traefik publie le 8080 de l'hôte. Le manager local est sur 8088, contrairement à ce qu'indique `DEPLOY_LOCAL_MANAGER.md`. |
| `Address already in use` au retour d'un conteneur | Un store créé pendant que le manager ou la gui était hors Docker a pris son adresse IP fixe. `restore` gère ce cas (arrêt des stores, retour du composant, relance des stores). |
| Connexion refusée dans la gui locale, erreur de redirection Keycloak | Seul le client `mbyte-local-gui` accepte `http://localhost:5173`. Le script le sélectionne ; ne pas lancer `npm run dev` à la main avec le `.env` du dépôt, qui vise `mbyte-gui`. |
| La gui locale appelle le mauvais manager ou le mauvais store | Elle a été lancée avant eux : la relancer. |
| Deux composants Quarkus en dev, le second ne démarre pas son débogueur | Le port 5005 est pris. Le script donne 5006 au store. |
| `UnknownHostException: db` ou `consul` | Le composant a été lancé sans les options du script : les noms `db`, `consul`, `auth` n'existent que dans le réseau Docker. |
| Un store garde l'ancien code après `redeploy store` | Son conteneur existe déjà : `docker rm -f mbyte.fr.<utilisateur>.store`, puis redémarrer le store depuis la gui. |
| Adresses `172.25.0.x` injoignables | Hors Linux, les IP des conteneurs ne sont pas routées depuis l'hôte : il faut publier les ports dans `docker-compose.yml`. |

## Repères

- Conteneurs du compose : `mbyte.proxy`, `mbyte.registry`, `mbyte.db`, `mbyte.auth`, `mbyte.manager`, `mbyte.gui`.
- Conteneurs d'un store, créés par le manager et absents du compose : `mbyte.fr.<utilisateur>.store` et `mbyte.fr.<utilisateur>.db`. Adresse : `https://<utilisateur>.s.mbyte.fr`.
- Adresses fixes : Consul `172.25.0.3`, PostgreSQL `172.25.0.4`, Keycloak `172.25.0.5`, manager `172.25.0.6`, gui `172.25.0.7`.
- Consul : `https://registry.mbyte.fr`. Console Keycloak : `https://auth.mbyte.fr` (`admin` / `password`).
- Ne pas utiliser `docker compose down` tant que des stores existent : ils sont attachés au réseau `mbyte.fr`, qui ne peut alors pas être supprimé. Utiliser `stop`.
