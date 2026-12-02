# Impedir ejecución de scripts PHP dentro de uploads
<FilesMatch "\.(php|phtml|php3|php4|php5|php7|phps)$">
    Require all denied
</FilesMatch>