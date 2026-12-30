#!/usr/bin/env bash
# Starts a throwaway MariaDB server owned by the current user and prints the DB_* variables for it.
# Nothing is installed as a service and no existing server is touched; the data lives in the given directory.
#
# Usage: eval "$(bash disposable-mariadb.sh <empty directory> <port> <database> [more databases])"
# The variables select the first database. Stop it with: kill "$(cat <directory>/mysqld.pid)"
set -Eeuo pipefail
PATH="$PATH:/usr/sbin"

if [[ $# -lt 3 ]]; then
  echo "Usage: disposable-mariadb.sh <empty directory> <port> <database> [more databases]" >&2
  exit 2
fi
directory="$1" port="$2"
shift 2
[[ "$port" =~ ^[0-9]+$ ]] || { echo "Invalid port." >&2; exit 2; }
for database in "$@"; do
  [[ "$database" =~ ^[a-z0-9_]+$ ]] || { echo "Invalid database name." >&2; exit 2; }
done
mkdir -p "$directory"
directory="$(cd "$directory" && pwd)"
if [[ -n "$(ls -A "$directory")" ]]; then
  echo "The directory is not empty." >&2
  exit 2
fi
user="$(id -un)"
mariadb-install-db --no-defaults --user="$user" --datadir="$directory/data" --auth-root-authentication-method=normal --skip-test-db > "$directory/install.log" 2>&1
mariadbd --no-defaults --user="$user" --datadir="$directory/data" --socket="$directory/mysqld.sock" --pid-file="$directory/mysqld.pid" \
  --bind-address=127.0.0.1 --port="$port" --skip-name-resolve --character-set-server=utf8mb4 --collation-server=utf8mb4_unicode_ci \
  > "$directory/server.log" 2>&1 &
root=(mariadb --no-defaults --socket="$directory/mysqld.sock" -uroot)
for _ in $(seq 60); do
  if "${root[@]}" -e 'SELECT 1' > /dev/null 2>&1; then break; fi
  sleep 0.5
done
password="$(od -An -N16 -tx1 /dev/urandom | tr -d ' \n')"
"${root[@]}" -e "CREATE USER 'app'@'127.0.0.1' IDENTIFIED BY '$password';"
for database in "$@"; do
  "${root[@]}" -e "CREATE DATABASE \`$database\`; GRANT ALL ON \`$database\`.* TO 'app'@'127.0.0.1';"
done
printf 'export DB_HOST=127.0.0.1 DB_PORT=%s DB_DATABASE=%s DB_USERNAME=app DB_PASSWORD=%s\n' "$port" "$1" "$password"
