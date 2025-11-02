#!/usr/bin/env bash
set -euo pipefail

# ==========================================
# n8n Hetzner Server Setup Script
# ==========================================
# Dieses Script richtet einen frischen Hetzner Ubuntu Server ein
# für n8n Stage A oder Stage B Deployment

SCRIPT_VERSION="1.0.0"
DEPLOY_USER="deploy"
SSH_PORT="22"

# Farben für Output
RED='\033[0;31m'
GREEN='\033[0;32m'
YELLOW='\033[1;33m'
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

check_root() {
    if [[ $EUID -ne 0 ]]; then
        log_error "Dieses Script muss als root ausgeführt werden"
        exit 1
    fi
}

create_deploy_user() {
    log_info "Erstelle Deploy-User: ${DEPLOY_USER}"

    if id "${DEPLOY_USER}" &>/dev/null; then
        log_warn "User ${DEPLOY_USER} existiert bereits"
    else
        adduser --disabled-password --gecos "" "${DEPLOY_USER}"
        usermod -aG sudo "${DEPLOY_USER}"
        log_info "User ${DEPLOY_USER} erstellt"
    fi

    # SSH Keys kopieren
    if [[ -d /root/.ssh ]]; then
        log_info "Kopiere SSH Keys von root zu ${DEPLOY_USER}"
        mkdir -p /home/${DEPLOY_USER}/.ssh
        cp /root/.ssh/authorized_keys /home/${DEPLOY_USER}/.ssh/ 2>/dev/null || true
        chown -R ${DEPLOY_USER}:${DEPLOY_USER} /home/${DEPLOY_USER}/.ssh
        chmod 700 /home/${DEPLOY_USER}/.ssh
        chmod 600 /home/${DEPLOY_USER}/.ssh/authorized_keys
    fi

    # Passwordless sudo
    echo "${DEPLOY_USER} ALL=(ALL) NOPASSWD:ALL" > /etc/sudoers.d/${DEPLOY_USER}
    chmod 440 /etc/sudoers.d/${DEPLOY_USER}
}

harden_ssh() {
    log_info "SSH wird gehärtet"

    # Backup der SSH Config
    cp /etc/ssh/sshd_config /etc/ssh/sshd_config.backup

    # SSH Hardening
    sed -i 's/#\?PermitRootLogin.*/PermitRootLogin no/' /etc/ssh/sshd_config
    sed -i 's/#\?PasswordAuthentication.*/PasswordAuthentication no/' /etc/ssh/sshd_config
    sed -i 's/#\?PubkeyAuthentication.*/PubkeyAuthentication yes/' /etc/ssh/sshd_config
    sed -i 's/#\?ChallengeResponseAuthentication.*/ChallengeResponseAuthentication no/' /etc/ssh/sshd_config
    sed -i 's/#\?X11Forwarding.*/X11Forwarding no/' /etc/ssh/sshd_config

    # SSH neu starten
    systemctl restart sshd || systemctl restart ssh
    log_info "SSH Hardening abgeschlossen"
}

setup_firewall() {
    log_info "UFW Firewall wird konfiguriert"

    apt-get install -y ufw

    # Standard-Policies
    ufw default deny incoming
    ufw default allow outgoing

    # Erlaubte Ports
    ufw allow ${SSH_PORT}/tcp comment 'SSH'
    ufw allow 80/tcp comment 'HTTP'
    ufw allow 443/tcp comment 'HTTPS'

    # Firewall aktivieren
    echo "y" | ufw enable
    ufw status verbose

    log_info "Firewall konfiguriert"
}

install_docker() {
    log_info "Docker wird installiert"

    # Docker GPG Key
    apt-get update
    apt-get install -y ca-certificates curl gnupg lsb-release

    install -m 0755 -d /etc/apt/keyrings
    curl -fsSL https://download.docker.com/linux/ubuntu/gpg | gpg --dearmor -o /etc/apt/keyrings/docker.gpg
    chmod a+r /etc/apt/keyrings/docker.gpg

    # Docker Repository
    echo \
      "deb [arch=$(dpkg --print-architecture) signed-by=/etc/apt/keyrings/docker.gpg] https://download.docker.com/linux/ubuntu \
      $(lsb_release -cs) stable" | tee /etc/apt/sources.list.d/docker.list > /dev/null

    # Docker installieren
    apt-get update
    apt-get install -y docker-ce docker-ce-cli containerd.io docker-buildx-plugin docker-compose-plugin

    # Deploy user zu docker Gruppe
    usermod -aG docker ${DEPLOY_USER}

    # Docker starten
    systemctl enable docker
    systemctl start docker

    log_info "Docker installiert: $(docker --version)"
    log_info "Docker Compose installiert: $(docker compose version)"
}

install_essentials() {
    log_info "Essentielle Pakete werden installiert"

    apt-get update
    apt-get upgrade -y
    apt-get install -y \
        git \
        curl \
        wget \
        htop \
        vim \
        nano \
        unzip \
        fail2ban \
        logrotate \
        cron

    # Fail2ban konfigurieren
    systemctl enable fail2ban
    systemctl start fail2ban

    log_info "Essentielle Pakete installiert"
}

configure_swapfile() {
    log_info "Swap-File wird konfiguriert (2GB)"

    if [[ -f /swapfile ]]; then
        log_warn "Swap-File existiert bereits"
        return
    fi

    # 2GB Swap erstellen
    fallocate -l 2G /swapfile || dd if=/dev/zero of=/swapfile bs=1M count=2048
    chmod 600 /swapfile
    mkswap /swapfile
    swapon /swapfile

    # Persistent machen
    echo '/swapfile none swap sw 0 0' | tee -a /etc/fstab

    # Swappiness anpassen
    echo 'vm.swappiness=10' | tee -a /etc/sysctl.conf
    sysctl -p

    log_info "Swap konfiguriert"
}

setup_log_rotation() {
    log_info "Logrotate für Docker Container wird konfiguriert"

    cat > /etc/docker/daemon.json <<EOF
{
  "log-driver": "json-file",
  "log-opts": {
    "max-size": "10m",
    "max-file": "3"
  }
}
EOF

    systemctl restart docker
    log_info "Docker Log Rotation konfiguriert"
}

setup_automatic_updates() {
    log_info "Automatische Security Updates werden aktiviert"

    apt-get install -y unattended-upgrades
    dpkg-reconfigure -plow unattended-upgrades

    log_info "Automatische Updates aktiviert"
}

create_deployment_directory() {
    log_info "Deployment-Verzeichnis wird erstellt"

    mkdir -p /opt/n8n
    chown -R ${DEPLOY_USER}:${DEPLOY_USER} /opt/n8n
    chmod 755 /opt/n8n

    log_info "Verzeichnis /opt/n8n erstellt"
}

print_summary() {
    echo ""
    echo "=========================================="
    echo "✅ Server Setup abgeschlossen!"
    echo "=========================================="
    echo ""
    echo "Nächste Schritte:"
    echo "1. Logout und als '${DEPLOY_USER}' wieder einloggen"
    echo "2. DNS A-Record auf Server-IP setzen"
    echo "3. n8n Deployment ausführen:"
    echo "   ./scripts/deploy.sh stage-a"
    echo "   ODER"
    echo "   ./scripts/deploy.sh stage-b"
    echo ""
    echo "Wichtige Hinweise:"
    echo "- Root-Login ist jetzt deaktiviert"
    echo "- Nur SSH Key Authentication ist erlaubt"
    echo "- Firewall: Ports 22, 80, 443 offen"
    echo "- Docker & Docker Compose installiert"
    echo ""
}

# ==========================================
# Main Execution
# ==========================================

main() {
    log_info "Starte n8n Hetzner Server Setup v${SCRIPT_VERSION}"

    check_root

    log_info "System wird aktualisiert..."
    install_essentials

    create_deploy_user
    harden_ssh
    setup_firewall
    install_docker
    configure_swapfile
    setup_log_rotation
    setup_automatic_updates
    create_deployment_directory

    print_summary
}

main "$@"
