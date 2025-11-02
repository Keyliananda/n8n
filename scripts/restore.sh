#!/usr/bin/env bash
set -euo pipefail

# ==========================================
# n8n Restore Script
# ==========================================
# Stellt n8n aus einem Backup wieder her

SCRIPT_VERSION="1.0.0"
DEPLOY_DIR="/opt/n8n"
BACKUP_DIR="/opt/backups/n8n"

# Farben für Output
RED='\033[0;31m'
GREEN='\033[0;32m'
YELLOW='\033[1;33m'
NC='\033[0m'

log_info() {
    echo -e "${GREEN}[INFO]${NC} $1"
}

log_warn() {
    echo -e "${YELLOW}[WARN]${NC} $1"
}

log_error() {
    echo -e "${RED}[ERROR]${NC} $1"
}

list_backups() {
    log_info "Verfügbare Backups:"
    echo ""

    local backups=$(find "$BACKUP_DIR" -name "n8n_postgres_*.sql.gz" -type f | sort -r)

    if [[ -z "$backups" ]]; then
        log_error "Keine Backups gefunden in $BACKUP_DIR"
        exit 1
    fi

    local i=1
    for backup in $backups; do
        local size=$(du -h "$backup" | cut -f1)
        local date=$(stat -f "%Sm" -t "%Y-%m-%d %H:%M:%S" "$backup" 2>/dev/null || stat -c "%y" "$backup" | cut -d' ' -f1-2)
        echo "[$i] $(basename "$backup") - $size - $date"
        i=$((i + 1))
    done

    echo ""
}

select_backup() {
    list_backups

    read -p "Wähle Backup-Nummer (oder 'q' zum Abbrechen): " selection

    if [[ "$selection" == "q" ]]; then
        log_info "Abgebrochen"
        exit 0
    fi

    local backups=($(find "$BACKUP_DIR" -name "n8n_postgres_*.sql.gz" -type f | sort -r))
    local index=$((selection - 1))

    if [[ $index -lt 0 ]] || [[ $index -ge ${#backups[@]} ]]; then
        log_error "Ungültige Auswahl"
        exit 1
    fi

    SELECTED_BACKUP="${backups[$index]}"
    log_info "Gewähltes Backup: $(basename $SELECTED_BACKUP)"
}

confirm_restore() {
    log_warn "=========================================="
    log_warn "WARNUNG: Restore überschreibt alle Daten!"
    log_warn "=========================================="
    echo ""
    read -p "Möchtest du fortfahren? (yes/NO): " confirm

    if [[ "$confirm" != "yes" ]]; then
        log_info "Abgebrochen"
        exit 0
    fi
}

stop_services() {
    log_info "Stoppe n8n Services..."

    cd "$DEPLOY_DIR"
    docker compose down

    log_info "Services gestoppt"
}

restore_postgres() {
    log_info "Stelle PostgreSQL Datenbank wieder her..."

    cd "$DEPLOY_DIR"
    source .env

    # Starte nur Postgres
    docker compose up -d postgres

    # Warte auf Postgres
    sleep 5

    local postgres_container=$(docker compose ps -q postgres)

    # Lösche existierende Datenbank und erstelle neu
    docker exec -i "$postgres_container" psql -U "$POSTGRES_USER" -c "DROP DATABASE IF EXISTS $POSTGRES_DB;"
    docker exec -i "$postgres_container" psql -U "$POSTGRES_USER" -c "CREATE DATABASE $POSTGRES_DB;"

    # Restore Backup
    gunzip -c "$SELECTED_BACKUP" | docker exec -i "$postgres_container" psql -U "$POSTGRES_USER" "$POSTGRES_DB"

    log_info "PostgreSQL Datenbank wiederhergestellt"
}

start_services() {
    log_info "Starte n8n Services..."

    cd "$DEPLOY_DIR"
    docker compose up -d

    log_info "Services gestartet"
}

print_summary() {
    echo ""
    echo "=========================================="
    echo "✅ Restore abgeschlossen!"
    echo "=========================================="
    echo ""
    echo "Wiederhergestelltes Backup: $(basename $SELECTED_BACKUP)"
    echo ""
    echo "Services Status:"
    cd "$DEPLOY_DIR"
    docker compose ps
    echo ""
}

# ==========================================
# Main Execution
# ==========================================

main() {
    log_info "Starte n8n Restore v${SCRIPT_VERSION}"

    if [[ ! -d "$BACKUP_DIR" ]]; then
        log_error "Backup-Verzeichnis nicht gefunden: $BACKUP_DIR"
        exit 1
    fi

    select_backup
    confirm_restore
    stop_services
    restore_postgres
    start_services

    print_summary
}

main "$@"
