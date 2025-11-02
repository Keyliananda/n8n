#!/usr/bin/env bash
set -euo pipefail

# ==========================================
# n8n Backup Script
# ==========================================
# Erstellt Backups der PostgreSQL Datenbank und n8n Daten

SCRIPT_VERSION="1.0.0"
DEPLOY_DIR="/opt/n8n"
BACKUP_DIR="/opt/backups/n8n"
RETENTION_DAYS=7

# Farben für Output
RED='\033[0;31m'
GREEN='\033[0;32m'
YELLOW='\033[1;33m'
NC='\033[0m'

log_info() {
    echo -e "${GREEN}[INFO]${NC} $1"
}

log_error() {
    echo -e "${RED}[ERROR]${NC} $1"
}

check_prerequisites() {
    if [[ ! -d "$DEPLOY_DIR" ]]; then
        log_error "Deployment-Verzeichnis nicht gefunden: $DEPLOY_DIR"
        exit 1
    fi

    # Prüfe ob Container laufen
    cd "$DEPLOY_DIR"
    if ! docker compose ps | grep -q "running"; then
        log_error "Keine laufenden n8n Container gefunden"
        exit 1
    fi
}

create_backup_directory() {
    mkdir -p "$BACKUP_DIR"
    log_info "Backup-Verzeichnis: $BACKUP_DIR"
}

backup_postgres() {
    local timestamp=$(date +%Y%m%d_%H%M%S)
    local backup_file="${BACKUP_DIR}/n8n_postgres_${timestamp}.sql.gz"

    log_info "Erstelle PostgreSQL Backup..."

    cd "$DEPLOY_DIR"

    # Lese Postgres Credentials aus .env
    source .env

    # PostgreSQL Container finden
    local postgres_container=$(docker compose ps -q postgres)

    if [[ -z "$postgres_container" ]]; then
        log_error "PostgreSQL Container nicht gefunden"
        return 1
    fi

    # Dump erstellen
    docker exec -t "$postgres_container" \
        pg_dump -U "$POSTGRES_USER" "$POSTGRES_DB" \
        | gzip > "$backup_file"

    log_info "PostgreSQL Backup erstellt: $backup_file"
    log_info "Größe: $(du -h "$backup_file" | cut -f1)"
}

backup_n8n_data() {
    local timestamp=$(date +%Y%m%d_%H%M%S)
    local backup_file="${BACKUP_DIR}/n8n_data_${timestamp}.tar.gz"

    log_info "Erstelle n8n Daten Backup..."

    cd "$DEPLOY_DIR"

    # n8n Volume Daten sichern
    docker run --rm \
        -v "$(docker volume inspect --format '{{ .Mountpoint }}' "$(basename $DEPLOY_DIR)_n8n_data" 2>/dev/null || echo "/var/lib/docker/volumes/n8n_n8n_data/_data")":/data:ro \
        -v "$BACKUP_DIR":/backup \
        alpine tar czf "/backup/n8n_data_${timestamp}.tar.gz" -C /data .

    log_info "n8n Daten Backup erstellt: $backup_file"
    log_info "Größe: $(du -h "$backup_file" | cut -f1)"
}

backup_docker_compose() {
    local timestamp=$(date +%Y%m%d_%H%M%S)
    local backup_file="${BACKUP_DIR}/config_${timestamp}.tar.gz"

    log_info "Erstelle Konfigurations-Backup..."

    cd "$DEPLOY_DIR"

    tar czf "$backup_file" \
        docker-compose.yml \
        .env \
        caddy/Caddyfile \
        2>/dev/null || true

    log_info "Konfigurations-Backup erstellt: $backup_file"
}

cleanup_old_backups() {
    log_info "Lösche Backups älter als ${RETENTION_DAYS} Tage..."

    find "$BACKUP_DIR" -name "*.gz" -type f -mtime +${RETENTION_DAYS} -delete
    find "$BACKUP_DIR" -name "*.tar.gz" -type f -mtime +${RETENTION_DAYS} -delete

    local remaining=$(find "$BACKUP_DIR" -name "*.gz" -o -name "*.tar.gz" | wc -l)
    log_info "Verbleibende Backups: $remaining"
}

upload_to_s3() {
    # Optional: Upload zu S3-kompatiblem Storage
    # Benötigt: aws-cli oder rclone

    if [[ -z "${S3_BACKUP_ENABLED:-}" ]] || [[ "$S3_BACKUP_ENABLED" != "true" ]]; then
        return 0
    fi

    log_info "S3 Upload wird übersprungen (nicht konfiguriert)"

    # Beispiel mit aws-cli:
    # if command -v aws &> /dev/null; then
    #     log_info "Uploade Backups zu S3..."
    #     aws s3 sync "$BACKUP_DIR" "s3://${S3_BACKUP_BUCKET}/n8n-backups/" \
    #         --exclude "*" \
    #         --include "*.gz" \
    #         --include "*.tar.gz"
    # fi
}

print_summary() {
    local backup_count=$(find "$BACKUP_DIR" -name "*.gz" -o -name "*.tar.gz" | wc -l)
    local total_size=$(du -sh "$BACKUP_DIR" | cut -f1)

    echo ""
    echo "=========================================="
    echo "✅ Backup abgeschlossen!"
    echo "=========================================="
    echo "Backups: $backup_count"
    echo "Gesamtgröße: $total_size"
    echo "Speicherort: $BACKUP_DIR"
    echo "Retention: ${RETENTION_DAYS} Tage"
    echo ""
}

# ==========================================
# Main Execution
# ==========================================

main() {
    log_info "Starte n8n Backup v${SCRIPT_VERSION}"

    check_prerequisites
    create_backup_directory
    backup_postgres
    backup_n8n_data
    backup_docker_compose
    cleanup_old_backups
    upload_to_s3

    print_summary
}

main "$@"
