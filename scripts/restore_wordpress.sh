#!/bin/bash
set -e

if [ -z "$1" ]; then
    echo "Uso: sudo $0 /ruta/al/archivo_backup.tar.gz"
    exit 1
fi

BACKUP_FILE="$1"

if [ ! -f "$BACKUP_FILE" ]; then
    echo "Error: No se encuentra el archivo $BACKUP_FILE"
    exit 1
fi

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
source "$SCRIPT_DIR/.env"

TMP_RESTORE="/tmp/wp_restore_$$"
mkdir -p "$TMP_RESTORE"

# 1. Extraer el paquete de copia de seguridad
tar -xzf "$BACKUP_FILE" -C "$TMP_RESTORE"

# 2. Localizar e importar el dump SQL
SQL_DUMP=$(find "$TMP_RESTORE" -maxdepth 1 -name "*.sql" | head -n 1)
if [ -z "$SQL_DUMP" ]; then
    echo "Error: El backup no contiene ningún fichero .sql"
    rm -rf "$TMP_RESTORE"
    exit 1
fi

mysql -u "$DB_USER" -p"$DB_PASSWORD" -h "$DB_HOST" "$DB_NAME" < "$SQL_DUMP"
rm -f "$SQL_DUMP"

# 3. Restaurar archivos de WordPress y permisos
rm -rf "$WEB_ROOT"/*
cp -a "$TMP_RESTORE"/. "$WEB_ROOT"/
rm -rf "$TMP_RESTORE"

chown -R www-data:www-data "$WEB_ROOT"
find "$WEB_ROOT" -type d -exec chmod 755 {} \;
find "$WEB_ROOT" -type f -exec chmod 644 {} \;

echo "Restauración completada desde: $BACKUP_FILE"