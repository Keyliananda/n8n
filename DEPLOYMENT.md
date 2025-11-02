# Deployment Guide

Schritt-für-Schritt Anleitung für das Deployment von n8n auf Hetzner Cloud.

## 🎯 Deployment-Ziele

Nach diesem Guide hast du:
- ✅ Einen gehärteten Ubuntu Server auf Hetzner
- ✅ Automatische HTTPS via Let's Encrypt
- ✅ n8n mit PostgreSQL Datenbank
- ✅ Automatische Backups
- ✅ Monitoring Tools
- ✅ Update-Strategie

## 📋 Checkliste vor dem Start

- [ ] Hetzner Cloud Account erstellt
- [ ] Domain gekauft und DNS-Zugriff vorhanden
- [ ] SSH Key generiert (`ssh-keygen -t ed25519`)
- [ ] Git installiert
- [ ] Dieses Repository geklont

## 🚀 Deployment-Prozess

### Phase 1: Server Provisionierung (15 Min)

#### 1.1 Hetzner Server erstellen

1. Login in [Hetzner Cloud Console](https://console.hetzner.cloud)
2. Projekt erstellen oder wählen
3. "Add Server" klicken

**Server-Konfiguration:**
```
Location:       Nürnberg (oder näher zu deinen Nutzern)
Image:          Ubuntu 24.04 LTS
Type:           CPX21 (4 GB RAM, 2 vCPU, 80 GB SSD)
Volume:         Keine (optional später hinzufügen)
Network:        Default
SSH Keys:       Deinen Public Key hinzufügen
Name:           n8n-production
```

**Kosten:** ~8,50 EUR/Monat

#### 1.2 Firewall konfigurieren

In der Hetzner Console:

1. Firewall → "Create Firewall"
2. Name: `n8n-firewall`

**Inbound Rules:**
```
SSH:    22/tcp   Source: [Deine IP]/32  (später 0.0.0.0/0 wenn nötig)
HTTP:   80/tcp   Source: 0.0.0.0/0
HTTPS:  443/tcp  Source: 0.0.0.0/0
```

**Outbound Rules:**
```
All protocols:  Source: 0.0.0.0/0
```

3. Firewall dem Server zuweisen

#### 1.3 Backups aktivieren

In Server-Einstellungen:
- "Backups" aktivieren (ca. +20% Kosten)
- Automatische wöchentliche Snapshots
- 7 Backup-Slots (rolling)

#### 1.4 DNS konfigurieren

Bei deinem Domain-Anbieter:

```
Type: A
Name: n8n (oder @, je nach gewünschter Subdomain)
Value: [SERVER-IP-ADRESSE]
TTL: 300 (5 Minuten)
```

**Beispiel:**
- `n8n.example.com` → `88.99.123.45`

**Warte 5-10 Minuten** und teste:
```bash
nslookup n8n.deinedomain.tld
```

### Phase 2: Server-Setup (10 Min)

#### 2.1 Initiale Verbindung

```bash
# Erste Verbindung als root
ssh root@[SERVER-IP]

# System-Info prüfen
lsb_release -a
free -h
df -h
```

#### 2.2 Setup-Script hochladen und ausführen

**Auf deinem lokalen Rechner:**
```bash
cd /path/to/n8n-repo
scp scripts/setup-hetzner-server.sh root@[SERVER-IP]:~/
```

**Auf dem Server:**
```bash
chmod +x setup-hetzner-server.sh
./setup-hetzner-server.sh
```

Das Script läuft 5-10 Minuten und richtet ein:
- ✅ Deploy-User mit Sudo-Rechten
- ✅ SSH Hardening
- ✅ UFW Firewall
- ✅ Docker & Docker Compose
- ✅ Fail2ban
- ✅ Automatic Updates
- ✅ Swap (2GB)
- ✅ Log Rotation

**Nach Abschluss:**
```bash
# Logout
exit

# Als 'deploy' User einloggen
ssh deploy@[SERVER-IP]
```

**Root-Login ist jetzt deaktiviert!**

#### 2.3 Repository auf Server klonen

```bash
# Als 'deploy' user
cd /opt
sudo git clone https://github.com/yourusername/n8n-hetzner.git n8n-repo
sudo chown -R deploy:deploy n8n-repo
```

### Phase 3: n8n Deployment (10 Min)

#### 3.1 Stage wählen

**Für Einsteiger/kleine Projekte → Stage A**
```bash
cd /opt/n8n-repo
./scripts/deploy.sh stage-a
```

**Für Production/High-Load → Stage B**
```bash
cd /opt/n8n-repo
./scripts/deploy.sh stage-b
```

#### 3.2 Konfiguration anpassen

Das Script pausiert und fordert dich auf, die `.env` zu editieren:

```bash
nano /opt/n8n/.env
```

**Pflichtfelder anpassen:**
```bash
# Domain (WICHTIG!)
N8N_HOST=n8n.deinedomain.tld

# Let's Encrypt Email (WICHTIG!)
CADDY_EMAIL=admin@deinedomain.tld

# Encryption Key (bereits generiert, NICHT ändern)
N8N_ENCRYPTION_KEY=<generierter-key>

# Postgres Password (bereits generiert, NICHT ändern)
POSTGRES_PASSWORD=<generiertes-password>
```

**Nur für Stage B zusätzlich:**
```bash
# S3 Storage (Hetzner Object Storage)
N8N_EXTERNAL_STORAGE_S3_HOST=fsn1.your-objectstorage.com
N8N_EXTERNAL_STORAGE_S3_BUCKET_NAME=n8n-binary-data
N8N_EXTERNAL_STORAGE_S3_BUCKET_REGION=fsn1
N8N_EXTERNAL_STORAGE_S3_ACCESS_KEY=your-access-key
N8N_EXTERNAL_STORAGE_S3_ACCESS_SECRET=your-secret-key
```

**Speichern:** `Ctrl+O`, `Enter`, `Ctrl+X`

#### 3.3 Deployment fortsetzen

```bash
# Drücke Enter im Deployment-Script
# Script fährt fort und startet Container
```

Das Deployment:
1. Lädt Docker Images herunter
2. Startet PostgreSQL, n8n, Caddy
3. Wartet auf gesunde Container
4. Richtet Backup-Cronjob ein
5. Zeigt Status und Logs

#### 3.4 Deployment verifizieren

```bash
cd /opt/n8n
docker compose ps
```

**Erwarteter Output (Stage A):**
```
NAME            STATUS              PORTS
n8n-caddy       Up About a minute   0.0.0.0:80->80/tcp, 0.0.0.0:443->443/tcp
n8n             Up About a minute   5678/tcp
n8n-postgres    Up About a minute   5432/tcp
```

**Logs prüfen:**
```bash
docker compose logs -f
```

**Suche nach:**
- ✅ `Certificate obtained successfully`
- ✅ `n8n ready on 0.0.0.0:5678`
- ✅ Keine ERROR-Meldungen

### Phase 4: n8n Konfiguration (5 Min)

#### 4.1 Erste Anmeldung

1. Öffne Browser: `https://n8n.deinedomain.tld`
2. Du solltest die n8n Setup-Seite sehen
3. Erstelle Owner-Account:
   - Email
   - Vorname/Nachname
   - Sicheres Passwort

**Wichtig:** Der erste Account ist automatisch Owner/Admin!

#### 4.2 Basis-Einstellungen

In n8n UI:
1. Settings → General
   - Instance URL: `https://n8n.deinedomain.tld` (sollte korrekt sein)
   - Timezone: `Europe/Berlin`

2. Settings → Community Nodes
   - Installation erlauben (falls gewünscht)

#### 4.3 Test-Workflow erstellen

Erstelle einen einfachen Test-Workflow:
1. "Add Workflow" klicken
2. "Schedule Trigger" Node hinzufügen
3. "HTTP Request" Node hinzufügen
   - Method: GET
   - URL: `https://api.github.com/zen`
4. Workflow aktivieren
5. "Execute Workflow" klicken

**Sollte funktionieren!**

### Phase 5: Backup & Monitoring Setup (5 Min)

#### 5.1 Manuelles Backup testen

```bash
/opt/n8n-repo/scripts/backup.sh
```

**Output prüfen:**
- ✅ PostgreSQL Backup erstellt
- ✅ n8n Data Backup erstellt
- ✅ Config Backup erstellt

**Backups befinden sich in:** `/opt/backups/n8n`

#### 5.2 Automatische Backups prüfen

```bash
# Cronjob wurde bereits vom Deployment-Script eingerichtet
crontab -l
```

**Sollte enthalten:**
```
0 3 * * * /opt/n8n-repo/scripts/backup.sh >> /var/log/n8n-backup.log 2>&1
```

**Backup läuft täglich um 3:00 Uhr!**

#### 5.3 Monitoring Dashboard testen

```bash
/opt/n8n-repo/scripts/monitor.sh
```

Interaktives Menü mit:
1. Container Status
2. Resource Usage
3. Live Logs
4. Database Info
5. Backup Status
6. Full Report

### Phase 6: Production Hardening (Optional)

#### 6.1 SSL/TLS testen

```bash
curl -I https://n8n.deinedomain.tld
```

**Prüfe Header:**
- ✅ `HTTP/2 200`
- ✅ `strict-transport-security`
- ✅ Gültiges Let's Encrypt Zertifikat

**SSL Labs Test:**
https://www.ssllabs.com/ssltest/analyze.html?d=n8n.deinedomain.tld

#### 6.2 Firewall verschärfen (SSH)

Falls du eine statische IP hast:

```bash
# Nur deine IP für SSH erlauben
sudo ufw delete allow 22/tcp
sudo ufw allow from [DEINE-IP] to any port 22 proto tcp
sudo ufw reload
```

**In Hetzner Cloud Firewall ebenfalls anpassen!**

#### 6.3 Fail2ban Status prüfen

```bash
sudo fail2ban-client status sshd
```

#### 6.4 Email-Benachrichtigungen (Optional)

Für Monitoring-Alerts kannst du ein Tool wie [healthchecks.io](https://healthchecks.io) nutzen:

```bash
# Füge zu Backup-Script hinzu (am Ende):
curl https://hc-ping.com/your-unique-id
```

## ✅ Deployment abgeschlossen!

### 🎉 Was du jetzt hast:

- ✅ Production-ready n8n Installation
- ✅ Automatisches HTTPS
- ✅ PostgreSQL Datenbank
- ✅ Tägliche Backups (3 Uhr)
- ✅ Monitoring Tools
- ✅ Gehärteter Server

### 📚 Nächste Schritte:

1. **Erste Workflows erstellen**
   - Erkunde Templates: https://n8n.io/workflows
   - n8n Dokumentation: https://docs.n8n.io

2. **Team-Mitglieder einladen** (falls erforderlich)
   - Settings → Users → Invite User

3. **Backup-Restore testen**
   ```bash
   /opt/n8n-repo/scripts/restore.sh
   ```

4. **Update-Prozess kennenlernen**
   ```bash
   /opt/n8n-repo/scripts/upgrade.sh
   ```

### 🔧 Wichtige Befehle zum Merken:

```bash
# Status prüfen
cd /opt/n8n && docker compose ps

# Logs anschauen
cd /opt/n8n && docker compose logs -f

# Backup erstellen
/opt/n8n-repo/scripts/backup.sh

# Monitoring
/opt/n8n-repo/scripts/monitor.sh

# Update
/opt/n8n-repo/scripts/upgrade.sh latest
```

### 📊 Performance-Richtwerte (Stage A)

- **Workflows:** < 100 aktive Workflows
- **Executions:** < 10.000/Tag
- **Concurrent:** < 10 gleichzeitig
- **Webhooks:** Moderate Last

**Für mehr → Upgrade zu Stage B!**

## 🆘 Troubleshooting

Siehe [README.md - Troubleshooting Sektion](README.md#-troubleshooting) für häufige Probleme und Lösungen.

## 📞 Support

- n8n Community: https://community.n8n.io
- Dokumentation: https://docs.n8n.io
- GitHub Issues: Für Probleme mit diesem Deployment-Setup

---

**Happy Automating! 🤖**
