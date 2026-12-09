#!/bin/sh

set -eu

mkdir -p /var/www/html
chown -R www-data:www-data /var/www/html

install -d -m 0750 -o root -g www-data /run/wordpress

install -m 0440 -o root -g www-data \
	/run/secrets/db_password /run/wordpress/db_password

if [ ! -f /var/www/html/wp-includes/version.php ]; then
	su -s /bin/sh www-data -c \
		'HOME=/tmp wp core download --path=/var/www/html'
fi

if [ ! -f /var/www/html/wp-config.php ]; then
	: "${MYSQL_DATABASE:?Missing database name}"
	: "${MYSQL_USER:?Missing database user}"

	su -s /bin/sh www-data -c '
		HOME=/tmp wp config create \
			--path=/var/www/html \
			--dbname="$MYSQL_DATABASE" \
			--dbuser="$MYSQL_USER" \
			--dbhost=mariadb \
			--dbpass=temporary-placeholder \
			--skip-check \
			--quiet
	'
fi

su -s /bin/sh www-data -c '
	HOME=/tmp wp config set DB_PASSWORD \
		"trim(file_get_contents(\"/run/wordpress/db_password\"))" \
		--raw \
		--quiet \
		--path=/var/www/html
'

exec php-fpm8.2 -F