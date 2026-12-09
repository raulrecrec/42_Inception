#!/bin/sh

set -eu

mkdir -p /var/www/html
chown -R www-data:www-data /var/www/html

install -d -m 0750 -o root -g www-data /run/wordpress

install -m 0440 -o root -g www-data \
	/run/secrets/db_password /run/wordpress/db_password

install -m 0440 -o root -g www-data \
	/run/secrets/wp_admin_password /run/wordpress/wp_admin_password

install -m 0440 -o root -g www-data \
	/run/secrets/wp_user_password /run/wordpress/wp_user_password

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

if ! su -s /bin/sh www-data -c \
	'HOME=/tmp wp core is-installed --path=/var/www/html' \
	>/dev/null 2>&1; then

	: "${DOMAIN_NAME:?Missing domain name}"
	: "${WP_TITLE:?Missing WordPress title}"
	: "${WP_ADMIN_USER:?Missing admin username}"
	: "${WP_ADMIN_EMAIL:?Missing admin email}"

	su -s /bin/sh www-data -c '
		HOME=/tmp wp core install \
			--path=/var/www/html \
			--url="https://$DOMAIN_NAME" \
			--title="$WP_TITLE" \
			--admin_user="$WP_ADMIN_USER" \
			--admin_email="$WP_ADMIN_EMAIL" \
			--skip-email \
			--prompt=admin_password \
			--quiet \
			< /run/wordpress/wp_admin_password \
			> /dev/null 2>&1
	'

	echo "WordPress installed successfully"
fi

if ! su -s /bin/sh www-data -c '
	HOME=/tmp wp user get "$WP_USER" \
		--path=/var/www/html \
		--field=ID \
		--quiet
	' >/dev/null 2>&1; then

	: "${WP_USER:?Missing WordPress user}"
	: "${WP_USER_EMAIL:?Missing WordPress user email}"

	su -s /bin/sh www-data -c '
		HOME=/tmp wp user create \
			"$WP_USER" "$WP_USER_EMAIL" \
			--path=/var/www/html \
			--role=author \
			--prompt=user_pass \
			--quiet \
			< /run/wordpress/wp_user_password \
			> /dev/null 2>&1
	'

	echo "WordPress author created successfully"
fi

exec php-fpm8.2 -F