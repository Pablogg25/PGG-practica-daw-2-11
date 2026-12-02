#!/bin/bash
set -ex
source .env

# 1. Descargar y descomprimir la última versión de WordPress en español
rm -rf /tmp/latest-es_ES.tar.gz /tmp/wordpress
wget -q https://es.wordpress.org/latest-es_ES.tar.gz -P /tmp
tar -xzf /tmp/latest-es_ES.tar.gz -C /tmp

# Limpiar /var/www/html y copiar WordPress
rm -rf /var/www/html/* /var/www/html/.htaccess
cp -r /tmp/wordpress/* /var/www/html/
rm -rf /tmp/latest-es_ES.tar.gz /tmp/wordpress

# 2. Crear la base de datos y el usuario en MySQL (idempotente)
mysql -u root << EOF
CREATE DATABASE IF NOT EXISTS \`$WORDPRESS_DB_NAME\` DEFAULT CHARACTER SET utf8mb4 COLLATE utf8mb4_unicode_ci;
CREATE USER IF NOT EXISTS '$WORDPRESS_DB_USER'@'$IP_CLIENTE_MYSQL' IDENTIFIED BY '$WORDPRESS_DB_PASSWORD';
ALTER USER '$WORDPRESS_DB_USER'@'$IP_CLIENTE_MYSQL' IDENTIFIED BY '$WORDPRESS_DB_PASSWORD';
GRANT ALL PRIVILEGES ON \`$WORDPRESS_DB_NAME\`.* TO '$WORDPRESS_DB_USER'@'$IP_CLIENTE_MYSQL';
FLUSH PRIVILEGES;
EOF

# 3. Configurar wp-config.php y las claves SALT únicas
cp /var/www/html/wp-config-sample.php /var/www/html/wp-config.php
sed -i "s/database_name_here/$WORDPRESS_DB_NAME/g" /var/www/html/wp-config.php
sed -i "s/username_here/$WORDPRESS_DB_USER/g" /var/www/html/wp-config.php
sed -i "s/password_here/$WORDPRESS_DB_PASSWORD/g" /var/www/html/wp-config.php
sed -i "s/localhost/$WORDPRESS_DB_HOST/g" /var/www/html/wp-config.php

# Eliminar las claves SALT de ejemplo e insertar las generadas por la API de WordPress
sed -i "/AUTH_KEY/d;/SECURE_AUTH_KEY/d;/LOGGED_IN_KEY/d;/NONCE_KEY/d;/AUTH_SALT/d;/SECURE_AUTH_SALT/d;/LOGGED_IN_SALT/d;/NONCE_SALT/d" /var/www/html/wp-config.php
SALTS=$(curl -s https://api.wordpress.org/secret-key/1.1/salt/)
printf "\n%s\n" "$SALTS" >> /var/www/html/wp-config.php

# Definir URL del sitio en HTTPS y FS_METHOD direct para evitar pedir FTP
cat << EOF >> /var/www/html/wp-config.php
define('WP_HOME', 'https://$SERVER_NAME');
define('WP_SITEURL', 'https://$SERVER_NAME');
define('FORCE_SSL_ADMIN', true);
define('FS_METHOD', 'direct');
EOF

# 4. Desplegar plantillas .htaccess sustituyendo IP_ADMIN
cp ../htaccess/root_htaccess.tpl /var/www/html/.htaccess
sed -i "s/PUT_YOUR_ADMIN_IP_HERE/$IP_ADMIN/g" /var/www/html/.htaccess

cp ../htaccess/wp-admin_htaccess.tpl /var/www/html/wp-admin/.htaccess
sed -i "s/PUT_YOUR_ADMIN_IP_HERE/$IP_ADMIN/g" /var/www/html/wp-admin/.htaccess

mkdir -p /var/www/html/wp-content/uploads
cp ../htaccess/wp-content_uploads_htaccess.tpl /var/www/html/wp-content/uploads/.htaccess
sed -i "s/PUT_YOUR_ADMIN_IP_HERE/$IP_ADMIN/g" /var/www/html/wp-content/uploads/.htaccess

# 5. Ajustar propietario y permisos seguros
chown -R www-data:www-data /var/www/html
find /var/www/html -type d -exec chmod 755 {} \;
find /var/www/html -type f -exec chmod 644 {} \;
chmod 640 /var/www/html/wp-config.php

# 6. Validar y recargar Apache
apache2ctl configtest
systemctl reload apache2