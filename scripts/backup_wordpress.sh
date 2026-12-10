#!/bin/bash
set -e

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
source "$SCRIPT_DIR/.env"

mkdir -p "$BACKUP_DIR"
TIMESTAMP=$(date +"%Y%m%d_%H%M%S")
SQL_FILE="/tmp/${DB_NAME}_${TIMESTAMP}.sql"
ARCHIVE_FILE="$BACKUP_DIR/wp_backup_${TIMESTAMP}.tar.gz"

# 1. Volcado de la base de datos
mysqldump --no-tablespaces -u "$DB_USER" -p"$DB_PASSWORD" -h "$DB_HOST" "$DB_NAME" > "$SQL_FILE"

# 2. Empaquetado conjunto de archivos web + dump SQL
tar -czf "$ARCHIVE_FILE" -C "$WEB_ROOT" . -C /tmp "$(basename "$SQL_FILE")"

# 3. Limpiar dump SQL temporal
rm -f "$SQL_FILE"

echo "Copia de seguridad creada correctamente: $ARCHIVE_FILE"