# TP 2 — Passage à l'échelle de mByte (2h)

**Objectif** : faire tourner le GUI et le Manager en plusieurs instances derrière Traefik, les observer dans Portainer, provoquer une panne, puis dresser la liste de ce qui empêche de faire la même chose avec un store.

**Problématique à garder en tête** : comment identifier les goulets d'étranglement d'une application au passage à l'échelle ?

## Étape 1 — Portainer comme outil d'observation (15 min)

Ajouter ce service à `docker-compose.yml` :

```yaml
  portainer:
    image: portainer/portainer-ce:lts
    volumes:
      - /var/run/docker.sock:/var/run/docker.sock
      - mbyte.portainer.volume:/data
    networks:
      - mbyte.fr
    labels:
      - "traefik.enable=true"
      - "traefik.docker.network=mbyte.fr"
      - "traefik.http.routers.portainer.rule=Host(`portainer.mbyte.fr`)"
      - "traefik.http.routers.portainer.entrypoints=websecure"
      - "traefik.http.routers.portainer.tls=true"
      - "traefik.http.services.portainer.loadbalancer.server.port=9000"
```

et, dans la section `volumes` :

```yaml
  mbyte.portainer.volume:
    name: mbyte.fr.portainer
```

Démarrer, ouvrir `https://portainer.mbyte.fr`, créer le compte administrateur, retrouver les conteneurs de mByte.

**À noter** : Portainer et le Manager utilisent le même fichier `docker.sock`. Qu'est-ce que cela leur permet de faire ? Qu'est-ce que cela implique pour la sécurité ?

## Étape 2 — Rendre le compose multipliable (25 min)

1. Essayer : `docker compose up -d --scale gui=3`. Lire le message d'erreur.
2. Pour le service `gui`, retirer ce qui impose un conteneur unique (`container_name`, `hostname`, `ipv4_address`).
3. Relancer avec `--scale gui=3`.
4. Dans le tableau de bord de Traefik (`https://proxy.mbyte.fr`) et dans Portainer, vérifier que les trois instances sont derrière le même service.
5. Recharger la page plusieurs fois en suivant les logs (`docker compose logs -f gui`) : qui répond ?

**À noter** :
- Relever les adresses IP des trois instances (`docker network inspect mbyte.fr`). Pourquoi sont-elles en `172.25.128.x` et pas en `172.25.0.x` ? Lire la section `networks` du compose (`ip_range`) : que se passerait-il sans elle si une instance de `gui` démarrait avant Traefik ?
- Pourquoi Traefik, lui, doit-il garder son adresse fixe ? Chercher `172.25.0.2` dans le dépôt.

## Étape 3 — Deux Managers (30 min)

1. Appliquer la même modification au service `manager`, puis `--scale manager=2`. **Garder `extra_hosts`** : il fait désigner `auth.mbyte.fr` par Traefik, seul à parler HTTPS. Sans lui, le nom désigne directement le conteneur Keycloak (alias réseau), qui n'écoute qu'en HTTP sur le port 80, et le Manager ne peut plus valider les jetons.
2. Créer un store depuis la GUI en suivant les logs des deux Managers (`docker compose logs -f manager`).
3. Répondre :
   - Quelle instance a reçu la requête HTTP ? Laquelle a exécuté les tâches ? Est-ce toujours la même ?
   - La GUI a-t-elle affiché la progression à chaque fois ? Refaire l'essai plusieurs fois.
   - Expliquer ce que vous observez à partir de `EventSocket.java`.

## Étape 4 — Casser (20 min)

1. Lancer la création d'un store et **tuer un Manager** pendant l'exécution (`docker kill <conteneur>`).
2. Observer : le process se termine-t-il ? En combien de temps ? Dans quel état est le store ?
3. Regarder la table `process` dans la base `manager` : quel est le statut enregistré ?
4. Tuer maintenant le conteneur `mbyte.db`. Qu'est-ce qui continue de fonctionner ?

## Étape 5 — Et le store ? (20 min)

Sans rien lancer, à partir du code du store et de `CreateDockerStoreTask.java`, dresser la liste de **tout ce qui empêcherait** de faire tourner deux instances d'un même store. Pour chaque point, indiquer le fichier.

| Ce qui bloque | Où dans le code | Pourquoi |
|---|---|---|
| | | |

Garder cette liste : elle sert de point de départ au level 4.

## Volet agentique (15 min, en groupe autour d'un poste équipé)

1. Sans aucun fichier de contexte, demander à l'agent : « Modifie le compose pour pouvoir lancer trois instances du service gui ». Noter ce qu'il fait et ce qu'il casse.
2. Écrire un `AGENTS.md` minimal à la racine (commandes, carte des dossiers, et le piège de l'adresse fixe de Traefik).
3. Annuler les modifications, reposer exactement la même demande. Comparer.

## Bilan (à rendre)

En une demi-page : selon vous, quel est le premier goulet d'étranglement de mByte si le nombre d'utilisateurs est multiplié par 100 ? Justifier par ce que vous avez observé, pas par ce que vous supposez.
