# Restringir acceso a /wp-admin solo desde la IP de administración
Require ip PUT_YOUR_ADMIN_IP_HERE

# Permitir peticiones AJAX internas de WordPress
<Files admin-ajax.php>
    Require all granted
</Files>