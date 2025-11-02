#!/usr/bin/env bash
set -euo pipefail

# ==========================================
# n8n Upgrade Script
# ==========================================
# Upgraded n8n auf eine neue Version

SCRIPT_VERSION="1.0.0"
DEPLOY_DIR="/opt/n8n"
NEW_VERSION="${1:-latest}"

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

log_error() {
    echo -e "${RED}[ERROR]${NC} $1"
}

log_step() {
    echo -e "${BLUE}[STEP]${NC} $1"
}

check_prerequisites() {
    if [[ ! -d "$DEPLOY_DIR" ]]; then
        log_error "Deployment-Verzeichnis nicht gefunden: $DEPLOY_DIR"
        exit 1
    fi

    cd "$DEPLOY_DIR"

    if ! docker compose ps | grep -q "running"; then
        log_error "Keine laufenden n8n Container gefunden"
        exit 1
    fi
}

show_current_version() {
    log_info "Aktuelle n8n Version:"

    cd "$DEPLOY_DIR"
    docker compose exec -T n8n n8n --version 2>/dev/null || \
    docker compose exec -T n8n-main n8n --version 2>/dev/null || \
    echo "Version konnte nicht ermittelt werden"
}

create_backup() {
    log_step "Erstelle Backup vor dem Upgrade..."

    if [[ -f "$(dirname $0)/backup.sh" ]]; then
        bash "$(dirname $0)/backup.sh"
    else
        log_warn "Backup-Script nicht gefunden, überspringe Backup"
        read -p "Möchtest du ohne Backup fortfahren? (yes/NO): " confirm
        if [[ "$confirm" != "yes" ]]; then
            log_info "Abgebrochen"
            exit 0
        fi
    fi
}

update_version_in_env() {
    log_step "Aktualisiere Version in .env..."

    cd "$DEPLOY_DIR"

    if [[ -f .env ]]; then
        if grep -q "N8N_VERSION=" .env; then
            sed -i.bak "s|N8N_VERSION=.*|N8N_VERSION=${NEW_VERSION}|g" .env
            rm -f .env.bak
            log_info "Version in .env aktualisiert: ${NEW_VERSION}"
        else
            echo "N8N_VERSION=${NEW_VERSION}" >> .env
            log_info "Version zu .env hinzugefügt: ${NEW_VERSION}"
        fi
    fi
}

pull_new_images() {
    log_step "Lade neue Docker Images..."

    cd "$DEPLOY_DIR"
    docker compose pull

    log_info "Images heruntergeladen"
}

restart_services() {
    log_step "Starte Services mit neuer Version neu..."

    cd "$DEPLOY_DIR"

    # Stage erkennen
    if docker compose ps | grep -q "n8n-main"; then
        # Stage B
        log_info "Stage B erkannt, starte mit Worker-Scaling..."
        local worker_count=$(docker compose ps | grep "n8n-worker" | wc -l)
        docker compose up -d --scale n8n-worker=${worker_count:-2}
    else
        # Stage A
        log_info "Stage A erkannt, starte Services..."
        docker compose up -d
    fi

    log_info "Services neu gestartet"
}

wait_for_healthy() {
    log_step "Warte auf gesunde Container..."

    cd "$DEPLOY_DIR"

    local max_attempts=30
    local attempt=0

    while [[ $attempt -lt $max_attempts ]]; do
        attempt=$((attempt + 1))

        log_info "Prüfe Container-Status... (Versuch ${attempt}/${max_attempts})"

        # Prüfe ob alle Container laufen
        if docker compose ps | grep -q "Exit"; then
            log_error "Einige Container sind gestoppt!"
            docker compose ps
            log_error "Upgrade fehlgeschlagen!"
            exit 1
        fi

        # Einfache Prüfung: Sind Container running?
        local running=$(docker compose ps | grep -c "Up" || true)
        if [[ $running -ge 2 ]]; then
            log_info "Container laufen!"
            break
        fi

        if [[ $attempt -eq $max_attempts ]]; then
            log_error "Timeout beim Warten auf Container"
            docker compose logs --tail=50
            exit 1
        fi

        sleep 5
    done
}

verify_upgrade() {
    log_step "Verifiziere Upgrade..."

    cd "$DEPLOY_DIR"

    # Zeige neue Version
    log_info "Neue n8n Version:"
    docker compose exec -T n8n n8n --version 2>/dev/null || \
    docker compose exec -T n8n-main n8n --version 2>/dev/null || \
    log_warn "Version konnte nicht ermittelt werden"

    # Zeige Container Status
    docker compose ps
}

cleanup_old_images() {
    log_step "Räume alte Docker Images auf..."

    docker image prune -f

    log_info "Alte Images entfernt"
}

print_summary() {
    echo ""
    echo "=========================================="
    echo "✅ n8n Upgrade abgeschlossen!"
    echo "=========================================="
    echo ""
    echo "Neue Version: ${NEW_VERSION}"
    echo ""
    echo "Nächste Schritte:"
    echo "1. Öffne n8n im Browser und teste die Funktionalität"
    echo "2. Prüfe Logs: cd ${DEPLOY_DIR} && docker compose logs -f"
    echo ""
    echo "Bei Problemen:"
    echo "1. Prüfe Logs: docker compose logs"
    echo "2. Restore aus Backup: ./scripts/restore.sh"
    echo ""
}

# ==========================================
# Main Execution
# ==========================================

main() {
    log_info "Starte n8n Upgrade v${SCRIPT_VERSION}"
    log_info "Ziel-Version: ${NEW_VERSION}"

    check_prerequisites
    show_current_version
    create_backup
    update_version_in_env
    pull_new_images
    restart_services
    wait_for_healthy
    verify_upgrade
    cleanup_old_images

    print_summary
}

main "$@"
