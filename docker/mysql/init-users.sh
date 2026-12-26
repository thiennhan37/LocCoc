#!/bin/sh
set -eu

: "${MYSQL_ROOT_PASSWORD:?MYSQL_ROOT_PASSWORD is required}"
: "${ADMIN_DB_USER:?ADMIN_DB_USER is required}"
: "${ADMIN_DB_PASSWORD:?ADMIN_DB_PASSWORD is required}"
: "${PAYMENT_DB_USER:?PAYMENT_DB_USER is required}"
: "${PAYMENT_DB_PASSWORD:?PAYMENT_DB_PASSWORD is required}"

validate_sql_value() {
    variable_name=$1
    value=$2

    case "$value" in
        ''|*[!A-Za-z0-9._-]*)
            printf '%s must contain only letters, digits, dots, underscores, or hyphens.\n' "$variable_name" >&2
            exit 1
            ;;
    esac
}

validate_sql_value ADMIN_DB_USER "$ADMIN_DB_USER"
validate_sql_value ADMIN_DB_PASSWORD "$ADMIN_DB_PASSWORD"
validate_sql_value PAYMENT_DB_USER "$PAYMENT_DB_USER"
validate_sql_value PAYMENT_DB_PASSWORD "$PAYMENT_DB_PASSWORD"

MYSQL_PWD="$MYSQL_ROOT_PASSWORD" mysql --protocol=socket --user=root <<SQL
CREATE USER IF NOT EXISTS '${ADMIN_DB_USER}'@'%' IDENTIFIED BY '${ADMIN_DB_PASSWORD}';
GRANT ALL PRIVILEGES ON \`admin_db\`.* TO '${ADMIN_DB_USER}'@'%';

CREATE USER IF NOT EXISTS '${PAYMENT_DB_USER}'@'%' IDENTIFIED BY '${PAYMENT_DB_PASSWORD}';
GRANT ALL PRIVILEGES ON \`payment_db\`.* TO '${PAYMENT_DB_USER}'@'%';

FLUSH PRIVILEGES;
SQL
