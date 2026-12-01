#!/bin/bash
set -ex
source .env

export DEBIAN_FRONTEND=noninteractive

while sudo fuser /var/lib/dpkg/lock-frontend >/dev/null 2>&1; do
    sleep 5
done

apt-get update -y
apt-get install -y apache2 \
    php libapache2-mod-php php-mysql php-xml php-mbstring php-curl php-zip php-gd php-intl \
    mysql-server

cp ../conf/000-default.conf /etc/apache2/sites-available/000-default.conf
a2enmod rewrite
rm -f /var/www/html/index.html

apache2ctl configtest
systemctl enable apache2
systemctl restart apache2
systemctl enable mysql
systemctl start mysql
