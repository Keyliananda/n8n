#!/usr/bin/env bash
set -euo pipefail

# ==========================================
# n8n Monitoring Script
# ==========================================
# Zeigt Status und Metriken der n8n Deployment

SCRIPT_VERSION="1.0.0"
DEPLOY_DIR="/opt/n8n"

# Farben für Output
RED='\033[0;31m'
GREEN='\033[0;32m'
YELLOW='\033[1;33m'
BLUE='\033[0;34m'
NC='\033[0m'

log_info() {
    echo -e "${GREEN}[INFO]${NC} $1"
}

log_warn() {
    echo -e "${YELLOW}[WARN]${NC} $1"
}

section() {
    echo ""
    echo -e "${BLUE}========================================${NC}"
    echo -e "${BLUE}$1${NC}"
    echo -e "${BLUE}========================================${NC}"
}

check_deployment() {
    if [[ ! -d "$DEPLOY_DIR" ]]; then
        log_warn "Deployment-Verzeichnis nicht gefunden: $DEPLOY_DIR"
        exit 1
    fi
}

show_container_status() {
    section "Container Status"

    cd "$DEPLOY_DIR"
    docker compose ps
}

show_resource_usage() {
    section "Resource Usage"

    cd "$DEPLOY_DIR"

    echo "Container Stats (CPU, Memory, Network):"
    docker compose ps -q | xargs docker stats --no-stream --format \
        "table {{.Container}}\t{{.CPUPerc}}\t{{.MemUsage}}\t{{.NetIO}}\t{{.BlockIO}}"
}

show_disk_usage() {
    section "Disk Usage"

    echo "Docker Volumes:"
    cd "$DEPLOY_DIR"
    docker compose ps -q | head -1 | xargs -I {} docker volume ls --format "table {{.Name}}\t{{.Driver}}" | grep "$(basename $DEPLOY_DIR)" || true

    echo ""
    echo "Volume Größen:"
    df -h | grep -E "(/var/lib/docker|/opt)" || df -h /
}

show_logs_summary() {
    section "Recent Logs (letzte 20 Zeilen)"

    cd "$DEPLOY_DIR"
    docker compose logs --tail=20 --timestamps
}

show_database_info() {
    section "Database Info"

    cd "$DEPLOY_DIR"
    source .env

    local postgres_container=$(docker compose ps -q postgres)

    if [[ -z "$postgres_container" ]]; then
        log_warn "PostgreSQL Container nicht gefunden"
        return
    fi

    echo "Database Size:"
    docker exec "$postgres_container" psql -U "$POSTGRES_USER" -d "$POSTGRES_DB" -c \
        "SELECT pg_size_pretty(pg_database_size('$POSTGRES_DB')) as size;" 2>/dev/null || \
        log_warn "Konnte Database Size nicht abrufen"

    echo ""
    echo "Table Sizes:"
    docker exec "$postgres_container" psql -U "$POSTGRES_USER" -d "$POSTGRES_DB" -c \
        "SELECT schemaname, tablename, pg_size_pretty(pg_total_relation_size(schemaname||'.'||tablename)) AS size
         FROM pg_tables
         WHERE schemaname = 'public'
         ORDER BY pg_total_relation_size(schemaname||'.'||tablename) DESC
         LIMIT 10;" 2>/dev/null || \
        log_warn "Konnte Table Sizes nicht abrufen"
}

show_n8n_version() {
    section "n8n Version"

    cd "$DEPLOY_DIR"

    docker compose exec -T n8n n8n --version 2>/dev/null || \
    docker compose exec -T n8n-main n8n --version 2>/dev/null || \
    log_warn "Version konnte nicht ermittelt werden"
}

show_health_checks() {
    section "Health Checks"

    cd "$DEPLOY_DIR"

    # Versuche Health Check Endpoint
    source .env

    if command -v curl &> /dev/null; then
        echo "n8n Health Check:"
        curl -s -o /dev/null -w "HTTP Status: %{http_code}\n" http://localhost:5678/healthz 2>/dev/null || \
            log_warn "Health Check nicht verfügbar"
    else
        log_warn "curl nicht installiert, Health Check übersprungen"
    fi
}

show_backup_status() {
    section "Backup Status"

    local backup_dir="/opt/backups/n8n"

    if [[ -d "$backup_dir" ]]; then
        local backup_count=$(find "$backup_dir" -name "*.gz" -o -name "*.tar.gz" 2>/dev/null | wc -l)
        local latest_backup=$(find "$backup_dir" -name "n8n_postgres_*.sql.gz" -type f 2>/dev/null | sort -r | head -1)

        echo "Anzahl Backups: $backup_count"

        if [[ -n "$latest_backup" ]]; then
            local backup_date=$(stat -f "%Sm" -t "%Y-%m-%d %H:%M:%S" "$latest_backup" 2>/dev/null || stat -c "%y" "$latest_backup" | cut -d' ' -f1-2)
            echo "Letztes Backup: $backup_date"
            echo "Datei: $(basename $latest_backup)"
        else
            log_warn "Keine Backups gefunden"
        fi
    else
        log_warn "Backup-Verzeichnis nicht gefunden: $backup_dir"
    fi
}

show_network_info() {
    section "Network Info"

    cd "$DEPLOY_DIR"
    source .env

    echo "n8n Host: $N8N_HOST"
    echo "n8n URL: https://$N8N_HOST"

    if command -v curl &> /dev/null; then
        echo ""
        echo "External Connectivity Test:"
        curl -s -o /dev/null -w "HTTPS Status: %{http_code}\n" "https://$N8N_HOST" 2>/dev/null || \
            log_warn "Externe Erreichbarkeit konnte nicht geprüft werden"
    fi
}

interactive_menu() {
    section "n8n Monitoring Dashboard"

    echo "1) Container Status"
    echo "2) Resource Usage"
    echo "3) Logs (live)"
    echo "4) Database Info"
    echo "5) Backup Status"
    echo "6) Full Report"
    echo "q) Quit"
    echo ""

    read -p "Wähle Option: " choice

    case $choice in
        1) show_container_status ;;
        2) show_resource_usage ;;
        3) cd "$DEPLOY_DIR" && docker compose logs -f ;;
        4) show_database_info ;;
        5) show_backup_status ;;
        6) full_report ;;
        q) exit 0 ;;
        *) log_warn "Ungültige Option" ;;
    esac

    echo ""
    read -p "Drücke Enter um zurück zum Menü zu kommen..." -r
    interactive_menu
}

full_report() {
    show_n8n_version
    show_container_status
    show_resource_usage
    show_disk_usage
    show_database_info
    show_backup_status
    show_network_info
    show_health_checks
}

# ==========================================
# Main Execution
# ==========================================

main() {
    check_deployment

    if [[ "${1:-}" == "--report" ]]; then
        full_report
    else
        interactive_menu
    fi
}

main "$@"
