#!/usr/bin/env bash
set -euo pipefail

# ==========================================
# n8n Deployment Script
# ==========================================
# Deployed n8n auf den Hetzner Server
# Usage: ./deploy.sh [stage-a|stage-b]

SCRIPT_VERSION="1.0.0"
STAGE="${1:-stage-a}"
DEPLOY_DIR="/opt/n8n"

# Farben für Output
RED='\033[0;31m'
GREEN='\033[0;32m'
YELLOW='\033[1;33m'
BLUE='\033[0;34m'
NC='\033[0m' # No Color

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

check_stage() {
    if [[ "$STAGE" != "stage-a" && "$STAGE" != "stage-b" ]]; then
        log_error "Ungültige Stage: $STAGE"
        echo "Usage: $0 [stage-a|stage-b]"
        exit 1
    fi
}

check_prerequisites() {
    log_step "Prüfe Voraussetzungen..."

    # Docker prüfen
    if ! command -v docker &> /dev/null; then
        log_error "Docker ist nicht installiert"
        exit 1
    fi

    # Docker Compose prüfen
    if ! docker compose version &> /dev/null; then
        log_error "Docker Compose Plugin ist nicht installiert"
        exit 1
    fi

    log_info "Alle Voraussetzungen erfüllt"
}

setup_deployment_directory() {
    log_step "Deployment-Verzeichnis wird vorbereitet..."

    # Erstelle Deployment-Verzeichnis
    sudo mkdir -p "${DEPLOY_DIR}"
    sudo chown -R $(whoami):$(whoami) "${DEPLOY_DIR}"

    # Kopiere Stage-spezifische Dateien
    log_info "Kopiere ${STAGE} Konfiguration..."
    cp -r "${STAGE}"/* "${DEPLOY_DIR}/"

    log_info "Deployment-Verzeichnis bereit: ${DEPLOY_DIR}"
}

generate_encryption_key() {
    if command -v openssl &> /dev/null; then
        openssl rand -hex 32
    else
        # Fallback ohne openssl
        head -c 32 /dev/urandom | xxd -p -c 64
    fi
}

setup_environment() {
    log_step "Umgebungsvariablen werden konfiguriert..."

    cd "${DEPLOY_DIR}"

    if [[ -f .env ]]; then
        log_warn ".env existiert bereits - überspringe Generierung"
        return
    fi

    # Kopiere .env.example zu .env
    cp .env.example .env

    # Generiere Encryption Key
    ENCRYPTION_KEY=$(generate_encryption_key)

    # Ersetze Placeholder in .env
    sed -i.bak "s|N8N_ENCRYPTION_KEY=.*|N8N_ENCRYPTION_KEY=${ENCRYPTION_KEY}|g" .env

    # Postgres Password generieren
    POSTGRES_PASSWORD=$(openssl rand -base64 32 | tr -d "=+/" | cut -c1-25)
    sed -i.bak "s|POSTGRES_PASSWORD=.*|POSTGRES_PASSWORD=${POSTGRES_PASSWORD}|g" .env

    # Aufräumen
    rm -f .env.bak

    log_warn "================================================"
    log_warn "WICHTIG: Konfiguriere folgende Werte in .env:"
    log_warn "================================================"
    log_warn "1. N8N_HOST (deine Domain)"
    log_warn "2. CADDY_EMAIL (für Let's Encrypt)"

    if [[ "$STAGE" == "stage-b" ]]; then
        log_warn "3. S3 Storage Konfiguration (alle N8N_EXTERNAL_STORAGE_S3_* Variablen)"
    fi

    log_warn ""
    log_warn "Öffne die Datei: nano ${DEPLOY_DIR}/.env"
    log_warn "================================================"

    # Warte auf User-Input
    read -p "Drücke Enter wenn .env konfiguriert ist..." -r
}

pull_images() {
    log_step "Docker Images werden heruntergeladen..."

    cd "${DEPLOY_DIR}"
    docker compose pull

    log_info "Images heruntergeladen"
}

start_services() {
    log_step "n8n Services werden gestartet..."

    cd "${DEPLOY_DIR}"

    # Stage-spezifisches Hochfahren
    if [[ "$STAGE" == "stage-b" ]]; then
        # Stage B: Mit Worker-Scaling
        log_info "Starte Stage B mit 2 Workern..."
        docker compose up -d --scale n8n-worker=2
    else
        # Stage A: Standard
        log_info "Starte Stage A..."
        docker compose up -d
    fi

    log_info "Services gestartet"
}

wait_for_healthy() {
    log_step "Warte auf gesunde Container..."

    cd "${DEPLOY_DIR}"

    local max_attempts=30
    local attempt=0

    while [[ $attempt -lt $max_attempts ]]; do
        attempt=$((attempt + 1))

        log_info "Prüfe Container-Status... (Versuch ${attempt}/${max_attempts})"

        # Prüfe ob alle Container laufen
        if docker compose ps | grep -q "Exit"; then
            log_error "Einige Container sind gestoppt!"
            docker compose ps
            exit 1
        fi

        # Prüfe Health Status
        local healthy=$(docker compose ps --format json | jq -r '.Health' | grep -c "healthy" || true)
        local total=$(docker compose ps --format json | jq -r '.Health' | grep -v "null" | wc -l || true)

        if [[ $healthy -ge 2 ]]; then  # Mindestens Postgres und n8n/redis healthy
            log_info "Container sind gesund!"
            break
        fi

        if [[ $attempt -eq $max_attempts ]]; then
            log_error "Timeout beim Warten auf gesunde Container"
            docker compose logs
            exit 1
        fi

        sleep 5
    done
}

show_status() {
    log_step "Zeige Service-Status..."

    cd "${DEPLOY_DIR}"
    docker compose ps
}

show_logs() {
    log_info "Letzte Log-Zeilen:"
    cd "${DEPLOY_DIR}"
    docker compose logs --tail=20
}

setup_backup_cron() {
    log_step "Richte Backup-Cronjob ein..."

    # Füge Cronjob für tägliche Backups hinzu (3 Uhr nachts)
    (crontab -l 2>/dev/null; echo "0 3 * * * $(pwd)/scripts/backup.sh >> /var/log/n8n-backup.log 2>&1") | crontab -

    log_info "Backup-Cronjob eingerichtet (täglich 3:00 Uhr)"
}

print_summary() {
    local N8N_HOST=$(grep "N8N_HOST=" "${DEPLOY_DIR}/.env" | cut -d '=' -f2)

    echo ""
    echo "=========================================="
    echo "✅ n8n Deployment abgeschlossen!"
    echo "=========================================="
    echo ""
    echo "Stage: ${STAGE}"
    echo "URL: https://${N8N_HOST}"
    echo ""
    echo "Nächste Schritte:"
    echo "1. Öffne https://${N8N_HOST} im Browser"
    echo "2. Erstelle deinen Admin-Account"
    echo "3. Starte mit n8n!"
    echo ""
    echo "Nützliche Befehle:"
    echo "  Status:    cd ${DEPLOY_DIR} && docker compose ps"
    echo "  Logs:      cd ${DEPLOY_DIR} && docker compose logs -f"
    echo "  Stop:      cd ${DEPLOY_DIR} && docker compose down"
    echo "  Start:     cd ${DEPLOY_DIR} && docker compose up -d"
    echo "  Backup:    ./scripts/backup.sh"
    echo ""

    if [[ "$STAGE" == "stage-b" ]]; then
        echo "Stage B Spezifisch:"
        echo "  Worker skalieren: cd ${DEPLOY_DIR} && docker compose up -d --scale n8n-worker=5"
        echo "  Metrics:          https://${N8N_HOST}/metrics (wenn aktiviert)"
        echo ""
    fi
}

# ==========================================
# Main Execution
# ==========================================

main() {
    log_info "Starte n8n Deployment v${SCRIPT_VERSION}"
    log_info "Stage: ${STAGE}"

    check_stage
    check_prerequisites
    setup_deployment_directory
    setup_environment
    pull_images
    start_services
    wait_for_healthy
    show_status
    show_logs
    setup_backup_cron

    print_summary
}

main "$@"
