#!/bin/sh
set -e

DB_PASSWORD=$(cat /run/secrets/db_password)
WP_ADMIN_PASSWORD=$(sed -n 1p /run/secrets/credentials)
WP_USER_PASSWORD=$(sed -n 2p /run/secrets/credentials)

cd /var/www/html

if [ ! -f wp-config.php ]; then
    if [ ! -f wp-load.php ]; then
        wp core download --allow-root
    fi

    wp config create --allow-root \
        --dbname="$MYSQL_DATABASE" \
        --dbuser="$MYSQL_USER" \
        --dbpass="$DB_PASSWORD" \
        --dbhost="mariadb"

    wp core install --allow-root --skip-email \
        --url="https://$DOMAIN_NAME" \
        --title="$WP_TITLE" \
        --admin_user="$WP_ADMIN_USER" \
        --admin_password="$WP_ADMIN_PASSWORD" \
        --admin_email="$WP_ADMIN_EMAIL"

    wp user create "$WP_USER" "$WP_USER_EMAIL" --allow-root \
        --user_pass="$WP_USER_PASSWORD" --role=author
fi

chown -R www-data:www-data /var/www/html

mkdir -p /run/php

exec "$@"