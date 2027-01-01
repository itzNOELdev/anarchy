#!/bin/bash
set -euo pipefail

# What Reynard made carries this label, so a container or volume of somebody's own
# that has the same name is left alone. The databases are in named volumes, which
# outlive the containers: installing one again finds its data.
label="org.reynard.docker-db"

run_db() {
  local name=$1 directory=$2
  shift 2
  podman volume create --ignore --label "$label" "reynard-$name" >/dev/null
  podman run -d --restart unless-stopped --name "$name" --label "$label" -v "reynard-$name:$directory" "$@"
}

containers() {
  type -P podman >/dev/null 2>&1 && podman ps -aq --filter "label=$label"
}

options=("MySQL" "PostgreSQL" "Redis" "MongoDB" "MariaDB" "MSSQL")

case "${1:-}" in
detect)
  [[ -n $(containers) ]]
  ;;
install)
  shift || true
  if (( $# == 0 )); then
    choices=$(printf "%s\n" "${options[@]}" | gum choose --header "$(reynard-i18n docker.selectDatabase)") || exit 130
  else
    choices="$*"
  fi
  for db in $choices; do
    echo "Installing $db..."
    case "$db" in
    MySQL) run_db mysql8 /var/lib/mysql -p "127.0.0.1:3306:3306" -e MYSQL_ROOT_PASSWORD= -e MYSQL_ALLOW_EMPTY_PASSWORD=true docker.io/library/mysql:8.4 ;;
    PostgreSQL) run_db postgres18 /var/lib/postgresql -p "127.0.0.1:5432:5432" -e POSTGRES_HOST_AUTH_METHOD=trust docker.io/library/postgres:18 ;;
    MariaDB) run_db mariadb11 /var/lib/mysql -p "127.0.0.1:3306:3306" -e MARIADB_ROOT_PASSWORD= -e MARIADB_ALLOW_EMPTY_ROOT_PASSWORD=true docker.io/library/mariadb:11.8 ;;
    Redis) run_db redis /data -p "127.0.0.1:6379:6379" docker.io/library/redis:7 ;;
    MongoDB) run_db mongodb /data/db -p "127.0.0.1:27017:27017" -e MONGO_INITDB_ROOT_USERNAME=admin -e MONGO_INITDB_ROOT_PASSWORD=admin123 docker.io/library/mongo:noble ;;
    MSSQL) run_db mssql /var/opt/mssql -p "127.0.0.1:1433:1433" -e MSSQL_PID=Developer -e ACCEPT_EULA=Y -e "MSSQL_SA_PASSWORD=@dmin123" mcr.microsoft.com/mssql/server:2022-CU12-ubuntu-22.04 ;;
    esac
  done
  # Podman has no daemon to start them again after a reboot; this does, at login.
  systemctl --user enable podman-restart.service
  ;;
remove)
  echo "Removing Docker DB containers..."
  # -v takes only the volumes without a name.
  containers | xargs -r podman rm -fv
  ;;
data)
  podman volume ls --filter "label=$label" --format '{{.Mountpoint}}'
  ;;
*)
  echo "Usage: $0 <detect|install|remove|data>" >&2
  exit 1
  ;;
esac
