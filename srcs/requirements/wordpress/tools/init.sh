#!/bin/sh

set -eu

mkdir -p /var/www/html
chown -R www-data:www-data /var/www/html

if [ ! -f /var/www/html/wp-includes/version.php ]; then
	su -s /bin/sh www-data -c \
		'HOME=/tmp wp core download --path=/var/www/html'
fi

exec php-fpm8.2 -F
