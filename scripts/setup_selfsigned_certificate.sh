#!/bin/bash
set -e

if ! dpkg -s apache2 >/dev/null 2>&1; then
    echo "Error: Apache no está instalado. Ejecuta antes install_lamp.sh."
    exit 1
fi

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
source "$SCRIPT_DIR/.env"

mkdir -p /etc/ssl/private /etc/ssl/certs

openssl req -x509 -nodes -days "$CERT_DAYS" -newkey rsa:2048 \
    -keyout "$KEY_FILE" \
    -out "$CERT_FILE" \
    -subj "/C=$CERT_COUNTRY/ST=$CERT_STATE/L=$CERT_CITY/O=$CERT_ORG/OU=$CERT_OU/CN=$ELASTIC_IP/emailAddress=$CERT_EMAIL" \
    -addext "subjectAltName=IP:$ELASTIC_IP"

chmod 600 "$KEY_FILE"

cp "$SCRIPT_DIR/../conf/000-default.conf" /etc/apache2/sites-available/000-default.conf
cp "$SCRIPT_DIR/../conf/default-ssl.conf" /etc/apache2/sites-available/default-ssl.conf

sed -i "s|CERT_FILE_PLACEHOLDER|$CERT_FILE|g" /etc/apache2/sites-available/default-ssl.conf
sed -i "s|KEY_FILE_PLACEHOLDER|$KEY_FILE|g" /etc/apache2/sites-available/default-ssl.conf

a2enmod ssl rewrite headers
a2ensite default-ssl.conf
apache2ctl configtest
systemctl restart apache2
echo "HTTPS autofirmado configurado correctamente para $ELASTIC_IP."