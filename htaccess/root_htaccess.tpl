# Bloquear listado de directorios
Options -Indexes

# Proteger wp-config.php
<Files wp-config.php>
    Require all denied
</Files>

# Bloquear ataques por xmlrpc.php
<Files xmlrpc.php>
    Require all denied
</Files>

# Restringir wp-login.php únicamente a la IP de administración
<Files wp-login.php>
    Require ip PUT_YOUR_ADMIN_IP_HERE
</Files>

# BEGIN WordPress
<IfModule mod_rewrite.c>
RewriteEngine On
RewriteRule .* - [E=HTTP_AUTHORIZATION:%{HTTP:Authorization}]
RewriteBase /
RewriteRule ^index\.php$ - [L]
RewriteCond %{REQUEST_FILENAME} !-f
RewriteCond %{REQUEST_FILENAME} !-d
RewriteRule . /index.php [L]
</IfModule>
# END WordPress