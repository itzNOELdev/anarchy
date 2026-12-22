#!/bin/bash
set -euo pipefail

options=("MySQL" "PostgreSQL" "Redis" "MongoDB" "MariaDB" "MSSQL")

case "${1:-}" in
detect)
  return_code=1
  if type -P podman >/dev/null 2>&1; then
    podman ps -a --format '{{.Names}}' | grep -Eq '^(mysql8|postgres18|mariadb11|redis|mongodb|mssql)$' && return_code=0
  fi
  exit "$return_code"
  ;;
install)
  shift || true
  if (( $# == 0 )); then
    choices=$(printf "%s\n" "${options[@]}" | gum choose --header "$(anarchy-i18n docker.selectDatabase)") || exit 130
  else
    choices="$*"
  fi
  for db in $choices; do
    echo "Installing $db..."
    case "$db" in
    MySQL) podman run -d --restart unless-stopped -p "127.0.0.1:3306:3306" --name=mysql8 -e MYSQL_ROOT_PASSWORD= -e MYSQL_ALLOW_EMPTY_PASSWORD=true docker.io/library/mysql:8.4 ;;
    PostgreSQL) podman run -d --restart unless-stopped -p "127.0.0.1:5432:5432" --name=postgres18 -e POSTGRES_HOST_AUTH_METHOD=trust docker.io/library/postgres:18 ;;
    MariaDB) podman run -d --restart unless-stopped -p "127.0.0.1:3306:3306" --name=mariadb11 -e MARIADB_ROOT_PASSWORD= -e MARIADB_ALLOW_EMPTY_ROOT_PASSWORD=true docker.io/library/mariadb:11.8 ;;
    Redis) podman run -d --restart unless-stopped -p "127.0.0.1:6379:6379" --name=redis docker.io/library/redis:7 ;;
    MongoDB) podman run -d --restart unless-stopped -p "127.0.0.1:27017:27017" --name=mongodb -e MONGO_INITDB_ROOT_USERNAME=admin -e MONGO_INITDB_ROOT_PASSWORD=admin123 docker.io/library/mongo:noble ;;
    MSSQL) podman run -d --restart unless-stopped -p "127.0.0.1:1433:1433" --name=mssql -e MSSQL_PID=Developer -e ACCEPT_EULA=Y -e "MSSQL_SA_PASSWORD=@dmin123" mcr.microsoft.com/mssql/server:2022-CU12-ubuntu-22.04 ;;
    esac
  done
  ;;
remove)
  if type -P podman >/dev/null 2>&1; then
    echo "Removing Docker DB containers..."
    for db in mysql8 postgres18 mariadb11 redis mongodb mssql; do
      podman rm -f "$db" >/dev/null 2>&1 || true
    done
  fi
  ;;
*)
  echo "Usage: $0 <detect|install|remove>" >&2
  exit 1
  ;;
esac
