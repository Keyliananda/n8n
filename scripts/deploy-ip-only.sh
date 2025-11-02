#!/usr/bin/env bash
set -euo pipefail

# ==========================================
# n8n IP-Only Deployment Script
# ==========================================
# Deployed n8n mit IP-Zugriff (ohne Domain/HTTPS)
# NUR FÜR TESTS - NICHT FÜR PRODUCTION!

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

log_error() {
    echo -e "${RED}[ERROR]${NC} $1"
}

log_step() {
    echo -e "${BLUE}[STEP]${NC} $1"
}

show_warning() {
    echo ""
    log_warn "=========================================="
    log_warn "WARNUNG: IP-ONLY DEPLOYMENT"
    log_warn "=========================================="
    log_warn "Dieses Setup verwendet:"
    log_warn "- Kein HTTPS (nur HTTP)"
    log_warn "- Keine automatischen TLS-Zertifikate"
    log_warn "- Port 5678 ist öffentlich exponiert"
    log_warn ""
    log_warn "NUR FÜR TESTS GEEIGNET!"
    log_warn "Für Production: Nutze Domain + Stage A/B"
    log_warn "=========================================="
    echo ""
    read -p "Möchtest du trotzdem fortfahren? (yes/NO): " confirm
    if [[ "$confirm" != "yes" ]]; then
        log_info "Abgebrochen"
        exit 0
    fi
}

check_prerequisites() {
    log_step "Prüfe Voraussetzungen..."

    if ! command -v docker &> /dev/null; then
        log_error "Docker ist nicht installiert"
        exit 1
    fi

    if ! docker compose version &> /dev/null; then
        log_error "Docker Compose Plugin ist nicht installiert"
        exit 1
    fi

    log_info "Alle Voraussetzungen erfüllt"
}

setup_deployment_directory() {
    log_step "Deployment-Verzeichnis wird vorbereitet..."

    sudo mkdir -p "${DEPLOY_DIR}"
    sudo chown -R $(whoami):$(whoami) "${DEPLOY_DIR}"

    log_info "Kopiere IP-Only Konfiguration..."
    cp -r stage-a-ip-only/* "${DEPLOY_DIR}/"

    log_info "Deployment-Verzeichnis bereit: ${DEPLOY_DIR}"
}

detect_server_ip() {
    log_step "Erkenne Server-IP..."

    # Versuche Public IP zu erkennen
    local ip=$(curl -s ifconfig.me || curl -s icanhazip.com || echo "")

    if [[ -n "$ip" ]]; then
        log_info "Erkannte IP: $ip"
        echo "$ip"
    else
        log_warn "Konnte IP nicht automatisch erkennen"
        read -p "Bitte Server-IP eingeben: " ip
        echo "$ip"
    fi
}

generate_encryption_key() {
    if command -v openssl &> /dev/null; then
        openssl rand -hex 32
    else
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

    cp .env.example .env

    # Erkenne Server-IP
    local server_ip=$(detect_server_ip)

    # Generiere Encryption Key
    local encryption_key=$(generate_encryption_key)

    # Generiere Postgres Password
    local postgres_password=$(openssl rand -base64 32 | tr -d "=+/" | cut -c1-25)

    # Setze Werte in .env
    sed -i.bak "s|SERVER_IP=.*|SERVER_IP=${server_ip}|g" .env
    sed -i.bak "s|N8N_ENCRYPTION_KEY=.*|N8N_ENCRYPTION_KEY=${encryption_key}|g" .env
    sed -i.bak "s|POSTGRES_PASSWORD=.*|POSTGRES_PASSWORD=${postgres_password}|g" .env

    rm -f .env.bak

    log_info ".env konfiguriert mit IP: ${server_ip}"
}

configure_firewall() {
    log_step "Firewall-Konfiguration prüfen..."

    log_warn "WICHTIG: Stelle sicher, dass Port 5678 offen ist!"
    log_warn ""
    log_warn "Hetzner Cloud Firewall:"
    log_warn "  Inbound: 5678/tcp → 0.0.0.0/0"
    log_warn ""
    log_warn "UFW (falls aktiv):"
    log_warn "  sudo ufw allow 5678/tcp"
    log_warn ""
    read -p "Ist Port 5678 in der Firewall freigegeben? (yes/NO): " firewall_ok

    if [[ "$firewall_ok" != "yes" ]]; then
        log_warn "Bitte konfiguriere die Firewall und führe das Script erneut aus"
        exit 1
    fi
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
    docker compose up -d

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

        if docker compose ps | grep -q "Exit"; then
            log_error "Einige Container sind gestoppt!"
            docker compose ps
            exit 1
        fi

        local running=$(docker compose ps | grep -c "Up" || true)
        if [[ $running -ge 2 ]]; then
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

print_summary() {
    local server_ip=$(grep "SERVER_IP=" "${DEPLOY_DIR}/.env" | cut -d '=' -f2)

    echo ""
    echo "=========================================="
    echo "✅ n8n IP-Only Deployment abgeschlossen!"
    echo "=========================================="
    echo ""
    log_warn "WARNUNG: Kein HTTPS aktiviert!"
    echo ""
    echo "Zugriff über:"
    echo "  http://${server_ip}:5678"
    echo ""
    echo "Nächste Schritte:"
    echo "1. Öffne http://${server_ip}:5678 im Browser"
    echo "2. Erstelle deinen Admin-Account"
    echo "3. Teste n8n"
    echo ""
    echo "Für Production mit HTTPS:"
    echo "1. Domain konfigurieren"
    echo "2. DNS A-Record setzen"
    echo "3. Neu deployen mit: ./scripts/deploy.sh stage-a"
    echo ""
    echo "Nützliche Befehle:"
    echo "  Status:    cd ${DEPLOY_DIR} && docker compose ps"
    echo "  Logs:      cd ${DEPLOY_DIR} && docker compose logs -f"
    echo "  Stop:      cd ${DEPLOY_DIR} && docker compose down"
    echo ""
}

# ==========================================
# Main Execution
# ==========================================

main() {
    log_info "Starte n8n IP-Only Deployment v${SCRIPT_VERSION}"

    show_warning
    check_prerequisites
    setup_deployment_directory
    setup_environment
    configure_firewall
    pull_images
    start_services
    wait_for_healthy
    show_status

    print_summary
}

main "$@"
