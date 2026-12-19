#!/bin/sh
set -e

DB_PASSWORD=$(cat /run/secrets/db_password)
DB_ROOT_PASSWORD=$(cat /run/secrets/db_root_password)

SOCKET="/run/mysqld/mysqld.sock"
PID_FILE="/run/mysqld/mysqld-init.pid"

mkdir -p /run/mysqld
chown mysql:mysql /run/mysqld
chown -R mysql:mysql /var/lib/mysql

if [ ! -d /var/lib/mysql/mysql ]; then
    mariadb-install-db --user=mysql --datadir=/var/lib/mysql > /dev/null
fi

mariadbd --user=mysql \
    --skip-grant-tables \
    --skip-networking \
    --socket="$SOCKET" \
    --pid-file="$PID_FILE" &

TEMP_PID=$!

i=0
until mariadb-admin --socket="$SOCKET" ping --silent >/dev/null 2>&1; do
    if ! kill -0 "$TEMP_PID" 2>/dev/null; then
        echo "Error: temporary MariaDB server stopped unexpectedly."
        exit 1
    fi

    i=$((i + 1))
    if [ "$i" -ge 30 ]; then
        echo "Error: MariaDB did not become ready."
        kill "$TEMP_PID" 2>/dev/null || true
        exit 1
    fi

    sleep 1
done

mariadb --protocol=socket --socket="$SOCKET" -u root <<EOF
FLUSH PRIVILEGES;

ALTER USER 'root'@'localhost' IDENTIFIED BY '${DB_ROOT_PASSWORD}';

CREATE DATABASE IF NOT EXISTS \`${MYSQL_DATABASE}\`;

CREATE USER IF NOT EXISTS '${MYSQL_USER}'@'%' IDENTIFIED BY '${DB_PASSWORD}';

ALTER USER '${MYSQL_USER}'@'%' IDENTIFIED BY '${DB_PASSWORD}';

GRANT ALL PRIVILEGES ON \`${MYSQL_DATABASE}\`.* TO '${MYSQL_USER}'@'%';

FLUSH PRIVILEGES;
EOF

mariadb-admin --protocol=socket --socket="$SOCKET" \
    -u root --password="$DB_ROOT_PASSWORD" shutdown

wait "$TEMP_PID"

exec "$@"