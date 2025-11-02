# n8n Hetzner Deployment

Vollständige, production-ready n8n Deployment-Lösung für Hetzner Cloud Server mit zwei Ausbaustufen.

## 📋 Übersicht

Dieses Repository enthält alles, was du für ein professionelles n8n Self-Hosting auf Hetzner brauchst:

- **Stage A**: Single-Node Setup (Caddy + n8n + PostgreSQL)
- **Stage B**: Queue-Mode mit Redis, Worker-Skalierung und dediziertem Webhook-Prozessor

## 🚀 Schnellstart

### Voraussetzungen

- Hetzner Cloud Account
- Domain mit konfigurierbarem DNS
- SSH Key für Server-Zugriff
- Lokale Git-Installation

### 1. Hetzner Server erstellen

1. Erstelle einen neuen Cloud Server in der Hetzner Console:
   - **Image**: Ubuntu 24.04 LTS
   - **Type**: CPX21 oder besser (4 GB RAM, 2 vCPUs)
   - **Location**: Wähle deine bevorzugte Region
   - **SSH Key**: Füge deinen Public Key hinzu

2. Aktiviere Backups in den Server-Einstellungen

3. Konfiguriere Hetzner Cloud Firewall:
   - **Inbound**: 22 (SSH), 80 (HTTP), 443 (HTTPS)
   - **Outbound**: Alle erlauben

### 2. DNS konfigurieren

Erstelle einen A-Record für deine Domain:
```
n8n.deinedomain.tld -> [Server-IP]
```

### 3. Server Setup (einmalig)

Klone dieses Repository lokal:
```bash
git clone <dein-repo>
cd n8n
```

Verbinde dich als root zum Server und führe das Setup-Script aus:
```bash
# Kopiere Setup-Script zum Server
scp scripts/setup-hetzner-server.sh root@[SERVER-IP]:~/

# Verbinde zum Server
ssh root@[SERVER-IP]

# Führe Setup aus
chmod +x setup-hetzner-server.sh
./setup-hetzner-server.sh
```

Das Script richtet ein:
- Deploy-User mit SSH Keys
- SSH Hardening (Root-Login deaktiviert, nur Key-Auth)
- UFW Firewall
- Docker & Docker Compose
- Fail2ban
- Automatische Security Updates
- 2GB Swap
- Docker Log Rotation

**Nach dem Setup:** Logout und als `deploy` User wieder einloggen!

### 4. n8n Deployment

#### Option A: Single-Node (empfohlen für Start)

```bash
# Auf dem Server als 'deploy' user
ssh deploy@[SERVER-IP]

# Repository klonen
cd /opt
git clone <dein-repo> n8n-repo
cd n8n-repo

# Deployment starten
./scripts/deploy.sh stage-a
```

Das Script:
1. Kopiert Stage-A Konfiguration nach `/opt/n8n`
2. Generiert `.env` mit Encryption Key und Postgres Password
3. Fordert dich auf, Domain und Email zu konfigurieren
4. Started Docker Container
5. Richtet automatische Backups ein

#### Option B: Queue-Mode (für Production)

```bash
# Deployment starten
./scripts/deploy.sh stage-b
```

**Zusätzlich erforderlich für Stage B:**
- S3-kompatibler Storage (Hetzner Object Storage oder AWS S3)
- Konfiguration der S3-Credentials in `.env`

### 5. Erste Schritte

1. Öffne `https://n8n.deinedomain.tld` im Browser
2. Erstelle deinen Admin-Account
3. Starte mit Workflows!

## 📁 Repository-Struktur

```
.
├── stage-a/                    # Single-Node Deployment
│   ├── docker-compose.yml
│   ├── .env.example
│   ├── caddy/
│   │   └── Caddyfile
│   └── local_files/
├── stage-b/                    # Queue-Mode Deployment
│   ├── docker-compose.yml
│   ├── .env.example
│   └── caddy/
│       └── Caddyfile
├── scripts/
│   ├── setup-hetzner-server.sh  # Einmaliges Server-Setup
│   ├── deploy.sh                # n8n Deployment
│   ├── backup.sh                # Backup erstellen
│   ├── restore.sh               # Backup wiederherstellen
│   ├── upgrade.sh               # n8n Version upgraden
│   └── monitor.sh               # Monitoring Dashboard
└── docs/
    └── idea.md                  # Detaillierte Roadmap
```

## 🛠️ Management Commands

Alle Commands werden im `/opt/n8n` Verzeichnis ausgeführt:

### Container Management
```bash
cd /opt/n8n

# Status anzeigen
docker compose ps

# Logs anzeigen (live)
docker compose logs -f

# Services stoppen
docker compose down

# Services starten
docker compose up -d

# Services neu starten
docker compose restart
```

### Stage B: Worker skalieren
```bash
cd /opt/n8n

# Auf 5 Worker skalieren
docker compose up -d --scale n8n-worker=5

# Status prüfen
docker compose ps
```

### Backup & Restore
```bash
# Backup erstellen
./scripts/backup.sh

# Backups auflisten und wiederherstellen
./scripts/restore.sh

# Backups befinden sich in: /opt/backups/n8n
```

### Upgrades
```bash
# Auf neueste Version upgraden
./scripts/upgrade.sh latest

# Auf spezifische Version upgraden
./scripts/upgrade.sh 1.120.0
```

### Monitoring
```bash
# Interaktives Monitoring Dashboard
./scripts/monitor.sh

# Vollständigen Report anzeigen
./scripts/monitor.sh --report
```

## 🔐 Sicherheit

### SSH Hardening
- ✅ Root-Login deaktiviert
- ✅ Nur SSH Key Authentication
- ✅ Fail2ban aktiv

### Firewall
- ✅ Hetzner Cloud Firewall (22, 80, 443)
- ✅ UFW auf dem Server
- ✅ Port 5678 (n8n) nur intern verfügbar

### TLS/HTTPS
- ✅ Automatische Let's Encrypt Zertifikate via Caddy
- ✅ HTTPS-only Zugriff
- ✅ Security Headers (HSTS, XSS Protection)

### Daten
- ✅ Encryption Key für Credentials
- ✅ PostgreSQL statt SQLite
- ✅ Automatische Backups

## 📊 Stage Vergleich

| Feature | Stage A | Stage B |
|---------|---------|---------|
| **Architektur** | Single Container | Main + Worker + Webhook |
| **Scaling** | Vertikal | Horizontal |
| **Queue** | ❌ | ✅ Redis |
| **Worker** | 1 (integrated) | 2+ (skalierbar) |
| **Binary Storage** | Filesystem | S3 (required) |
| **Webhooks** | Integriert | Dedizierter Prozessor |
| **Empfohlen für** | <100 Workflows | Production, High-Load |
| **Komplexität** | Niedrig | Mittel |

## 🔄 Upgrade Path: Stage A → Stage B

```bash
# 1. Backup erstellen
./scripts/backup.sh

# 2. Services stoppen
cd /opt/n8n
docker compose down

# 3. S3 Storage vorbereiten (Hetzner Object Storage oder AWS)

# 4. Stage B Konfiguration kopieren
cd /opt/n8n-repo
cp -r stage-b/* /opt/n8n/

# 5. .env anpassen (S3 Credentials hinzufügen)
nano /opt/n8n/.env

# 6. Services starten
cd /opt/n8n
docker compose up -d --scale n8n-worker=2
```

## 🐛 Troubleshooting

### n8n ist nicht erreichbar

```bash
# Container Status prüfen
cd /opt/n8n
docker compose ps

# Logs prüfen
docker compose logs n8n
docker compose logs caddy

# Firewall prüfen
sudo ufw status

# DNS prüfen
nslookup n8n.deinedomain.tld
```

### Let's Encrypt Zertifikat schlägt fehl

```bash
# Prüfe ob DNS korrekt konfiguriert ist
nslookup n8n.deinedomain.tld

# Prüfe Caddy Logs
docker compose logs caddy

# Stelle sicher, dass Port 80/443 erreichbar sind
curl -I http://n8n.deinedomain.tld
```

### Webhooks funktionieren nicht

```bash
# Prüfe WEBHOOK_URL in .env
cat /opt/n8n/.env | grep WEBHOOK_URL

# Sollte sein: WEBHOOK_URL=https://n8n.deinedomain.tld/

# Services neu starten
docker compose restart
```

### Database Verbindung schlägt fehl

```bash
# Prüfe Postgres Container
docker compose ps postgres

# Prüfe Postgres Logs
docker compose logs postgres

# Teste Verbindung
docker compose exec postgres psql -U n8n -d n8n -c "SELECT 1;"
```

### Stage B: Worker verarbeiten keine Jobs

```bash
# Prüfe Redis Verbindung
docker compose exec redis redis-cli ping

# Prüfe Worker Logs
docker compose logs n8n-worker

# Prüfe Queue-Konfiguration in .env
cat /opt/n8n/.env | grep QUEUE
```

## 📈 Performance Tuning

### Stage A
```bash
# Mehr Ressourcen für n8n Container
# In docker-compose.yml hinzufügen:
services:
  n8n:
    deploy:
      resources:
        limits:
          cpus: '2.0'
          memory: 4G
```

### Stage B
```bash
# Worker skalieren basierend auf Last
docker compose up -d --scale n8n-worker=5

# Worker Concurrency erhöhen
# In .env:
N8N_WORKER_CONCURRENCY=20
```

## 🔧 Erweiterte Konfiguration

### Prometheus Metrics aktivieren

In `.env`:
```bash
N8N_METRICS=true
N8N_METRICS_PREFIX=n8n_
```

Metrics verfügbar unter: `http://localhost:5678/metrics`

### SMTP für Email-Nodes konfigurieren

In `.env` hinzufügen:
```bash
N8N_SMTP_HOST=smtp.example.com
N8N_SMTP_PORT=587
N8N_SMTP_USER=your-smtp-user
N8N_SMTP_PASS=your-smtp-password
N8N_SMTP_SSL=false
```

### Hetzner Object Storage (S3) einrichten

1. Erstelle Object Storage Bucket in Hetzner Console
2. Erstelle Access Credentials
3. Konfiguriere in `.env`:

```bash
N8N_AVAILABLE_BINARY_DATA_MODES=filesystem,s3
N8N_DEFAULT_BINARY_DATA_MODE=s3
N8N_EXTERNAL_STORAGE_S3_HOST=fsn1.your-objectstorage.com
N8N_EXTERNAL_STORAGE_S3_BUCKET_NAME=n8n-binary-data
N8N_EXTERNAL_STORAGE_S3_BUCKET_REGION=fsn1
N8N_EXTERNAL_STORAGE_S3_ACCESS_KEY=your-access-key
N8N_EXTERNAL_STORAGE_S3_ACCESS_SECRET=your-secret-key
```

## 📞 Support

- **n8n Dokumentation**: https://docs.n8n.io
- **n8n Community**: https://community.n8n.io
- **Hetzner Docs**: https://docs.hetzner.com

## 📝 Lizenz

Dieses Deployment-Setup ist frei verfügbar. n8n selbst ist unter der [Sustainable Use License](https://github.com/n8n-io/n8n/blob/master/LICENSE.md) lizenziert.

## 🙏 Credits

Basierend auf der offiziellen n8n Docker Dokumentation und Hetzner Best Practices.
