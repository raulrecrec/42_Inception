#!/bin/sh

set -eu

mkdir -p /run/mysqld
chown mysql:mysql /run/mysqld

mkdir -p /var/lib/mysql
chown -R mysql:mysql /var/lib/mysql

if [ ! -d /var/lib/mysql/mysql ]; then
	mariadb-install-db --user=mysql --datadir=/var/lib/mysql --skip-test-db
fi

if [ ! -f /var/lib/mysql/.inception_initialized ]; then
	: "${MYSQL_DATABASE:?Missing database name}"
	: "${MYSQL_USER:?Missing database user}"

	mariadbd --user=mysql --skip-networking &
	TEMP_PID=$!

	i=0
	until mariadb-admin --user=root ping >/dev/null 2>&1; do
		i=$((i + 1))
		if [ "$i" -ge 30 ]; then
			echo "MariaDB initialization timed out" >&2
			exit 1
		fi
		sleep 1
	done

	DB_PASSWORD=$(cat /run/secrets/db_password)

	mariadb --user=root <<SQL
CREATE DATABASE IF NOT EXISTS \`${MYSQL_DATABASE}\`;
CREATE USER IF NOT EXISTS '${MYSQL_USER}'@'%' IDENTIFIED BY '${DB_PASSWORD}';
ALTER USER '${MYSQL_USER}'@'%' IDENTIFIED BY '${DB_PASSWORD}';
GRANT ALL PRIVILEGES ON \`${MYSQL_DATABASE}\`.* TO '${MYSQL_USER}'@'%';
SQL

	mariadb-admin --user=root shutdown
	wait "$TEMP_PID"

	touch /var/lib/mysql/.inception_initialized
fi

exec mariadbd --user=mysql