#!/bin/bash
set -ex
source .env

# 1. Generar el certificado autofirmado y su clave si no existen ya
if [ ! -f /etc/ssl/certs/wordpress.crt ] || [ ! -f /etc/ssl/private/wordpress.key ]; then
    openssl req -x509 -nodes -days 365 -newkey rsa:2048 \
        -keyout /etc/ssl/private/wordpress.key \
        -out /etc/ssl/certs/wordpress.crt \
        -subj "/C=ES/O=$CERT_ORGANIZATION/CN=$SERVER_NAME" \
        -addext "subjectAltName=IP:$SERVER_NAME"
    chmod 600 /etc/ssl/private/wordpress.key
fi

# 2. Copiar default-ssl.conf y configurar ServerName con nuestra IP elástica
cp ../conf/default-ssl.conf /etc/apache2/sites-available/default-ssl.conf
sed -i "s/PUT_YOUR_SERVER_NAME_HERE/$SERVER_NAME/g" /etc/apache2/sites-available/default-ssl.conf

# 3. Activar en 000-default.conf la redirección de HTTP a HTTPS
sed -i "s|#Redirect permanent / https://PUT_YOUR_SERVER_NAME_HERE/|Redirect permanent / https://$SERVER_NAME/|g" /etc/apache2/sites-available/000-default.conf

# 4. Activar módulo SSL y sitio default-ssl, validar sintaxis y recargar Apache
a2enmod ssl
a2ensite default-ssl.conf
apache2ctl configtest
systemctl reload apache2