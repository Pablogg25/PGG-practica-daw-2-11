#!/bin/bash
set -e

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
source "$SCRIPT_DIR/.env"

TARGET_DIR="$WEB_ROOT/$WP_OWN_DIR"

# 1. Crear base de datos y usuario de forma idempotente
mysql -e "CREATE DATABASE IF NOT EXISTS \`$DB_NAME\` CHARACTER SET utf8mb4 COLLATE utf8mb4_unicode_ci;"
mysql -e "CREATE USER IF NOT EXISTS '$DB_USER'@'$DB_HOST' IDENTIFIED BY '$DB_PASSWORD';"
mysql -e "ALTER USER '$DB_USER'@'$DB_HOST' IDENTIFIED BY '$DB_PASSWORD';"
mysql -e "GRANT ALL PRIVILEGES ON \`$DB_NAME\`.* TO '$DB_USER'@'$DB_HOST';"
mysql -e "FLUSH PRIVILEGES;"

# 2. Limpiar raiz y extraer WordPress en /var/www/html/wordpress
rm -rf "$WEB_ROOT"/*
mkdir -p "$TARGET_DIR"
wget -q https://wordpress.org/latest.tar.gz -O /tmp/latest.tar.gz
tar -xzf /tmp/latest.tar.gz -C /tmp/
cp -r /tmp/wordpress/* "$TARGET_DIR"/
rm -rf /tmp/wordpress /tmp/latest.tar.gz

# 3. Configurar wp-config.php con WP_HOME en raiz y WP_SITEURL en subdirectorio
cp "$TARGET_DIR/wp-config-sample.php" "$TARGET_DIR/wp-config.php"
sed -i "s/database_name_here/$DB_NAME/" "$TARGET_DIR/wp-config.php"
sed -i "s/username_here/$DB_USER/" "$TARGET_DIR/wp-config.php"
sed -i "s/password_here/$DB_PASSWORD/" "$TARGET_DIR/wp-config.php"
sed -i "s/localhost/$DB_HOST/" "$TARGET_DIR/wp-config.php"

SALTS=$(curl -s https://api.wordpress.org/secret-key/1.1/salt/)
printf '%s\n' "$SALTS" > /tmp/wp_salts.txt
sed -i "/AUTH_KEY/,/NONCE_SALT/d" "$TARGET_DIR/wp-config.php"
sed -i "/@package WordPress/r /tmp/wp_salts.txt" "$TARGET_DIR/wp-config.php"
rm -f /tmp/wp_salts.txt

sed -i "/That's all, stop editing!/i define('WP_HOME', 'https://$ELASTIC_IP');\ndefine('WP_SITEURL', 'https://$ELASTIC_IP/$WP_OWN_DIR');\ndefine('FORCE_SSL_ADMIN', true);" "$TARGET_DIR/wp-config.php"

# 4. Copiar index.php a la raiz y ajustar ruta hacia /wordpress/wp-blog-header.php
cp "$TARGET_DIR/index.php" "$WEB_ROOT/index.php"
sed -i "s|/wp-blog-header.php|/$WP_OWN_DIR/wp-blog-header.php|" "$WEB_ROOT/index.php"

# 5. Aplicar reglas .htaccess de seguridad adaptadas al subdirectorio
mkdir -p "$TARGET_DIR/wp-content/uploads"
cp "$SCRIPT_DIR/../htaccess/root.htaccess" "$WEB_ROOT/.htaccess"
cp "$SCRIPT_DIR/../htaccess/root.htaccess" "$TARGET_DIR/.htaccess"
cp "$SCRIPT_DIR/../htaccess/wp-admin.htaccess" "$TARGET_DIR/wp-admin/.htaccess"
cp "$SCRIPT_DIR/../htaccess/uploads.htaccess" "$TARGET_DIR/wp-content/uploads/.htaccess"

sed -i "s|IP_ADMIN_PLACEHOLDER|$IP_ADMIN|g" "$WEB_ROOT/.htaccess" "$TARGET_DIR/.htaccess" "$TARGET_DIR/wp-admin/.htaccess"

# 6. Permisos para Apache
chown -R www-data:www-data "$WEB_ROOT"
find "$WEB_ROOT" -type d -exec chmod 755 {} \;
find "$WEB_ROOT" -type f -exec chmod 644 {} \;

echo "WordPress desplegado en directorio propio: https://$ELASTIC_IP/ (Admin en https://$ELASTIC_IP/$WP_OWN_DIR/wp-admin/)"