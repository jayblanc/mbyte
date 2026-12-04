#!/usr/bin/env bash
# Pilote mByte en local : pile Docker complète, ou un composant hors Docker en rechargement à chaud.
# Usage : bash .claude/skills/mbyte-run/mbyte.sh <commande> [arguments]   (voir `help`)
set -uo pipefail
ROOT="$(git -C "$(dirname "$0")" rev-parse --show-toplevel)"
cd "$ROOT" || exit 1

# Adresses fixes du réseau Docker `mbyte.fr` (docker-compose.yml), joignables depuis l'hôte sous Linux.
IP_CONSUL=172.25.0.3
IP_DB=172.25.0.4
IP_KEYCLOAK=172.25.0.5
IP_MANAGER=172.25.0.6
# Ports des composants lancés hors Docker. Le 8080 de l'hôte est pris par Traefik : ne pas l'utiliser.
PORT_MANAGER=8088
PORT_STORE=8089
PORT_GUI=5173
DEBUG_MANAGER=5005
DEBUG_STORE=5006
ISSUER=https://auth.mbyte.fr/realms/mbyte

die() { echo "ERREUR : $*" >&2; exit 1; }
code() { curl -sk -m 5 -o /dev/null -w '%{http_code}' "$1" 2>/dev/null; }
listening() { ss -ltn 2>/dev/null | grep -q ":$1 "; }
line() { printf '  %-34s %s\n' "$1" "$2"; }

GUI_LOG="$ROOT/gui/target/gui-dev.log"

# Arrête un processus et tous ses descendants (mvnw lance Maven, qui lance la JVM de dev).
kill_tree() {
  local p
  for p in $(pgrep -P "$1" 2>/dev/null); do kill_tree "$p"; done
  kill "$1" 2>/dev/null
}

gui_stop() {
  local pid
  pid=$(ss -ltnp 2>/dev/null | grep ":$PORT_GUI " | grep -o 'pid=[0-9]*' | head -1 | cut -d= -f2)
  [ -n "$pid" ] || return 0
  kill -- "-$(ps -o pgid= -p "$pid" | tr -d ' ')" 2>/dev/null || kill "$pid" 2>/dev/null
  for _ in $(seq 1 20); do listening $PORT_GUI || break; sleep 0.25; done
}

# Les variables VITE_* sont lues au démarrage de Vite : on les fixe ici selon ce qui tourne hors Docker.
# $1 : composant en cours de lancement (pas encore joignable), ou vide.
gui_env() {
  local manager_url="http://$IP_MANAGER:8080"
  if [ "${1:-}" = manager ] || [ "$(code http://localhost:$PORT_MANAGER/q/health)" = 200 ]; then
    manager_url="http://localhost:$PORT_MANAGER"
  fi
  export VITE_API_MANAGER_BASE_URL="$manager_url"
  export VITE_OIDC_AUTHORITY="$ISSUER"
  export VITE_OIDC_CLIENT_ID=mbyte-local-gui
  export VITE_OIDC_SCOPE="openid profile email"
  unset VITE_API_STORE_BASE_URL
  if [ "${1:-}" = store ] || [ "$(code http://localhost:$PORT_STORE/q/health)" = 200 ]; then
    export VITE_API_STORE_BASE_URL="http://localhost:$PORT_STORE"
  fi
  echo ">>> gui sur http://localhost:$PORT_GUI"
  echo "    manager : $manager_url"
  echo "    store   : ${VITE_API_STORE_BASE_URL:-stores Docker (https://<utilisateur>.s.mbyte.fr)}"
}

# Met la gui locale en accord avec les composants hors Docker : la (re)lance en tâche de fond s'il y en a
# un, l'arrête sinon. Un manager ou un store hors Docker n'est joignable que par cette gui.
gui_sync() {
  local launching="${1:-}"
  gui_stop
  if [ -z "$launching" ] \
     && [ "$(code http://localhost:$PORT_MANAGER/q/health)" != 200 ] \
     && [ "$(code http://localhost:$PORT_STORE/q/health)" != 200 ]; then
    echo ">>> plus de composant hors Docker : gui locale arrêtée, utiliser https://www.mbyte.fr"
    return 0
  fi
  gui_env "$launching"
  ( cd gui || exit 1
    [ -d node_modules ] || npm install >/dev/null 2>&1
    mkdir -p target
    setsid nohup npm run dev -- --port $PORT_GUI --strictPort > "$GUI_LOG" 2>&1 < /dev/null & )
  for _ in $(seq 1 40); do listening $PORT_GUI && break; sleep 0.25; done
  listening $PORT_GUI && echo "    (tâche de fond, journal : ${GUI_LOG#"$ROOT"/})" \
    || echo "ATTENTION : la gui locale n'a pas démarré, voir ${GUI_LOG#"$ROOT"/}" >&2
}

# Lance un composant Quarkus au premier plan avec la gui locale, et remet la gui en accord à l'arrêt.
run_quarkus() {
  local comp="$1"; shift
  gui_sync "$comp"
  ( cd "$comp" && exec ./mvnw quarkus:dev "$@" ) &
  local child=$!
  trap 'kill_tree '"$child" INT TERM
  wait $child; wait $child 2>/dev/null
  trap - INT TERM
  echo ">>> $comp hors Docker arrêté"
  gui_sync
  if [ "$comp" = manager ]; then echo ">>> le conteneur du manager est toujours arrêté : mbyte.sh restore manager"; fi
}

need_stack() {
  [ "$(code http://$IP_KEYCLOAK/realms/mbyte)" = 200 ] \
    || die "Keycloak ne répond pas sur $IP_KEYCLOAK. Lancer d'abord : mbyte.sh up"
}

cmd_check() {
  local ok=0
  command -v docker >/dev/null && docker info >/dev/null 2>&1 && line docker OK || { line docker "ABSENT ou démon injoignable"; ok=1; }
  java -version 2>&1 | grep -q '"21' && line "java 21" OK || { line "java 21" "ABSENT (version : $(java -version 2>&1 | head -1))"; ok=1; }
  command -v node >/dev/null && line node "$(node -v)" || line node "absent (nécessaire seulement pour : dev gui)"
  for h in www auth manager registry test.s; do
    getent hosts $h.mbyte.fr | grep -q '^127\.0\.0\.1' && line "DNS $h.mbyte.fr" OK \
      || { line "DNS $h.mbyte.fr" "NON RÉSOLU vers 127.0.0.1 (voir README : /etc/hosts ou dnsmasq)"; ok=1; }
  done
  for d in /var/mbyte/db /var/mbyte/stores; do
    [ -d $d ] && line $d OK || { line $d "ABSENT : sudo mkdir -p $d && sudo chmod -R 777 /var/mbyte"; ok=1; }
  done
  for i in manager store gui; do
    docker image inspect mbyte/$i:26.2-SNAPSHOT >/dev/null 2>&1 && line "image mbyte/$i" OK \
      || { line "image mbyte/$i" "ABSENTE : mbyte.sh build"; ok=1; }
  done
  return $ok
}

cmd_build() {
  local args=(-q install -Dquarkus.container-image.build=true -DskipTests)
  [ $# -gt 0 ] && args+=(-pl "$1")
  mvn "${args[@]}" || die "construction Maven en échec"
  docker images --format '  {{.Repository}}:{{.Tag}}  ({{.CreatedSince}})' | grep mbyte/
}

cmd_up() {
  docker compose up -d --build || die "docker compose up en échec"
  printf 'Attente de Keycloak'
  for _ in $(seq 1 60); do [ "$(code $ISSUER/.well-known/openid-configuration)" = 200 ] && break; printf .; sleep 3; done
  echo
  cmd_status
}

cmd_stop() {
  local stores
  stores=$(docker ps -q --filter 'name=^mbyte\.fr\.')
  # shellcheck disable=SC2086
  [ -n "$stores" ] && docker stop $stores >/dev/null && echo "Conteneurs de stores arrêtés."
  gui_stop
  docker compose stop
}

cmd_status() {
  echo "Conteneurs du compose :"
  docker compose ps -a --format '  {{.Name}}\t{{.Status}}' | column -t -s $'\t' | sed 's/^/  /'
  echo "Conteneurs de stores (créés par le manager) :"
  docker ps -a --filter 'name=^mbyte\.fr\.' --format '  {{.Names}}\t{{.Status}}' | column -t -s $'\t' | sed 's/^/  /'
  echo "Points d'accès (code HTTP, 000 = injoignable) :"
  line "https://www.mbyte.fr" "$(code https://www.mbyte.fr)"
  line "https://auth.mbyte.fr (Keycloak)" "$(code $ISSUER)"
  line "https://manager.mbyte.fr/q/health" "$(code https://manager.mbyte.fr/q/health)"
  line "https://registry.mbyte.fr (Consul)" "$(code https://registry.mbyte.fr/v1/status/leader)"
  echo "Composants hors Docker :"
  line "manager  localhost:$PORT_MANAGER" "$(code http://localhost:$PORT_MANAGER/q/health)"
  line "store    localhost:$PORT_STORE" "$(code http://localhost:$PORT_STORE/q/health)"
  line "gui      localhost:$PORT_GUI" "$(code http://localhost:$PORT_GUI/)"
}

cmd_logs() { [ $# -ge 1 ] || die "usage : logs <service du compose>"; docker compose logs --tail "${2:-100}" "$1"; }

# Lance un composant au premier plan, hors Docker. S'arrête avec Ctrl+C (ou en tuant le processus).
cmd_dev() {
  local comp="${1:-}"
  need_stack
  case "$comp" in
    manager)
      listening $PORT_MANAGER && die "le port $PORT_MANAGER est déjà utilisé (manager déjà lancé ?)"
      docker compose stop manager
      echo ">>> manager sur http://localhost:$PORT_MANAGER — débogueur sur $DEBUG_MANAGER"
      run_quarkus manager \
        -Ddebug=$DEBUG_MANAGER \
        -Dquarkus.http.port=$PORT_MANAGER \
        -Dquarkus.oidc.auth-server-url=http://$IP_KEYCLOAK/realms/mbyte \
        -Dquarkus.datasource.jdbc.url=jdbc:postgresql://$IP_DB:5432/manager \
        -Dmanager.topology.host=$IP_CONSUL -Dmanager.topology.port=8500
      ;;
    store)
      local owner="${2:-}"
      [ -n "$owner" ] || die "usage : dev store <identifiant Keycloak du propriétaire>"
      listening $PORT_STORE && die "le port $PORT_STORE est déjà utilisé (store déjà lancé ?)"
      echo ">>> store de '$owner' sur http://localhost:$PORT_STORE — débogueur sur $DEBUG_STORE — base storedev"
      run_quarkus store \
        -Ddebug=$DEBUG_STORE \
        -Dquarkus.http.port=$PORT_STORE \
        -Dquarkus.oidc.auth-server-url=http://$IP_KEYCLOAK/realms/mbyte \
        -Dquarkus.datasource.jdbc.url=jdbc:postgresql://$IP_DB:5432/storedev \
        -Dstore.topology.host=$IP_CONSUL -Dstore.topology.port=8500 \
        -Dstore.auth.owner="$owner"
      ;;
    gui)
      gui_stop   # remplace la gui lancée en tâche de fond par dev manager / dev store
      gui_env
      cd gui || exit 1
      [ -d node_modules ] || npm install || die "npm install en échec"
      exec npm run dev -- --port $PORT_GUI --strictPort
      ;;
    *) die "usage : dev <manager|store|gui> [propriétaire du store]" ;;
  esac
}

# Reconstruit l'image d'un composant et remet son conteneur en service.
cmd_redeploy() {
  local comp="${1:-}"
  case "$comp" in
    manager|gui)
      cmd_build "$comp" && docker compose up -d --force-recreate "$comp" ;;
    store)
      cmd_build store
      echo "Image du store reconstruite. Un store existant garde son ancien conteneur :"
      echo "  docker rm -f mbyte.fr.<utilisateur>.store   puis redémarrer le store depuis la GUI."
      ;;
    *) die "usage : redeploy <manager|store|gui>" ;;
  esac
}

cmd_restore() {
  case "${1:-}" in
    manager|gui)
      if docker compose up -d "$1"; then [ "$1" = manager ] && gui_sync; return 0; fi
      # Un store créé pendant que le composant était hors Docker a pu prendre son adresse IP fixe :
      # on arrête les stores, on remet le composant, on relance les stores (ils reçoivent une autre adresse).
      local stores
      stores=$(docker ps -q --filter 'name=^mbyte\.fr\.')
      [ -n "$stores" ] || die "impossible de remettre $1 en service (voir l'erreur ci-dessus)"
      echo "Adresse IP de $1 occupée par un conteneur de store : libération."
      # shellcheck disable=SC2086
      docker stop $stores >/dev/null && docker compose up -d "$1" && docker start $stores >/dev/null \
        && echo "$1 remis en service, stores relancés."
      [ "$1" = manager ] && gui_sync ;;
    *) die "usage : restore <manager|gui>  (le store hors Docker n'a pas de conteneur à remettre)" ;;
  esac
}

cmd_help() {
  cat <<'EOF'
mbyte.sh check                  vérifie les prérequis (docker, java, DNS, répertoires, images)
mbyte.sh build [module]         construit les modules et leurs images (tous, ou manager|store|gui)
mbyte.sh up                     démarre la pile Docker et attend Keycloak
mbyte.sh stop                   arrête la pile et les conteneurs de stores (rien n'est supprimé)
mbyte.sh status                 conteneurs, points d'accès, composants hors Docker
mbyte.sh logs <service> [n]     dernières lignes d'un service du compose
mbyte.sh dev manager            manager hors Docker (arrête son conteneur), port 8088, débogueur 5005
mbyte.sh dev store <owner>      store hors Docker, port 8089, débogueur 5006, base storedev
                                (ces deux commandes lancent aussi la gui locale, en tâche de fond)
mbyte.sh dev gui                gui seule hors Docker avec Vite, port 5173, au premier plan
mbyte.sh restore <manager|gui>  remet le conteneur du composant en service
mbyte.sh redeploy <composant>   reconstruit l'image et recrée le conteneur
EOF
}

c="${1:-help}"; shift || true
case "$c" in
  check|build|up|stop|status|logs|dev|redeploy|restore|help) "cmd_$c" "$@" ;;
  *) cmd_help; exit 1 ;;
esac
