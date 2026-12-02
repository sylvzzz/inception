#!/bin/bash
set -e

DB_PASSWORD=$(cat /run/secrets/db_password)
WP_ADMIN_PASSWORD=$(cat /run/secrets/wp_admin_password)
WP_USER_PASSWORD=$(cat /run/secrets/wp_user_password)
WP_PATH=/var/www/html

for i in $(seq 1 30); do
    if (echo > /dev/tcp/mariadb/3306) 2>/dev/null; then
        break
    fi
    sleep 2
done

if [ ! -f $WP_PATH/wp-config.php ]; then
    wp core download --allow-root --path=$WP_PATH
    wp config create --allow-root --path=$WP_PATH \
        --dbname="$DB_NAME" --dbuser="$DB_USER" \
        --dbpass="$DB_PASSWORD" --dbhost="mariadb:3306"
fi

if ! wp core is-installed --allow-root --path=$WP_PATH; then
    wp core install --allow-root --path=$WP_PATH \
        --url="https://${DOMAIN_NAME}" --title="${WP_TITLE}" \
        --admin_user="${WP_ADMIN_USER}" \
        --admin_password="$WP_ADMIN_PASSWORD" \
        --admin_email="${WP_ADMIN_EMAIL}" --skip-email

    wp user create --allow-root --path=$WP_PATH \
        "${WP_USER}" "${WP_USER_EMAIL}" \
        --role=author --user_pass="$WP_USER_PASSWORD"
fi

chown -R www-data:www-data $WP_PATH

exec php-fpm8.2 -F